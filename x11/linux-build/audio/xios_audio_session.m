#include "xios_audio_session.h"

#import <AVFoundation/AVFoundation.h>

/*
 * Put the daemon's process audio session into a playback-capable state before we
 * open RemoteIO. Without this, iOS gives a process the SoloAmbient category by
 * default, which is silenced by the hardware mute switch and when the screen
 * locks. Desktop audio should behave like media playback: keep going regardless
 * of the mute switch and survive the screen locking, which is what the Playback
 * category provides.
 *
 * xios-audiod only holds the session while clients are sending audio, and
 * deactivates it once the output has gone idle (see xios-audiod.c).
 */
int xios_audio_session_activate(char *route, size_t route_len, int *out_channels) {
    @autoreleasepool {
        AVAudioSession *session = [AVAudioSession sharedInstance];
        NSError *err = nil;

        /* MixWithOthers: a desktop program with its own session (Mixxx on PortAudio's
         * "iOS Audio" host) plays next to us instead of being interrupted when we
         * activate, and we keep playing when it does. */
        if (![session setCategory:AVAudioSessionCategoryPlayback
                      withOptions:AVAudioSessionCategoryOptionMixWithOthers
                            error:&err]) {
            fprintf(stderr, "xios-audiod: setCategory(Playback) failed: %s\n",
                    err ? err.localizedDescription.UTF8String : "unknown");
            return -1;
        }
        /* Small IO buffer: the default is 1024 frames (21 ms). This is a request;
         * the actual value is logged below. */
        [session setPreferredIOBufferDuration:0.005 error:nil];
        if (![session setActive:YES error:&err]) {
            fprintf(stderr, "xios-audiod: AVAudioSession setActive failed: %s\n",
                    err ? err.localizedDescription.UTF8String : "unknown");
            return -1;
        }
        if (out_channels) {
            /* A USB interface can offer more than two outputs (a DJ controller: 1-2 main,
             * 3-4 headphones). Ask for up to four; the daemon plays a headphone cue there. */
            NSInteger max = session.maximumOutputNumberOfChannels;
            NSInteger want = max >= 4 ? 4 : 2;
            [session setPreferredOutputNumberOfChannels:want error:nil];
            NSInteger got = session.outputNumberOfChannels;
            *out_channels = got >= 4 ? 4 : 2;
            fprintf(stderr, "xios-audiod: route offers %ld output channels, using %d\n", (long)max, *out_channels);
        }
        if (route && route_len) {
            const char *port = session.currentRoute.outputs.firstObject.portType.UTF8String;
            snprintf(route, route_len, "%s", port ? port : "unknown");
        }
        fprintf(stderr, "xios-audiod: IO buffer %.1f ms (requested 5.0)\n", session.IOBufferDuration * 1000.0);
    }
    return 0;
}

int xios_audio_session_deactivate(void) {
    @autoreleasepool {
        NSError *err = nil;
        if (![[AVAudioSession sharedInstance]
                    setActive:NO
                  withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                        error:&err]) {
            fprintf(stderr, "xios-audiod: AVAudioSession deactivate failed: %s\n",
                    err ? err.localizedDescription.UTF8String : "unknown");
            return -1;
        }
    }
    return 0;
}
