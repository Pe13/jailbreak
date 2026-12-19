/* audio-probe: measure the Xios audio path through PortAudio's PulseAudio host.
 *
 *   audio-probe list
 *   audio-probe play  <out-dev> <seconds> <frames> <suggested-ms>      440 Hz tone, reports callback timing
 *   audio-probe rt    <in-dev>  <seconds> <frames> <suggested-ms> [click-spacing-s]
 *        click loopback on two streams (see rt_cb): a click is written to the "xios" sink and
 *        searched for in <in-dev> (xios.monitor = digital, xios_mic = over the air).
 *        Prints one line per click (time, round trip in ms) and a summary.
 *   audio-probe detect <in-dev> <seconds> <frames> <suggested-ms>      print onset times (pair with rio.m)
 *   audio-probe rec   <in-dev>  <seconds> <frames> <suggested-ms>      input only: frames delivered per wall second
 *   audio-probe ios [seconds]                                          play the tone through the iOS RemoteIO host
 *   audio-probe once [buffers] [complete|abort] [runs]                 iOS host: the callback ends the stream after
 *        <buffers> (default 188 = 1 s at 256); checks Pa_IsStreamActive drops, the finished callback fires
 *        once and the callback is not called again; then Pa_StopStream, and again for <runs> (default 2)
 *
 * XIOS_PROBE_THR lowers the click detection floor (default 0.02, always at least 4x the noise peak).
 * rt writes to the "xios" sink unless XIOS_PROBE_OUT names another (for example xios.cue).
 * Device names are the PulseAudio ones: "xios", "xios.monitor", "xios_mic", "Default Sink".
 * Run as mobile with PULSE_SERVER=unix:/var/jb/tmp/pulse/native.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <time.h>
#include <portaudio.h>

static unsigned long frames_req;
static double now(void){ struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }

static int find_dev(PaHostApiTypeId type, const char *name, int want_out){
  for(int i=0;i<Pa_GetDeviceCount();i++){
    const PaDeviceInfo *d=Pa_GetDeviceInfo(i);
    if(Pa_GetHostApiInfo(d->hostApi)->type!=type) continue;
    if(strcmp(d->name,name)) continue;
    if(want_out? d->maxOutputChannels>0 : d->maxInputChannels>0) return i;
  }
  return -1;
}

typedef struct {
  unsigned long pos, cbs; double last_t, max_gap, sum_gap; long under, over; double phase;
  /* rt */
  int inch; double spacing; unsigned long warm; float thr; float noise_peak;
  int nclicks, cur; unsigned long click_pos[4096]; double rt_ms[4096]; double rt_at[4096];
  unsigned long click_len; unsigned long lcg; unsigned long noin, small, big; double t0, last_t_det;
} S;

static void gap(S *s, PaStreamCallbackFlags f){
  double t=now(); if(s->last_t){ double g=t-s->last_t; if(g>s->max_gap) s->max_gap=g; s->sum_gap+=g; } s->last_t=t;
  s->cbs++; if(f&paOutputUnderflow) s->under++; if(f&paInputOverflow) s->over++;
}

static int play_cb(const void*in,void*out,unsigned long n,const PaStreamCallbackTimeInfo*t,PaStreamCallbackFlags f,void*u){
  S*s=u; float*o=out; gap(s,f);
  for(unsigned long i=0;i<n;i++){ float v=0.2f*sinf((float)s->phase); s->phase+=2*M_PI*440.0/48000.0; if(s->phase>2*M_PI) s->phase-=2*M_PI; *o++=v; *o++=v; }
  s->pos+=n; return paContinue; }

/* rt: two separate streams (PortAudio's PulseAudio host runs a duplex stream across two
 * different devices at twice real time), timed on one monotonic clock. The output callback
 * writes a click when its time comes; the input callback detects it; the delay is
 * detection time minus write time. Includes the input's own delivery delay (about one buffer). */
