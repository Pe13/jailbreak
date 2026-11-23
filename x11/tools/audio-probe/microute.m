/* microute: print the input route and, with "builtin", prefer the iPad's own microphone
 * for <seconds> while the process holds a PlayAndRecord session (a connected USB audio
 * interface otherwise takes the input too).   microute [builtin] [seconds]
 * Needs the audio entitlements (linux-build/audio/audio.xml). */
#import <AVFoundation/AVFoundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static void show(AVAudioSession *s) {
  for (AVAudioSessionPortDescription *p in s.currentRoute.inputs) printf("input: %s (%s)\n", p.portName.UTF8String, p.portType.UTF8String);
  for (AVAudioSessionPortDescription *p in s.currentRoute.outputs) printf("output: %s (%s)\n", p.portName.UTF8String, p.portType.UTF8String);
  fflush(stdout);
}
int main(int argc, char **argv) {
  @autoreleasepool {
    AVAudioSession *s = [AVAudioSession sharedInstance]; NSError *e = nil;
    [s setCategory:AVAudioSessionCategoryPlayAndRecord withOptions:AVAudioSessionCategoryOptionMixWithOthers error:&e];
    [s setActive:YES error:&e];
    show(s);
    if (argc > 1 && !strcmp(argv[1], "builtin")) {
      for (AVAudioSessionPortDescription *p in s.availableInputs)
        if ([p.portType isEqualToString:AVAudioSessionPortBuiltInMic]) { e = nil; [s setPreferredInput:p error:&e]; printf("prefer built-in mic: %s\n", e ? e.localizedDescription.UTF8String : "ok"); }
      show(s);
      sleep(argc > 2 ? atoi(argv[2]) : 60);
    }
  }
  return 0;
}
