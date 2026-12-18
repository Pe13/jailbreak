/* module-xios: PipeWire sink and source for the iPad (Xios, ROADMAP R29).
 *
 * The PipeWire counterpart of module-xios-sink and module-xios-source (PulseAudio):
 *   - a sink node ("xios", Audio/Sink) whose rendered PCM goes to xios-audiod, the
 *     fakesigned CoreAudio RemoteIO daemon, over its XIOA Unix-socket protocol;
 *   - a source node ("xios_mic", Audio/Source) that reads microphone PCM from
 *     xios-mediad's XIOM mic socket.
 *
 * Both are pw_streams in the server process, followers of the graph driver. xios-audiod
 * reads as fast as clients write and mixes through a drop-oldest ring, so the socket gives
 * no backpressure: the sink must not be clocked by POLLOUT. The graph driver (the dummy
 * driver, a timer at real time) clocks it instead, as pa_rtclock does for the PulseAudio
 * module, and the socket is a byte pipe. A write that would block keeps the unsent part of
 * the message and drops the next cycles until it has gone, so messages are never cut.
 *
 * The sockets are opened only while a node is streaming (connect from the data thread,
 * retried every 2 s), so an idle desktop holds no xios-audiod client and no microphone.
 *
 * The sink is 48 kHz stereo f32le (the daemon's native rate, a format it takes without
 * conversion); the source is 48 kHz mono f32le, what xios-mediad captures.
 *
 * Sink volume is the iPad's hardware volume, as in module-xios-sink: a volume change on the
 * sink (wpctl, pactl, Noctalia) is sent to xios-sysintd (XIOS_IN_VOLUME with
 * XIOS_VOLUME_STATE_TO_DEVICE), which asks the Xios app to set the iOS volume, and the
 * node's software volume stays at 1.0 so the level is not applied twice. Mute stays a
 * PipeWire software mute. The other direction (volume buttons -> sink) is xios-sysintd's
 * `pactl set-sink-volume`, which reaches PipeWire through pipewire-pulse when sysintd's
 * PULSE_SERVER points there. The sysintd exchange runs on its own thread: a blocking
 * connect and a bounded wait for the HELLO reply must not stall the main loop.
 *
 * The iPad owns that volume, so the sink never takes one from anywhere else at start: the
 * node is created with state.restore-props=false (WirePlumber neither restores a stored
 * volume nor applies its default, either of which would be sent to the iPad and change
 * it at every session start), and at load the module asks xios-sysintd for the iPad
 * volume the app last reported (XIOS_IN_VOLUME_QUERY) and starts the sink at that level
 * without sending it back. If sysintd has no report yet, the sink keeps 100% until the app
 * reports one (it does when the desktop is attached). Every later change is sent.
 *
 * Arguments (all optional):
 *   sink.name, source.name           node names (default "xios", "xios_mic")
 *   audio.socket, mic.socket         socket paths (defaults from the protocol headers)
 *   sink.props = { }, source.props = { }   extra node properties
 *   sink.disabled, source.disabled   true to leave a node out
 *   sink.hw-volume                   false: plain software volume, nothing sent to sysintd
 *   sysint.socket                    xios-sysintd socket (default: $XIOS_SYSINT_SOCK, the session's
 *                                    sysintd as xios-session exports it, else
 *                                    /var/jb/tmp/xios-sysint.sock)
 *
 * MIT. Written against the public PipeWire stream API, structured after
 * module-pipe-tunnel and module-example-sink.
 */

#include "config.h"

#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <poll.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#include <spa/utils/result.h>
#include <spa/utils/string.h>
#include <spa/utils/ringbuffer.h>
#include <spa/pod/builder.h>
#include <spa/param/audio/format-utils.h>
#include <spa/param/audio/raw.h>
#include <spa/param/props.h>
#include <spa/pod/iter.h>

#include <pipewire/impl.h>

#include "xios_audio_protocol.h"
#include "xios_media_protocol.h"
#include "XiosProtocol.h"

#define NAME "xios"

PW_LOG_TOPIC_STATIC(mod_topic, "mod." NAME);
#define PW_LOG_TOPIC_DEFAULT mod_topic

#define MODULE_USAGE	"( sink.name=<sink node name, default xios> ) "			\
			"( source.name=<source node name, default xios_mic> ) "		\
			"( audio.socket=<xios-audiod socket> ) "			\
			"( mic.socket=<xios-mediad mic socket> ) "			\
			"( sink.props=<properties> ) "					\
			"( source.props=<properties> ) "				\
			"( sink.disabled=<bool> ) "					\
			"( source.disabled=<bool> ) "					\
			"( sink.hw-volume=<bool, default true> ) "			\
			"( sysint.socket=<xios-sysintd socket> ) "

