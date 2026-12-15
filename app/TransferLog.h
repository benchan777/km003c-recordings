#pragma once

// The job and window share this object only. Keeping a log must not retain
// the graph, the downloaded file or the user's save destination.
@interface KMTransferLog : NSObject {
    NSMutableArray<NSString *> *_events, *_summary;
    NSUInteger _count, _attempt, _ticks;
    NSTimeInterval _start, _lastProgress, _lastTick, _longestGap;
    unsigned long long _completionUS, _readUS;
    int _previous, _beforeGap, _total;
    NSString *_heading, *_outcome;
}
- (instancetype)initWithRequest:(NSDictionary *)request;
- (void)note:(NSString *)message;
- (void)helper:(NSString *)message;
- (void)progress:(int)count total:(int)total;
- (void)beginAttempt;
- (void)tick:(NSDictionary *)progress;
- (void)finish:(NSString *)outcome;
- (NSString *)snapshot;
@end

@implementation KMTransferLog
- (instancetype)initWithRequest:(NSDictionary *)request {
    if ((self=[super init])) {
        _start=_lastTick=NSProcessInfo.processInfo.systemUptime;
        _events=[NSMutableArray array]; _summary=[NSMutableArray array];
        _outcome=@"In progress";
        NSDictionary *info=NSBundle.mainBundle.infoDictionary;
        NSDictionary *item=request[@"item"];
        NSString *mode=[request[@"kind"] isEqual:@"graph"]?@"Direct graph":([request[@"csv"] boolValue]?@"CSV":@"Raw JSON");
        _heading=[NSString stringWithFormat:@"KM003C %@ (%@) | %@ | %@ | %@\n%@ readings, %@ ms interval | nusb 0.2.7 | 25 ms recheck",
            info[@"CFBundleShortVersionString"],info[@"CFBundleVersion"],
            NSProcessInfo.processInfo.operatingSystemVersionString,
#if defined(__arm64__)
            @"arm64",
#else
            @"x86_64",
#endif
            mode,item[@"sample_count"],item[@"interval_ms"]];
        [self note:@"Job created"];
    }
    return self;
}
- (void)append:(NSString *)line important:(BOOL)important {
    @synchronized(self) {
        NSString *entry=[NSString stringWithFormat:@"%9.3f  %@",1000*(NSProcessInfo.processInfo.systemUptime-_start),line];
        if(important && _summary.count<256)[_summary addObject:entry];
        // Keep the first 64 events and a circular buffer of the last 4096.
        if(_count<4160)[_events addObject:entry];
        else _events[64+(_count-64)%4096]=entry;
        _count++;
    }
}
- (void)note:(NSString *)line { [self append:line important:YES]; }
- (void)helper:(NSString *)line {
    // The helper timestamps the event before queueing it. The outer time
    // records arrival on the Mac worker, so pipe delays remain visible.
    BOOL key=[line containsString:@"timeout "] || [line containsString:@"error "] ||
        [line containsString:@"blocked "] || [line containsString:@"helper end"] ||
        [line containsString:@"decoded="] || [line containsString:@"capture written"] ||
        [line containsString:@"download count="] || [line containsString:@"awaiting delimiter"] ||
        [line containsString:@"rechecks="] || [line containsString:@"failed"] ||
        [line containsString:@"block mode"] || [line containsString:@"whole recording mode"] ||
        [line containsString:@"blocks complete"] ||
        ([line containsString:@"status="] && ![line hasSuffix:@"status=0"]);
    unsigned long long us;
    char event[24];
    if(sscanf(line.UTF8String,"KMDBG %llu %23s",&us,event)==2){
        unsigned long long *last=!strcmp(event,"complete")?&_completionUS:!strcmp(event,"rx")?&_readUS:NULL;
        if(last && us>*last){
            if(*last && us-*last>=200000)
                [self note:[NSString stringWithFormat:@"Helper %s gap %.3f ms at %llu us",event,(us-*last)/1000.,us]];
            *last=us;
        }
    }
    [self append:line important:key];
}
- (void)beginAttempt {
    @synchronized(self) {
        _attempt++; _lastProgress=0; _previous=_total=0; _completionUS=_readUS=0;
        [self note:[NSString stringWithFormat:@"Starting USB helper, attempt %lu",(unsigned long)_attempt]];
    }
}
- (void)progress:(int)count total:(int)total {
    @synchronized(self) {
        NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
        double gap=_lastProgress?1000*(now-_lastProgress):0;
        if(gap>_longestGap){_longestGap=gap; _beforeGap=_previous;}
        [self append:[NSString stringWithFormat:@"Progress %d/%d -> %d/%d gap=%.3f ms",_previous,total,count,total,gap]
           important:gap>=200 || count==total || !_lastProgress || !_previous];
        _previous=count; _total=total; _lastProgress=now;
    }
}
- (void)tick:(NSDictionary *)progress {
    @synchronized(self) {
        NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
        if(now-_lastTick>0.5)[self note:[NSString stringWithFormat:@"UI timer gap %.0f ms",1000*(now-_lastTick)]];
        _lastTick=now;
        if(++_ticks%10==0) {
            double idle=_lastProgress?now-_lastProgress:0;
            if(_lastProgress && _previous<_total && idle*1000>_longestGap){
                _longestGap=idle*1000;
                _beforeGap=_previous;
            }
            [self append:[NSString stringWithFormat:@"UI %@ %d/%d last USB %.3f s ago",progress[@"stage"]?:@"preparing",_previous,_total,idle]
               important:idle>=1 && [progress[@"stage"] isEqual:@"Downloading over USB"]];
        }
    }
}
- (void)finish:(NSString *)outcome {
    @synchronized(self) {
        _outcome=outcome;
        [self note:[NSString stringWithFormat:@"Finished: %@",outcome]];
    }
}
- (NSString *)snapshot {
    @synchronized(self) {
        NSUInteger lost=_count-_events.count;
        NSMutableString *text=[NSMutableString stringWithFormat:
            @"%@\n%@ | %lu attempt(s) | longest progress gap %.3f ms after %d readings\n"
            @"Timeline in ms since job start. KMDBG times are microseconds since each helper started.\n"
            @"complete = macOS USB callback, rx = bytes consumed by reader, Progress = app received count.\n\n"
            @"Summary\n%@\n\nDetail (%lu events)\n",_heading,_outcome,(unsigned long)_attempt,_longestGap,_beforeGap,
            [_summary componentsJoinedByString:@"\n"],(unsigned long)_count];
        for(NSUInteger i=0;i<_events.count;i++) {
            if(i==64 && lost)[text appendFormat:@"... %lu earlier events omitted ...\n",(unsigned long)lost];
            NSUInteger index=i<64?i:64+(i-64+lost)%4096;
            [text appendFormat:@"%@\n",_events[index]];
        }
        return text;
    }
}
@end
