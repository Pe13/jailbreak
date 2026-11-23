/* routeinfo: print the AVAudioSession route and the output channel counts iOS offers on it.
 *   routeinfo [want-channels]   (asks for that many output channels after activating)
 * Needs the audio entitlements (linux-build/audio/audio.xml). */
#import <AVFoundation/AVFoundation.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
  @autoreleasepool {
    AVAudioSession *s = [AVAudioSession sharedInstance]; NSError *e = nil;
    [s setCategory:AVAudioSessionCategoryPlayback error:&e];
    [s setActive:YES error:&e];
    if (e) printf("activate error: %s\n", e.localizedDescription.UTF8String);
    printf("max out %ld, out %ld\n", (long)s.maximumOutputNumberOfChannels, (long)s.outputNumberOfChannels);
    if (argc > 1) {
      e = nil; [s setPreferredOutputNumberOfChannels:atoi(argv[1]) error:&e];
      printf("preferred %d: %s -> out %ld\n", atoi(argv[1]), e ? e.localizedDescription.UTF8String : "ok", (long)s.outputNumberOfChannels);
    }
    for (AVAudioSessionPortDescription *p in s.currentRoute.outputs) {
      printf("port %s type %s channels %lu\n", p.portName.UTF8String, p.portType.UTF8String, (unsigned long)p.channels.count);
      for (AVAudioSessionChannelDescription *c in p.channels) printf("  ch %lu %s\n", (unsigned long)c.channelNumber, c.channelName.UTF8String);
    }
  }
  return 0;
}