static const struct spa_dict_item module_props[] = {
	{ PW_KEY_MODULE_AUTHOR, "xios" },
	{ PW_KEY_MODULE_DESCRIPTION, "iPad speaker and microphone through xios-audiod and xios-mediad" },
	{ PW_KEY_MODULE_USAGE, MODULE_USAGE },
	{ PW_KEY_MODULE_VERSION, PACKAGE_VERSION },
};

#define RATE			48000u
#define RETRY_NSEC		(2 * SPA_NSEC_PER_SEC)
#define SEND_BUF_BYTES		(256 * 1024)
#define TX_SIZE			(64 * 1024)	/* one message: header + payload */
#define RX_SIZE			(64 * 1024)
#define RING_SIZE		(64 * 1024)	/* mic ring, bytes; power of two */
#define RING_MASK		(RING_SIZE - 1)
#define RING_TARGET		(RATE / 25 * sizeof(float))	/* 40 ms of mono */
#define DEFAULT_SYSINT_SOCKET	"/var/jb/tmp/xios-sysint.sock"
#define SYSINT_REPLY_MSEC	150
#define MAX_CHANNELS		8

struct impl;

struct node {
	struct impl *impl;
	enum pw_direction direction;	/* INPUT: sink, OUTPUT: source */
	const char *what;
	char *socket_path;

	struct pw_properties *props;
	struct pw_stream *stream;
	struct spa_hook stream_listener;
	struct spa_audio_info_raw info;
	uint32_t frame_size;

	/* Data thread only, except under do_disconnect (invoked on the data loop). */
	int fd;
	uint64_t next_try;
	bool warned;
	uint64_t dropped;

	uint8_t *tx;			/* sink: unsent part of the last message */
	uint32_t tx_off, tx_len;

	uint8_t *rx;			/* source: bytes read, not yet parsed */
	uint32_t rx_len;
	struct spa_ringbuffer ring;
	uint8_t *ring_data;
	bool primed;
};

struct impl {
	struct pw_context *context;
	struct pw_impl_module *module;
	struct spa_hook module_listener;
	struct pw_properties *props;

	struct pw_loop *data_loop;

	struct pw_core *core;
	struct spa_hook core_proxy_listener;
	struct spa_hook core_listener;
	bool do_disconnect;

	struct node sink;
	struct node source;

	/* iOS hardware volume through xios-sysintd. */
	bool hw_volume;
	char *sysint_path;
	pthread_t vol_thread;
	bool vol_thread_started;
	pthread_mutex_t vol_lock;
	pthread_cond_t vol_cond;
	int32_t vol_pending;		/* 0..65535, or -1 */
	int32_t vol_last;		/* last value queued or taken from the iPad, to drop repeats */
	int32_t vol_initial;		/* iPad volume at load (XIOS_IN_VOLUME_QUERY), or -1 */
	bool vol_initial_applied;
	bool vol_quit;
	bool sysint_warned;		/* vol_thread only */
};

static uint64_t now_ns(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return SPA_TIMESPEC_TO_NSEC(&ts);
}

static void node_close(struct node *n)
{
	if (n->fd >= 0) {
		close(n->fd);
		n->fd = -1;
	}
	n->tx_off = n->tx_len = 0;
	n->rx_len = 0;
	spa_ringbuffer_init(&n->ring);
	n->primed = false;
}

static int write_some(struct node *n)
{
	while (n->tx_off < n->tx_len) {
		ssize_t w = send(n->fd, n->tx + n->tx_off, n->tx_len - n->tx_off, MSG_NOSIGNAL);
		if (w < 0) {
			if (errno == EINTR)
				continue;
			if (errno == EAGAIN || errno == EWOULDBLOCK)
				return 0;
			return -errno;
		}
		n->tx_off += w;
	}
	n->tx_off = n->tx_len = 0;
	return 1;
}

static int queue_msg(struct node *n, uint32_t type, const void *payload, uint32_t size)
{
	xios_audio_msg msg = {
		.magic = XIOS_AUDIO_MAGIC,
		.version = XIOS_AUDIO_VERSION,
		.type = type,
		.size = size,
	};
	if (n->tx_len != 0 || sizeof(msg) + size > TX_SIZE)
		return 0;
	memcpy(n->tx, &msg, sizeof(msg));
	if (size)
		memcpy(n->tx + sizeof(msg), payload, size);
	n->tx_off = 0;
	n->tx_len = sizeof(msg) + size;
	return 1;
}

/* Called from the data thread while streaming. */
static bool node_connect(struct node *n)
{
	struct sockaddr_un sa;
	uint64_t now;
	int fd, sndbuf = SEND_BUF_BYTES;

	if (n->fd >= 0)
		return true;
	now = now_ns();
	if (now < n->next_try)
		return false;
	n->next_try = now + RETRY_NSEC;

	spa_zero(sa);
	sa.sun_family = AF_UNIX;
	if (strlen(n->socket_path) >= sizeof(sa.sun_path))
		return false;
	strcpy(sa.sun_path, n->socket_path);

	if ((fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0)) < 0)
		return false;