typedef struct { double spacing, next, t_in0, last_det, tw[4096], rt[4096]; int nc, nd, armed; float noise, thr; unsigned long lcg, left; int inch; unsigned long in_frames; } R;
static R rr;

static int rt_out_cb(const void*in,void*out,unsigned long n,const PaStreamCallbackTimeInfo*t,PaStreamCallbackFlags f,void*u){
  S*s=u; float*o=out; gap(s,f);
  double tn=now();
  for(unsigned long k=0;k<n;k++){
    float v=0;
    if(rr.armed && rr.left==0 && tn>=rr.next && rr.nc<4096){ rr.tw[rr.nc++]=tn; rr.left=s->click_len; rr.next+=rr.spacing; }
    if(rr.left){ rr.left--; rr.lcg=rr.lcg*1664525u+1013904223u; v=0.6f*(((rr.lcg>>9)&0xffff)/32768.0f-1.0f); }
    o[2*k]=v; o[2*k+1]=v;
  }
  s->pos+=n; return paContinue; }

static int rt_in_cb(const void*in,void*out,unsigned long n,const PaStreamCallbackTimeInfo*t,PaStreamCallbackFlags f,void*u){
  S*s=u; const float*ip=in; gap(s,f); double tn=now();
  if(!rr.t_in0) rr.t_in0=tn;
  for(unsigned long k=0;k<n;k++){
    float a=ip?fabsf(ip[k*rr.inch]):0;
    if(!rr.armed){
      if(tn-rr.t_in0>0.3 && a>rr.noise) rr.noise=a;
      continue; }
    double td=tn-(double)(n-k)/48000.0;
    if(a>rr.thr && td>rr.last_det+0.3 && rr.nc>rr.nd && td>rr.tw[rr.nd]){
      /* assign to the latest click sent before this onset; earlier unmatched ones were not heard */
      int j=rr.nc-1; while(j>rr.nd && rr.tw[j]>td) j--;
      for(int m=rr.nd;m<j;m++) rr.rt[m]=-1;
      rr.rt[j]=(td-rr.tw[j])*1000; rr.nd=j+1; rr.last_det=td;
    }
  }
  if(!rr.armed && tn-rr.t_in0>1.3){ rr.thr=fmaxf(getenv("XIOS_PROBE_THR")?(float)atof(getenv("XIOS_PROBE_THR")):0.02f,4*rr.noise); rr.armed=1; rr.next=tn+0.5; }
  s->pos+=n; return paContinue; }

static int rec_cb(const void*in,void*out,unsigned long n,const PaStreamCallbackTimeInfo*t,PaStreamCallbackFlags f,void*u){
  S*s=u; const float*ip=in; gap(s,f); if(!s->t0) s->t0=now();
  double e=0; if(ip) for(unsigned long k=0;k<n;k++) e+=ip[k*s->inch]*ip[k*s->inch];
  s->phase+=e; s->pos+=n; return paContinue; }

/* detect: input only; prints the monotonic time of each click-like onset (same clock as rio). */
static int det_cb(const void*in,void*out,unsigned long n,const PaStreamCallbackTimeInfo*t,PaStreamCallbackFlags f,void*u){
  S*s=u; const float*ip=in; gap(s,f); double tn=now(); if(!s->t0) s->t0=tn;
  for(unsigned long k=0;k<n;k++){
    float a=ip?fabsf(ip[k*s->inch]):0;
    if(tn-s->t0<1.3){ if(tn-s->t0>0.3 && a>s->noise_peak) s->noise_peak=a; continue; }
    if(!s->thr) s->thr=fmaxf(0.02f,4*s->noise_peak);
    if(a>s->thr && tn-(double)(n-k)/48000.0 > s->last_t_det+0.3){ s->last_t_det=tn-(double)(n-k)/48000.0; printf("heard %.6f\n",s->last_t_det); }
  }
  s->pos+=n; return paContinue; }

