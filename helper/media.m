// Runs inside /usr/bin/perl, because since 15.4 macOS only tells Apple's own programs what is playing.
// Idea: github.com/ungive/mediaremote-adapter (BSD-3), the code here is newly written.
// One line of input each: "info", "seek <seconds>" or "command <number>". The answer to "info" is one line of JSON.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <math.h>

typedef void (*InfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*SeekFn)(double);
typedef bool (*CommandFn)(int, CFDictionaryRef);

static double number(id value) { return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : NAN; }

__attribute__((visibility("default"))) void kanten_media(void) {
    void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    InfoFn getInfo = mr ? (InfoFn)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo") : NULL;
    SeekFn seek = mr ? (SeekFn)dlsym(mr, "MRMediaRemoteSetElapsedTime") : NULL;
    CommandFn command = mr ? (CommandFn)dlsym(mr, "MRMediaRemoteSendCommand") : NULL;
    dispatch_queue_t q = dispatch_queue_create("kanten.media", DISPATCH_QUEUE_SERIAL);
    char line[256];
    // When the main app ends, the input closes and the helper stops.
    while (fgets(line, sizeof line, stdin)) {
        @autoreleasepool {
            if (strncmp(line, "seek ", 5) == 0) {
                double target = atof(line + 5);
                if (seek && isfinite(target) && target >= 0) seek(target);
                continue;
            }
            if (strncmp(line, "command ", 8) == 0) {
                int which = atoi(line + 8);  // 2 play/pause, 4 next, 5 previous track
                if (command && (which == 2 || which == 4 || which == 5)) command(which, NULL);
                continue;
            }
            if (strncmp(line, "info", 4) != 0) continue;
            NSMutableDictionary *answer = [NSMutableDictionary dictionary];
            dispatch_semaphore_t done = dispatch_semaphore_create(0);
            if (getInfo) {
                getInfo(q, ^(CFDictionaryRef raw) {
                    NSDictionary *i = (__bridge NSDictionary *)raw;
                    double duration = number(i[@"kMRMediaRemoteNowPlayingInfoDuration"]);
                    double time = number(i[@"kMRMediaRemoteNowPlayingInfoElapsedTime"]);
                    double rate = number(i[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"]);
                    NSDate *stamp = i[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                    if (isfinite(time) && isfinite(rate) && [stamp isKindOfClass:NSDate.class])
                        time += MAX(0, -stamp.timeIntervalSinceNow) * rate;
                    @synchronized (answer) {
                        answer[@"isPlaying"] = i.count > 0 ? @YES : @NO;
                        if (isfinite(rate)) answer[@"rate"] = @(rate);
                        if (isfinite(duration)) answer[@"duration"] = @(duration);
                        if (isfinite(time)) answer[@"time"] = @(time);
                        NSString *title = i[@"kMRMediaRemoteNowPlayingInfoTitle"];
                        if ([title isKindOfClass:NSString.class]) answer[@"title"] = title;
                    }
                    dispatch_semaphore_signal(done);
                });
                dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC));
            }
            @synchronized (answer) {
                NSData *json = [NSJSONSerialization dataWithJSONObject:answer options:0 error:nil];
                fwrite(json.bytes, 1, json.length, stdout);
            }
            fputc('\n', stdout);
            fflush(stdout);
        }
    }
}