#ifdef SO_NOSIGPIPE
	{
		int one = 1;
		setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
	}
#endif
	if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0) {
		if (!n->warned)
			pw_log_warn("%s: %s not reachable: %m; retrying every 2 s",
					n->what, n->socket_path);
		n->warned = true;
		close(fd);
		return false;
	}
	if (n->direction == PW_DIRECTION_INPUT)
		setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &sndbuf, sizeof(sndbuf));
	fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
	n->fd = fd;
	n->warned = false;

	if (n->direction == PW_DIRECTION_INPUT) {
		xios_audio_open open_msg = {
			.sample_rate = n->info.rate,
			.channels = n->info.channels,
			.format = XIOS_AUDIO_FMT_F32LE,
			.flags = 0,
		};
		queue_msg(n, XIOS_AUDIO_MSG_OPEN, &open_msg, sizeof(open_msg));
		if (write_some(n) < 0) {
			node_close(n);
			return false;
		}
	}
	pw_log_info("%s: connected to %s", n->what, n->socket_path);
	return true;
}

/* Sink: graph -> xios-audiod. */
static void sink_process(void *data)
{
	struct node *n = data;
	struct pw_buffer *buf;
	struct spa_data *d;
	uint32_t offs, size;
	int res;

	if ((buf = pw_stream_dequeue_buffer(n->stream)) == NULL)
		return;

	d = &buf->buffer->datas[0];
	offs = SPA_MIN(d->chunk->offset, d->maxsize);
	size = SPA_MIN(d->chunk->size, d->maxsize - offs);

	if (d->data != NULL && size > 0 && node_connect(n)) {
		/* Finish the previous message first; while it is stuck, this cycle is dropped. */
		if ((res = write_some(n)) < 0)
			goto error;
		if (res == 0 || !queue_msg(n, XIOS_AUDIO_MSG_DATA, SPA_PTROFF(d->data, offs, void), size)) {
			if (n->dropped++ % 100 == 0)
				pw_log_debug("%s: socket full, dropped %"PRIu64" cycles", n->what, n->dropped);
		} else if ((res = write_some(n)) < 0)
			goto error;
	}
	pw_stream_queue_buffer(n->stream, buf);
	return;
error:
	pw_log_warn("%s: write to %s: %s; reconnecting", n->what, n->socket_path, spa_strerror(res));
	node_close(n);
	pw_stream_queue_buffer(n->stream, buf);
}

/* Source: parse what xios-mediad sent into the ring. */
static int source_read(struct node *n)
{
	const uint32_t hdr = sizeof(xios_media_msg);

	for (;;) {
		ssize_t r = read(n->fd, n->rx + n->rx_len, RX_SIZE - n->rx_len);
		if (r == 0)
			return -EPIPE;
		if (r < 0) {
			if (errno == EINTR)
				continue;
			if (errno == EAGAIN || errno == EWOULDBLOCK)
				break;
			return -errno;
		}
		n->rx_len += r;

		while (n->rx_len >= hdr) {
			xios_media_msg msg;
			memcpy(&msg, n->rx, hdr);
			if (msg.magic != XIOS_MEDIA_MAGIC || msg.version != XIOS_MEDIA_VERSION)
				return -EPROTO;
			if (msg.size > RX_SIZE - hdr)
				return -EMSGSIZE;
			if (n->rx_len < hdr + msg.size)
				break;
			if (msg.type == XIOS_MEDIA_MSG_MIC_FRAME && msg.size >= sizeof(xios_media_mic_frame)) {
				xios_media_mic_frame f;
				uint32_t len = msg.size - sizeof(f), index;
				int32_t filled;

				memcpy(&f, n->rx + hdr, sizeof(f));
				if (f.sample_rate == n->info.rate && f.channels == n->info.channels &&
				    f.format == XIOS_MEDIA_AUDIO_FMT_F32LE) {
					filled = spa_ringbuffer_get_write_index(&n->ring, &index);
					if (filled + len > RING_SIZE) {
						n->dropped++;
					} else {
						spa_ringbuffer_write_data(&n->ring, n->ring_data, RING_SIZE,
								index & RING_MASK,
								n->rx + hdr + sizeof(f), len);
						spa_ringbuffer_write_update(&n->ring, index + len);
					}
				} else if (!n->warned) {
					pw_log_warn("%s: dropping mic frames: rate %u channels %u format %u",
							n->what, f.sample_rate, f.channels, f.format);
					n->warned = true;
				}
			}
			memmove(n->rx, n->rx + hdr + msg.size, n->rx_len - hdr - msg.size);
			n->rx_len -= hdr + msg.size;
		}
	}
	return 0;
}