/* once: the tone, ending the stream after s->spacing buffers with paComplete or paAbort. */
typedef struct { S s; unsigned long limit; int ret; volatile int finished; volatile double t_last, t_fin; volatile unsigned long after; } O;
static int once_cb(const void*in,void*out,unsigned long n,const PaStreamCallbackTimeInfo*t,PaStreamCallbackFlags f,void*u){
  O*o=u; if(o->s.cbs>=o->limit){ o->after++; }
  play_cb(in,out,n,t,f,&o->s); o->t_last=now();
  return o->s.cbs>=o->limit? o->ret : paContinue; }
static void once_fin(void*u){ O*o=u; o->finished++; o->t_fin=now(); }

static int cmp(const void*a,const void*b){ double x=*(double*)a,y=*(double*)b; return (x>y)-(x<y); }

int main(int argc,char**argv){
  if(argc<2){ fprintf(stderr,"usage: see source\n"); return 1; }
  setvbuf(stdout,NULL,_IOLBF,0); /* results reach a log file even if a later stop hangs */
  PaError e=Pa_Initialize(); if(e){ printf("init: %s\n",Pa_GetErrorText(e)); return 1; }
  const char*cmd=argv[1];
  if(!strcmp(cmd,"list")){
    for(int i=0;i<Pa_GetHostApiCount();i++){const PaHostApiInfo*h=Pa_GetHostApiInfo(i);printf("host %d: %s type=%d\n",i,h->name,h->type);}
    for(int i=0;i<Pa_GetDeviceCount();i++){const PaDeviceInfo*d=Pa_GetDeviceInfo(i);printf(" dev %d [%s] \"%s\" in=%d out=%d\n",i,Pa_GetHostApiInfo(d->hostApi)->name,d->name,d->maxInputChannels,d->maxOutputChannels);}
    return 0; }
  if(!strcmp(cmd,"ios")){
    PaHostApiIndex h=Pa_HostApiTypeIdToHostApiIndex(paCoreAudio); if(h<0){ printf("no iOS host\n"); return 2; }
    PaStreamParameters p={0}; p.device=Pa_GetHostApiInfo(h)->defaultOutputDevice; p.channelCount=2; p.sampleFormat=paFloat32; p.suggestedLatency=0.01;
    S s={0}; PaStream*st; e=Pa_OpenStream(&st,NULL,&p,48000,256,paNoFlag,play_cb,&s);
    printf("iOS host open: %s\n",e?Pa_GetErrorText(e):"ok");
    if(!e){ e=Pa_StartStream(st); printf("iOS host start: %s\n",e?Pa_GetErrorText(e):"ok"); if(!e){ int ms=argc>2?atoi(argv[2])*1000:1500; Pa_Sleep(ms); printf("callbacks in %d ms: %lu\n",ms,s.cbs); Pa_StopStream(st);} Pa_CloseStream(st);} 
    return 0; }
  if(!strcmp(cmd,"once")){
    PaHostApiIndex h=Pa_HostApiTypeIdToHostApiIndex(paCoreAudio); if(h<0){ printf("no iOS host\n"); return 2; }
    PaStreamParameters p={0}; p.device=Pa_GetHostApiInfo(h)->defaultOutputDevice; p.channelCount=2; p.sampleFormat=paFloat32; p.suggestedLatency=0.01;
    O o={0}; o.limit=argc>2?strtoul(argv[2],0,10):188; o.ret=(argc>3&&!strcmp(argv[3],"abort"))?paAbort:paComplete;
    int runs=argc>4?atoi(argv[4]):2, bad=0; PaStream*st;
    e=Pa_OpenStream(&st,NULL,&p,48000,256,paNoFlag,once_cb,&o); if(e){ printf("open: %s\n",Pa_GetErrorText(e)); return 1; }
    Pa_SetStreamFinishedCallback(st,once_fin);
    for(int r=0;r<runs;r++){
      memset(&o.s,0,sizeof o.s); o.finished=0; o.after=0; o.t_last=o.t_fin=0;
      double t0=now(); e=Pa_StartStream(st); if(e){ printf("start: %s\n",Pa_GetErrorText(e)); return 1; }
      double t_inactive=0; while(now()-t0 < o.limit*256/48000.0+3.0){ if(!Pa_IsStreamActive(st)){ t_inactive=now(); break; } Pa_Sleep(1); }
      Pa_Sleep(300); /* would the callback run again? */
      unsigned long cbs=o.s.cbs, after=o.after; int fin=o.finished, active=Pa_IsStreamActive(st), stopped=Pa_IsStreamStopped(st);
      double ts=now(); PaError se=Pa_StopStream(st); double stop_ms=(now()-ts)*1000;
      int fin2=o.finished;
      printf("run %d (%s after %lu buffers): callbacks %lu (extra after the end %lu), inactive %s %.1f ms after the last callback, "
             "finished %d (%.1f ms after it), active %d stopped %d before Pa_StopStream; Pa_StopStream %s %.1f ms, finished after it %d\n",
             r, o.ret==paAbort?"paAbort":"paComplete", o.limit, cbs, after, t_inactive?"yes":"NO",
             t_inactive?(t_inactive-o.t_last)*1000:0, fin, o.t_fin?(o.t_fin-o.t_last)*1000:0, active, stopped,
             se?Pa_GetErrorText(se):"ok", stop_ms, fin2);
      if(!t_inactive||fin!=1||fin2!=1||after>0||cbs!=o.limit) bad=1;
    }
    Pa_CloseStream(st); Pa_Terminate(); printf("%s\n",bad?"FAIL":"PASS"); return bad; }
  if(argc<6){ fprintf(stderr,"usage: see source\n"); return 1; }
  PaHostApiTypeId pul=paPulseAudio;
  S *s=calloc(1,sizeof(S)); s->lcg=12345; s->click_len=144; s->spacing= argc>6?atof(argv[6]):1.0;
  int secs=atoi(argv[3]); unsigned long frames=strtoul(argv[4],0,10); frames_req=frames; double sug=atof(argv[5])/1000.0;
  PaStream*st, *stIn=NULL; S*sIn=NULL; PaStreamParameters op={0},ipm={0}; PaError er;
  if(!strcmp(cmd,"play")){
    int od=find_dev(pul,argv[2],1); if(od<0){ printf("no output device %s\n",argv[2]); return 2; }
    op.device=od; op.channelCount=2; op.sampleFormat=paFloat32; op.suggestedLatency=sug;
    er=Pa_OpenStream(&st,NULL,&op,48000,frames,paNoFlag,play_cb,s);
  } else if(!strcmp(cmd,"detect")){
    int id=find_dev(pul,argv[2],0); if(id<0){ printf("no input device %s\n",argv[2]); return 2; }
    s->inch=Pa_GetDeviceInfo(id)->maxInputChannels>1?2:1;
    ipm.device=id; ipm.channelCount=s->inch; ipm.sampleFormat=paFloat32; ipm.suggestedLatency=sug;
    er=Pa_OpenStream(&st,&ipm,NULL,48000,frames,paNoFlag,det_cb,s);
  } else if(!strcmp(cmd,"rec")){
    int id=find_dev(pul,argv[2],0); if(id<0){ printf("no input device %s\n",argv[2]); return 2; }
    s->inch=Pa_GetDeviceInfo(id)->maxInputChannels>1?2:1;
    ipm.device=id; ipm.channelCount=s->inch; ipm.sampleFormat=paFloat32; ipm.suggestedLatency=sug;
    er=Pa_OpenStream(&st,&ipm,NULL,48000,frames,paNoFlag,rec_cb,s);
  } else if(!strcmp(cmd,"rt")){
    int id=find_dev(pul,argv[2],0), od=find_dev(pul,getenv("XIOS_PROBE_OUT")?getenv("XIOS_PROBE_OUT"):"xios",1); if(id<0||od<0){ printf("no device in=%d out=%d\n",id,od); return 2; }
    rr.inch=Pa_GetDeviceInfo(id)->maxInputChannels>1?2:1; rr.spacing=s->spacing; rr.lcg=12345;
    ipm.device=id; ipm.channelCount=rr.inch; ipm.sampleFormat=paFloat32; ipm.suggestedLatency=sug;
    op.device=od; op.channelCount=2; op.sampleFormat=paFloat32; op.suggestedLatency=sug;
    S *si2=calloc(1,sizeof(S)); si2->inch=rr.inch;
    er=Pa_OpenStream(&st,NULL,&op,48000,frames,paNoFlag,rt_out_cb,s);
    if(!er) er=Pa_OpenStream(&stIn,&ipm,NULL,48000,frames,paNoFlag,rt_in_cb,si2);
    sIn=si2;
  } else { printf("unknown command\n"); return 1; }
  if(er){ printf("open: %s\n",Pa_GetErrorText(er)); return 3; }
  if(stIn){ er=Pa_StartStream(stIn); if(er){ printf("start in: %s\n",Pa_GetErrorText(er)); return 4; } }
  er=Pa_StartStream(st); if(er){ printf("start: %s\n",Pa_GetErrorText(er)); return 4; }
  const PaStreamInfo*si=Pa_GetStreamInfo(st);
  printf("running %ds frames=%lu suggested=%.0fms (host-reported out latency %.1f ms, in %.1f ms)\n",secs,frames,sug*1000,si->outputLatency*1000,si->inputLatency*1000); fflush(stdout);
  Pa_Sleep(secs*1000);
  printf("callbacks=%lu max-gap=%.1fms mean-gap=%.2fms underflow-flags=%ld overflow-flags=%ld\n",s->cbs,s->max_gap*1000,s->cbs>1?s->sum_gap/(s->cbs-1)*1000:0,s->under,s->over);
  if(!strcmp(cmd,"rec")){ double el=now()-s->t0; printf("input frames=%lu in %.2fs wall (%.0f frames/s, nominal 48000) rms=%.4f\n",s->pos,el,s->pos/el,sqrt(s->phase/s->pos)); }
  if(!strcmp(cmd,"rt")){
    printf("input: frames=%lu callbacks=%lu max-gap=%.1fms  noise-peak=%.4f threshold=%.4f  clicks sent=%d detected=%d\n",sIn->pos,sIn->cbs,sIn->max_gap*1000,rr.noise,rr.thr,rr.nc,rr.nd);
    double v[4096]; int n=0;
    int miss=rr.nc-rr.nd;
    for(int i=0;i<rr.nd;i++){ if(rr.rt[i]<0){ printf("click %3d at %7.2fs  NOT HEARD\n",i,rr.tw[i]-rr.t_in0); miss++; } else { printf("click %3d at %7.2fs  rt=%.1f ms\n",i,rr.tw[i]-rr.t_in0,rr.rt[i]); v[n++]=rr.rt[i]; } }
    if(n){ double sum=0; for(int i=0;i<n;i++) sum+=v[i]; double mean=sum/n, var=0; for(int i=0;i<n;i++) var+=(v[i]-mean)*(v[i]-mean);
      qsort(v,n,sizeof(double),cmp); printf("SUMMARY rt n=%d missed=%d min=%.1f median=%.1f mean=%.1f max=%.1f std=%.2f ms\n",n,miss,v[0],v[n/2],mean,v[n-1],sqrt(var/n)); }
    else printf("SUMMARY rt: no clicks detected\n");
  }
  Pa_StopStream(st); Pa_CloseStream(st); if(stIn){ Pa_StopStream(stIn); Pa_CloseStream(stIn);} Pa_Terminate(); return 0; }
