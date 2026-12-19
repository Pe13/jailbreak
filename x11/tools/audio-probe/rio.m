/* rio: play a click train straight through RemoteIO from a plain process (no PulseAudio),
 * to find out what a desktop app could get by owning its own audio session.
 *
 *   rio <seconds> <click-spacing-s> [io-buffer-ms] [flags]    flags: after (ask after setActive), rec (PlayAndRecord), meas (Measurement mode), rate (ask 48000 Hz),
 *        mix (MixWithOthers: share the output with xios-audiod instead of interrupting it)
 *
 * Prints "click <monotonic-seconds>" when a click is handed to RemoteIO, and the IO buffer
 * iOS granted. Pair it with `audio-probe detect xios_mic <seconds>` (same monotonic clock).
 * Needs the audio entitlements (linux-build/audio/audio.xml) and mobile or root. */
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

static double now(void){ struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }
static double g_spacing, g_next; static unsigned g_left, g_lcg = 12345; static int g_n; static UInt32 g_frames_seen[4]; static int g_calls;

static OSStatus render(void*ref, AudioUnitRenderActionFlags*fl, const AudioTimeStamp*ts, UInt32 bus, UInt32 frames, AudioBufferList*io){
  int16_t*o=io->mBuffers[0].mData; double t=now(); if(g_calls<4) g_frames_seen[g_calls]=frames; g_calls++;
  for(UInt32 i=0;i<frames;i++){
    int16_t v=0;
    if(!g_left && t>=g_next){ g_left=144; g_next+=g_spacing; printf("click %.6f\n",t); g_n++; }
    if(g_left){ g_left--; g_lcg=g_lcg*1664525u+1013904223u; v=(int16_t)((((g_lcg>>9)&0xffff)-32768)*0.6); }
    o[2*i]=v; o[2*i+1]=v;
  }
  return noErr; }

int main(int argc,char**argv){
  if(argc<3){ fprintf(stderr,"usage: rio <seconds> <spacing-s> [io-buffer-ms]\n"); return 1; }
  int secs=atoi(argv[1]); g_spacing=atof(argv[2]); double iob=argc>3?atof(argv[3])/1000.0:0.005; const char*fl=argc>4?argv[4]:"";
  @autoreleasepool {
    AVAudioSession*s=[AVAudioSession sharedInstance]; NSError*e=nil;
    BOOL rec=strstr(fl,"rec")!=NULL;
    if(![s setCategory:rec?AVAudioSessionCategoryPlayAndRecord:AVAudioSessionCategoryPlayback mode:strstr(fl,"meas")?AVAudioSessionModeMeasurement:AVAudioSessionModeDefault options:strstr(fl,"mix")?AVAudioSessionCategoryOptionMixWithOthers:0 error:&e]){ printf("setCategory: %s\n",e.localizedDescription.UTF8String); return 2; }
    if(strstr(fl,"rate")) [s setPreferredSampleRate:48000 error:nil];
    if(!strstr(fl,"after")) [s setPreferredIOBufferDuration:iob error:nil];
    if(![s setActive:YES error:&e]){ printf("setActive: %s\n",e.localizedDescription.UTF8String); return 3; }
    if(strstr(fl,"after")){ NSError*e2=nil; BOOL ok=[s setPreferredIOBufferDuration:iob error:&e2]; printf("set after active: %s %s\n",ok?"ok":"failed",e2?e2.localizedDescription.UTF8String:""); }
    printf("hardware sample rate %.0f, session rate %.0f\n",s.sampleRate,s.sampleRate);
    printf("session active, route=%s, IO buffer %.1f ms (asked %.1f), output latency %.1f ms\n",s.currentRoute.outputs.firstObject.portType.UTF8String,s.IOBufferDuration*1000,iob*1000,s.outputLatency*1000);
    AudioComponentDescription d={kAudioUnitType_Output,kAudioUnitSubType_RemoteIO,kAudioUnitManufacturer_Apple,0,0};
    AudioComponent c=AudioComponentFindNext(NULL,&d); AudioUnit u; OSStatus r=AudioComponentInstanceNew(c,&u); if(r){ printf("instance %d\n",(int)r); return 4; }
    AudioStreamBasicDescription f={0}; f.mSampleRate=48000; f.mFormatID=kAudioFormatLinearPCM; f.mFormatFlags=kAudioFormatFlagIsSignedInteger|kAudioFormatFlagIsPacked;
    f.mBitsPerChannel=16; f.mChannelsPerFrame=2; f.mBytesPerFrame=4; f.mFramesPerPacket=1; f.mBytesPerPacket=4;
    r=AudioUnitSetProperty(u,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Input,0,&f,sizeof f); if(r){ printf("format %d\n",(int)r); return 5; }
    AURenderCallbackStruct cb={render,NULL}; AudioUnitSetProperty(u,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,0,&cb,sizeof cb);
    if((r=AudioUnitInitialize(u))){ printf("init %d\n",(int)r); return 6; }
    g_next=now()+1.0; if((r=AudioOutputUnitStart(u))){ printf("start %d\n",(int)r); return 7; }
    printf("started; IO buffer now %.1f ms\n",s.IOBufferDuration*1000); fflush(stdout);
    sleep(secs); AudioOutputUnitStop(u); [s setActive:NO error:nil]; printf("clicks played: %d; frames per render call: %u %u %u %u (calls %d)\n",g_n,g_frames_seen[0],g_frames_seen[1],g_frames_seen[2],g_frames_seen[3],g_calls);
  }
  return 0; }