static void source_process(void *data)
{
	struct node *n = data;
	struct pw_buffer *buf;
	struct spa_data *d;
	uint32_t size, index, avail_u;
	int32_t avail;
	int res;

	if ((buf = pw_stream_dequeue_buffer(n->stream)) == NULL)
		return;
	d = &buf->buffer->datas[0];

	size = buf->requested ? buf->requested * n->frame_size : 1024 * n->frame_size;
	size = SPA_ROUND_DOWN(SPA_MIN(size, d->maxsize), n->frame_size);

	if (node_connect(n) && (res = source_read(n)) < 0) {
		pw_log_warn("%s: read from %s: %s; reconnecting", n->what, n->socket_path,
				spa_strerror(res));
		node_close(n);
	}

	avail = spa_ringbuffer_get_read_index(&n->ring, &index);
	/* Start once a little is queued, so capture jitter does not underrun every cycle;
	 * skip ahead when the queue has grown (the two clocks drift apart). */
	if (!n->primed && avail >= (int32_t)(RING_TARGET + size))
		n->primed = true;
	if (avail > (int32_t)(RING_TARGET * 4 + size)) {
		index += avail - RING_TARGET - size;
		avail = RING_TARGET + size;
	}
	avail_u = n->primed && avail > 0 ? SPA_MIN((uint32_t)avail, size) : 0;
	avail_u = SPA_ROUND_DOWN(avail_u, n->frame_size);
	if (avail_u > 0) {
		spa_ringbuffer_read_data(&n->ring, n->ring_data, RING_SIZE, index & RING_MASK,
				d->data, avail_u);
		spa_ringbuffer_read_update(&n->ring, index + avail_u);
	}
	if (avail_u < size) {
		memset(SPA_PTROFF(d->data, avail_u, void), 0, size - avail_u);
		if (n->primed)
			n->primed = false;
	}
	d->chunk->offset = 0;
	d->chunk->size = size;
	d->chunk->stride = n->frame_size;
	pw_stream_queue_buffer(n->stream, buf);
}

static int sysint_io(int fd, void *buf, size_t len, bool rd)
{
	uint8_t *p = buf;
	size_t done = 0;

	while (done < len) {
		ssize_t n;
		if (rd) {
			struct pollfd pfd = { .fd = fd, .events = POLLIN };
			int r = poll(&pfd, 1, SYSINT_REPLY_MSEC);
			if (r < 0 && errno == EINTR)
				continue;
			if (r <= 0) {
				if (r == 0)
					errno = ETIMEDOUT;
				return -1;
			}
			n = read(fd, p + done, len - done);
		} else {
			n = send(fd, p + done, len - done, MSG_NOSIGNAL);
		}
		if (n > 0) {
			done += n;
			continue;
		}
		if (n < 0 && errno == EINTR)
			continue;
		if (n == 0)
			errno = EPIPE;
		return -1;
	}
	return 0;
}

/* A connection to xios-sysintd after the HELLO exchange, or -1 (errno set). */
static int sysint_connect(struct impl *impl)
{
	struct sockaddr_un sa;
	xios_msg hello, peer;
	int fd, err;

	spa_zero(sa);
	sa.sun_family = AF_UNIX;
	if (strlen(impl->sysint_path) >= sizeof(sa.sun_path)) {
		errno = ENAMETOOLONG;
		return -1;
	}
	strcpy(sa.sun_path, impl->sysint_path);
	if ((fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0)) < 0)
		return -1;
#ifdef SO_NOSIGPIPE
	{
		int one = 1;
		setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
	}
#endif
	hello = xios_protocol_hello();
	if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0 ||
	    sysint_io(fd, &hello, sizeof(hello), false) < 0 ||
	    sysint_io(fd, &peer, sizeof(peer), true) < 0) {
		err = errno;
		close(fd);
		errno = err;
		return -1;
	}
	if (!xios_protocol_is_exact_hello(&peer)) {
		close(fd);
		errno = EPROTO;
		return -1;
	}
	return fd;
}

/* vol_thread: one short connection per change, as module-xios-sink does. */
static void sysint_send_volume(struct impl *impl, uint32_t v16)
{
	xios_msg msg;
	int fd;

	msg = xios_input_message(XIOS_IN_VOLUME, 0, 0, v16, XIOS_VOLUME_STATE_TO_DEVICE, 0);
	if ((fd = sysint_connect(impl)) < 0 ||
	    sysint_io(fd, &msg, sizeof(msg), false) < 0) {
		if (!impl->sysint_warned)
			pw_log_warn("xios-sysintd at %s: %m; the iPad volume will not follow the sink",
					impl->sysint_path);
		impl->sysint_warned = true;
	} else {
		if (impl->sysint_warned)
			pw_log_info("xios-sysintd at %s reachable again", impl->sysint_path);
		impl->sysint_warned = false;
		pw_log_info("volume -> iPad %u/65535", v16);
	}
	if (fd >= 0)
		close(fd);
}

/* Main thread, at load (bounded by SYSINT_REPLY_MSEC per read): the iPad volume xios-sysintd
 * last heard from the app, or -1 if sysintd is not there, predates XIOS_IN_VOLUME_QUERY (it
 * drops the connection) or has no report yet. */
static int32_t sysint_query_volume(struct impl *impl)
{
	xios_msg msg, reply;
	int fd;
	int32_t v = -1;

	msg = xios_input_message(XIOS_IN_VOLUME_QUERY, 0, 0, 0, 0, 0);
	if ((fd = sysint_connect(impl)) < 0 ||
	    sysint_io(fd, &msg, sizeof(msg), false) < 0 ||
	    sysint_io(fd, &reply, sizeof(reply), true) < 0) {
		pw_log_info("iPad volume unknown at load (xios-sysintd at %s: %m); "
				"the sink keeps its volume until the iPad reports one",
				impl->sysint_path);
	} else if (reply.magic != XIOS_MSG_MAGIC || reply.type != XIOS_IN_VOLUME_QUERY) {
		pw_log_warn("xios-sysintd answered the volume query with type 0x%x", reply.type);
	} else if (!(XIOS_INPUT_STATE(&reply) & XIOS_VOLUME_QUERY_KNOWN)) {
		pw_log_info("iPad volume unknown at load (no report from the app yet); "
				"the sink keeps its volume until the iPad reports one");
	} else {
		v = (int32_t)SPA_MIN(XIOS_INPUT_CODE(&reply), 65535u);
		pw_log_info("iPad volume at load: %d/65535; the sink starts there", v);
	}
	if (fd >= 0)
		close(fd);
	return v;
}

static void *vol_thread_func(void *data)
{
	struct impl *impl = data;

	pthread_setname_np("pw-xios-volume");
	pthread_mutex_lock(&impl->vol_lock);
	for (;;) {
		int32_t v;
		while (impl->vol_pending < 0 && !impl->vol_quit)
			pthread_cond_wait(&impl->vol_cond, &impl->vol_lock);
		if (impl->vol_quit)
			break;
		v = impl->vol_pending;
		impl->vol_pending = -1;
		pthread_mutex_unlock(&impl->vol_lock);
		sysint_send_volume(impl, (uint32_t)v);
		pthread_mutex_lock(&impl->vol_lock);
	}
	pthread_mutex_unlock(&impl->vol_lock);
	return NULL;
}

static void queue_volume(struct impl *impl, uint32_t v16)
{
	if (!impl->vol_thread_started)
		return;
	pthread_mutex_lock(&impl->vol_lock);
	/* A change of one step is the float round trip of a value we set or were told
	 * (the iPad's own level, set at load), not a user's change. */
	if (impl->vol_last < 0 || abs((int32_t)v16 - impl->vol_last) > 1) {
		impl->vol_last = v16;
		impl->vol_pending = v16;
		pthread_cond_signal(&impl->vol_cond);
	} else {
		pw_log_debug("volume %u/65535 unchanged, not sent", v16);
	}
	pthread_mutex_unlock(&impl->vol_lock);
}

/* Main thread, once, when the sink stream is first connected: start at the iPad's level
 * (channelVolumes on the cubic scale, software volume 1.0) without sending it back. */
static void sink_apply_initial_volume(struct node *n)
{
	struct impl *impl = n->impl;
	uint8_t buf[512];
	struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
	float vols[MAX_CHANNELS], soft[MAX_CHANNELS], lin;
	uint32_t i, ch = SPA_MIN(n->info.channels, (uint32_t)MAX_CHANNELS);
	const struct spa_pod *param;

	lin = (float)impl->vol_initial / 65535.0f;
	lin = lin * lin * lin;
	for (i = 0; i < ch; i++) {
		vols[i] = lin;
		soft[i] = 1.0f;
	}
	pthread_mutex_lock(&impl->vol_lock);
	impl->vol_last = impl->vol_initial;
	pthread_mutex_unlock(&impl->vol_lock);
	param = spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_Props, SPA_PARAM_Props,
			SPA_PROP_channelVolumes, SPA_POD_Array(sizeof(float), SPA_TYPE_Float, ch, vols),
			SPA_PROP_softVolumes, SPA_POD_Array(sizeof(float), SPA_TYPE_Float, ch, soft));
	pw_stream_set_param(n->stream, SPA_PARAM_Props, param);
}

/* Main thread. The sink's channelVolumes become the iOS volume, and the software volume is
 * pinned at 1.0 (the pattern of module-raop-sink, which also has a remote volume). */
static void sink_props_changed(struct node *n, const struct spa_pod *param)
{
	struct impl *impl = n->impl;
	uint8_t buf[1024];
	struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
	struct spa_pod_frame f;
	const struct spa_pod_object *obj = (const struct spa_pod_object *)param;
	const struct spa_pod_prop *prop;
	bool changed = false;

	if (!spa_pod_is_object_type(param, SPA_TYPE_OBJECT_Props))
		return;

	spa_pod_builder_push_object(&b, &f, SPA_TYPE_OBJECT_Props, SPA_PARAM_Props);
	SPA_POD_OBJECT_FOREACH(obj, prop) {
		switch (prop->key) {
		case SPA_PROP_channelVolumes:
		{
			float vols[MAX_CHANNELS], soft[MAX_CHANNELS], max = 0.0f;
			uint32_t i, n_vols;

			n_vols = spa_pod_copy_array(&prop->value, SPA_TYPE_Float, vols, MAX_CHANNELS);
			if (n_vols == 0)
				break;
			for (i = 0; i < n_vols; i++) {
				max = SPA_MAX(max, vols[i]);
				soft[i] = 1.0f;
			}
			/* channelVolumes are linear; the iOS slider (and pactl's percent) is the
			 * cubic scale, like module-xios-sink's pa_volume_t. */
			max = SPA_CLAMPF(cbrtf(max), 0.0f, 1.0f);
			pw_log_debug("sink props: %u channel volumes, max %f", n_vols, max);
			queue_volume(impl, (uint32_t)lrintf(max * 65535.0f));

			spa_pod_builder_prop(&b, SPA_PROP_softVolumes, 0);
			spa_pod_builder_array(&b, sizeof(float), SPA_TYPE_Float, n_vols, soft);
			spa_pod_builder_raw_padded(&b, prop, SPA_POD_PROP_SIZE(prop));
			changed = true;
			break;
		}
		case SPA_PROP_softVolumes:
			break;
		default:
			spa_pod_builder_raw_padded(&b, prop, SPA_POD_PROP_SIZE(prop));
			break;
		}
	}
	param = spa_pod_builder_pop(&b, &f);
	if (changed)
		pw_stream_set_param(n->stream, SPA_PARAM_Props, param);
}

static void sink_param_changed(void *data, uint32_t id, const struct spa_pod *param)
{
	struct node *n = data;

	if (id == SPA_PARAM_Props && param != NULL && n->impl->hw_volume)
		sink_props_changed(n, param);
}

static int do_close(struct spa_loop *loop, bool async, uint32_t seq,
		const void *data, size_t size, void *user_data)
{
	node_close(user_data);
	return 0;
}

static void stream_state_changed(void *data, enum pw_stream_state old,
		enum pw_stream_state state, const char *error)
{
	struct node *n = data;

	switch (state) {
	case PW_STREAM_STATE_ERROR:
		pw_log_error("%s: stream error: %s", n->what, error ? error : "?");
		pw_impl_module_schedule_destroy(n->impl->module);
		break;
	case PW_STREAM_STATE_PAUSED:
		if (n == &n->impl->sink && n->impl->vol_initial >= 0 && !n->impl->vol_initial_applied) {
			n->impl->vol_initial_applied = true;
			sink_apply_initial_volume(n);
		}
		/* Idle: let go of the daemon / the microphone. */
		pw_loop_invoke(n->impl->data_loop, do_close, 0, NULL, 0, true, n);
		break;
	case PW_STREAM_STATE_STREAMING:
		n->next_try = 0;
		break;
	default:
		break;
	}
}

static void stream_destroy(void *data)
{
	struct node *n = data;
	spa_hook_remove(&n->stream_listener);
	n->stream = NULL;
}

static const struct pw_stream_events sink_events = {
	PW_VERSION_STREAM_EVENTS,
	.destroy = stream_destroy,
	.state_changed = stream_state_changed,
	.param_changed = sink_param_changed,
	.process = sink_process,
};

static const struct pw_stream_events source_events = {
	PW_VERSION_STREAM_EVENTS,
	.destroy = stream_destroy,
	.state_changed = stream_state_changed,
	.process = source_process,
};

static int node_create(struct impl *impl, struct node *n)
{
	uint8_t buffer[1024];
	struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
	const struct spa_pod *params[1];
	struct pw_properties *props = n->props;

	n->props = NULL;
	n->stream = pw_stream_new(impl->core, n->what, props);
	if (n->stream == NULL)
		return -errno;
	pw_stream_add_listener(n->stream, &n->stream_listener,
			n->direction == PW_DIRECTION_INPUT ? &sink_events : &source_events, n);

	params[0] = spa_format_audio_raw_build(&b, SPA_PARAM_EnumFormat, &n->info);
	return pw_stream_connect(n->stream, n->direction, PW_ID_ANY,
			PW_STREAM_FLAG_AUTOCONNECT |
			PW_STREAM_FLAG_MAP_BUFFERS |
			PW_STREAM_FLAG_RT_PROCESS,
			params, 1);
}

static int node_init(struct impl *impl, struct node *n, enum pw_direction direction)
{
	bool sink = direction == PW_DIRECTION_INPUT;
	const char *str;

	n->impl = impl;
	n->direction = direction;
	n->what = sink ? "xios sink" : "xios mic";
	n->fd = -1;
	spa_ringbuffer_init(&n->ring);

	str = pw_properties_get(impl->props, sink ? "audio.socket" : "mic.socket");
	n->socket_path = strdup(str ? str : sink ? XIOS_AUDIO_DEFAULT_SOCKET :
			XIOS_MEDIA_DEFAULT_MIC_SOCKET);

	n->props = pw_properties_new(NULL, NULL);
	if (n->socket_path == NULL || n->props == NULL)
		return -errno;
	if ((str = pw_properties_get(impl->props, sink ? "sink.props" : "source.props")) != NULL)
		pw_properties_update_string(n->props, str, strlen(str));

	str = pw_properties_get(impl->props, sink ? "sink.name" : "source.name");
	if (pw_properties_get(n->props, PW_KEY_NODE_NAME) == NULL)
		pw_properties_set(n->props, PW_KEY_NODE_NAME, str ? str : sink ? "xios" : "xios_mic");
	if (pw_properties_get(n->props, PW_KEY_NODE_DESCRIPTION) == NULL)
		pw_properties_set(n->props, PW_KEY_NODE_DESCRIPTION,
				sink ? "iPad Speaker" : "iPad Microphone");
	if (pw_properties_get(n->props, PW_KEY_MEDIA_CLASS) == NULL)
		pw_properties_set(n->props, PW_KEY_MEDIA_CLASS, sink ? "Audio/Sink" : "Audio/Source");
	if (pw_properties_get(n->props, PW_KEY_DEVICE_ICON_NAME) == NULL)
		pw_properties_set(n->props, PW_KEY_DEVICE_ICON_NAME,
				sink ? "audio-speakers" : "audio-input-microphone");
	if (pw_properties_get(n->props, "priority.session") == NULL)
		pw_properties_set(n->props, "priority.session", "1000");
	if (pw_properties_get(n->props, PW_KEY_NODE_LATENCY) == NULL)
		pw_properties_set(n->props, PW_KEY_NODE_LATENCY, "1024/48000");
	/* The iPad owns the sink volume: WirePlumber must not restore or default it. */
	if (sink && impl->hw_volume && pw_properties_get(n->props, "state.restore-props") == NULL)
		pw_properties_set(n->props, "state.restore-props", "false");

	spa_zero(n->info);
	n->info.format = SPA_AUDIO_FORMAT_F32;
	n->info.rate = RATE;
	if (sink) {
		n->info.channels = XIOS_AUDIO_DEFAULT_CHANNELS;
		n->info.position[0] = SPA_AUDIO_CHANNEL_FL;
		n->info.position[1] = SPA_AUDIO_CHANNEL_FR;
		n->tx = malloc(TX_SIZE);
		if (n->tx == NULL)
			return -errno;
	} else {
		n->info.channels = XIOS_MEDIA_DEFAULT_AUDIO_CHANNELS;
		n->info.position[0] = SPA_AUDIO_CHANNEL_MONO;
		n->rx = malloc(RX_SIZE);
		n->ring_data = malloc(RING_SIZE);
		if (n->rx == NULL || n->ring_data == NULL)
			return -errno;
	}
	n->frame_size = n->info.channels * sizeof(float);
	return 0;
}

static void node_free(struct impl *impl, struct node *n)
{
	if (n->stream)
		pw_stream_destroy(n->stream);
	if (impl->data_loop)
		pw_loop_invoke(impl->data_loop, do_close, 0, NULL, 0, true, n);
	pw_properties_free(n->props);
	free(n->socket_path);
	free(n->tx);
	free(n->rx);
	free(n->ring_data);
}

static void core_error(void *data, uint32_t id, int seq, int res, const char *message)
{
	struct impl *impl = data;
	pw_log_error("error id:%u seq:%d res:%d (%s): %s",
			id, seq, res, spa_strerror(res), message);
	if (id == PW_ID_CORE && res == -EPIPE)
		pw_impl_module_schedule_destroy(impl->module);
}

static const struct pw_core_events core_events = {
	PW_VERSION_CORE_EVENTS,
	.error = core_error,
};

static void core_destroy(void *data)
{
	struct impl *impl = data;
	spa_hook_remove(&impl->core_listener);
	impl->core = NULL;
	pw_impl_module_schedule_destroy(impl->module);
}

static const struct pw_proxy_events core_proxy_events = {
	.destroy = core_destroy,
};

static void impl_destroy(struct impl *impl)
{
	node_free(impl, &impl->sink);
	node_free(impl, &impl->source);
	if (impl->vol_thread_started) {
		pthread_mutex_lock(&impl->vol_lock);
		impl->vol_quit = true;
		pthread_cond_signal(&impl->vol_cond);
		pthread_mutex_unlock(&impl->vol_lock);
		pthread_join(impl->vol_thread, NULL);
	}
	pthread_mutex_destroy(&impl->vol_lock);
	pthread_cond_destroy(&impl->vol_cond);
	free(impl->sysint_path);
	if (impl->core && impl->do_disconnect)
		pw_core_disconnect(impl->core);
	if (impl->data_loop)
		pw_context_release_loop(impl->context, impl->data_loop);
	pw_properties_free(impl->props);
	free(impl);
}

static void module_destroy(void *data)
{
	struct impl *impl = data;
	spa_hook_remove(&impl->module_listener);
	impl_destroy(impl);
}

static const struct pw_impl_module_events module_events = {
	PW_VERSION_IMPL_MODULE_EVENTS,
	.destroy = module_destroy,
};

SPA_EXPORT
int pipewire__module_init(struct pw_impl_module *module, const char *args)
{
	struct pw_context *context = pw_impl_module_get_context(module);
	struct impl *impl;
	const char *str;
	bool want_sink, want_source;
	int res;

	PW_LOG_TOPIC_INIT(mod_topic);

	impl = calloc(1, sizeof(*impl));
	if (impl == NULL)
		return -errno;
	impl->sink.fd = impl->source.fd = -1;
	impl->module = module;
	impl->context = context;
	impl->vol_pending = impl->vol_last = impl->vol_initial = -1;
	pthread_mutex_init(&impl->vol_lock, NULL);
	pthread_cond_init(&impl->vol_cond, NULL);

	impl->props = pw_properties_new_string(args ? args : "");
	if (impl->props == NULL) {
		res = -errno;
		goto error;
	}

	impl->data_loop = pw_context_acquire_loop(context, &impl->props->dict);
	if (impl->data_loop == NULL) {
		res = -errno;
		pw_log_error("can't get a data loop: %m");
		goto error;
	}

	want_sink = !((str = pw_properties_get(impl->props, "sink.disabled")) && spa_atob(str));
	want_source = !((str = pw_properties_get(impl->props, "source.disabled")) && spa_atob(str));

	impl->hw_volume = want_sink &&
		!((str = pw_properties_get(impl->props, "sink.hw-volume")) && !spa_atob(str));
	str = pw_properties_get(impl->props, "sysint.socket");
	if (str == NULL || *str == '\0')
		str = getenv("XIOS_SYSINT_SOCK");	/* a slot's own sysintd (xios-session) */
	impl->sysint_path = strdup(str && *str ? str : DEFAULT_SYSINT_SOCKET);
	if (impl->sysint_path == NULL) {
		res = -errno;
		goto error;
	}
	if (impl->hw_volume) {
		impl->vol_initial = sysint_query_volume(impl);
		if ((res = -pthread_create(&impl->vol_thread, NULL, vol_thread_func, impl)) < 0)
			goto error;
		impl->vol_thread_started = true;
	}

	if ((res = node_init(impl, &impl->sink, PW_DIRECTION_INPUT)) < 0 ||
	    (res = node_init(impl, &impl->source, PW_DIRECTION_OUTPUT)) < 0)
		goto error;

	impl->core = pw_context_get_object(context, PW_TYPE_INTERFACE_Core);
	if (impl->core == NULL) {
		str = pw_properties_get(impl->props, PW_KEY_REMOTE_NAME);
		impl->core = pw_context_connect(context,
				pw_properties_new(PW_KEY_REMOTE_NAME, str, NULL), 0);
		impl->do_disconnect = true;
	}
	if (impl->core == NULL) {
		res = -errno;
		pw_log_error("can't connect: %m");
		goto error;
	}
	pw_proxy_add_listener((struct pw_proxy *)impl->core, &impl->core_proxy_listener,
			&core_proxy_events, impl);
	pw_core_add_listener(impl->core, &impl->core_listener, &core_events, impl);

	if (want_sink && (res = node_create(impl, &impl->sink)) < 0)
		goto error;
	if (want_source && (res = node_create(impl, &impl->source)) < 0)
		goto error;

	pw_impl_module_add_listener(module, &impl->module_listener, &module_events, impl);
	pw_impl_module_update_properties(module, &SPA_DICT_INIT_ARRAY(module_props));
	return 0;

error:
	pw_log_error("module-xios: %s", spa_strerror(res));
	impl_destroy(impl);
	return res;
}
