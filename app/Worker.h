#import "TransferLog.h"
#import <JavaScriptCore/JavaScriptCore.h>
#include <unistd.h>

// One job at a time. Only immutable snapshots cross to the window's timer.
@interface KMJob:NSObject {
    KMGraph _graph;
}
@property(nonatomic,strong,readonly) NSData *graphCSV;
- (KMGraph)takeGraph;
@property(atomic,strong) NSDictionary *progress;
@property(atomic,strong) NSTask *task;
@property(atomic) BOOL cancelled,committing;
@property(atomic,copy) NSString *question;
@property(nonatomic,strong) dispatch_semaphore_t gate;
@property(nonatomic,strong) NSURL *destination,*dir;
@property(nonatomic) NSTimeInterval started;
@property(nonatomic,strong) KMTransferLog *trace;
@end

@implementation KMJob
- (instancetype)init {
    if ((self=[super init])) {
        _gate=dispatch_semaphore_create(0);
        _started=NSProcessInfo.processInfo.systemUptime;
    }
    return self;
}
- (void)cancel {
    @synchronized(self) {
        if(self.committing || self.cancelled)return;
        self.cancelled=YES;
        [self.trace note:@"Cancel requested"];
    }
    dispatch_semaphore_signal(self.gate);
    NSTask *task=self.task;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        if(task.running) [task terminate];
    });
}
- (void)accept {
    if(self.question && !self.cancelled) {
        self.question=nil;
        dispatch_semaphore_signal(self.gate);
    }
}
- (BOOL)stage:(NSString *)stage done:(int)count total:(int)total {
    NSDictionary *prev=self.progress;
    NSNumber *now=@(NSProcessInfo.processInfo.systemUptime);
    BOOL same=[prev[@"stage"] isEqual:stage] && [prev[@"total"] intValue]==total && count>=[prev[@"done"] intValue];
    if(!same)[self.trace note:stage];
    NSNumber *start=same?prev[@"start"]:now;
    NSNumber *last=same && count==[prev[@"done"] intValue]?prev[@"last"]:now;
    self.progress=@{@"stage":stage,@"done":@(count),@"total":@(total),@"start":start,@"last":last};
    return !self.cancelled;
}
- (NSDictionary *)runHelper:(NSArray *)args {
    if(self.cancelled)return @{@"error":@"Cancelled"};
    BOOL download=[args containsObject:@"download"];
    if(download)[self.trace beginAttempt];
    else [self.trace note:@"Catalog refresh helper"];
    NSURL *capture=[self.dir URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *errURL=[self.dir URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSTask *task=[NSTask new];
    task.executableURL=[NSBundle.mainBundle.executableURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"offline-log"];
    task.arguments=download?[args arrayByAddingObjectsFromArray:@[@"--diagnostics",@"--output",capture.path]]:args;
    NSPipe *pipe=NSPipe.pipe;
    task.standardOutput=pipe;
    if(![NSFileManager.defaultManager createFileAtPath:errURL.path contents:nil attributes:nil])
        return @{@"error":@"Cannot create a temporary file."};
    NSError *error=nil;
    NSFileHandle *err=[NSFileHandle fileHandleForWritingToURL:errURL error:&error];
    if(!err)return @{@"error":error.localizedDescription};
    task.standardError=err;
    if(![task launchAndReturnError:&error])return @{@"error":error.localizedDescription};
    [self.trace note:@"Helper launched"];
    self.task=task;
    if(self.cancelled && task.running)[task terminate];
    NSData *data=nil;
    NSFileHandle *reader=pipe.fileHandleForReading;
    if(download) {
        // The large JSON goes directly to a private temporary file.
        // Drain the short status lines continuously, even during cancellation.
        int fd=dup(reader.fileDescriptor);
        FILE *stream=fd<0?NULL:fdopen(fd,"r");
        if(stream) {
            char line[384]; int done,total;
            while(fgets(line,sizeof line,stream)) @autoreleasepool {
                if(!strncmp(line,"KMDBG ",6)){
                    line[strcspn(line,"\r\n")]=0;
                    [self.trace helper:[NSString stringWithUTF8String:line]?:@"Invalid timing record"];
                    continue;
                }
                if(sscanf(line,"KMUSB %d %d",&done,&total)==2 && total>0 && done>=0 && done<=total){
                    [self.trace progress:done total:total];
                    [self stage:done==total?@"Checking readings":@"Downloading over USB" done:done total:total];
                }
            }
            fclose(stream);
        } else {
            [self.trace note:@"Progress reader unavailable"];
            if(fd>=0)close(fd);
            [reader readDataToEndOfFile];
        }
    } else data=[reader readDataToEndOfFile];
    [self.trace note:@"Helper stdout EOF"];
    [task waitUntilExit];
    [self.trace note:[NSString stringWithFormat:@"Helper exit=%d reason=%ld",task.terminationStatus,(long)task.terminationReason]];
    self.task=nil;
    [err closeFile];
    if(self.cancelled)return @{@"error":@"Cancelled"};
    if(task.terminationStatus!=0) {
        NSString *message=[NSString stringWithContentsOfURL:errURL encoding:NSUTF8StringEncoding error:NULL];
        NSRange last=[message rangeOfString:@"Error:" options:NSBackwardsSearch];
        if(message && last.location!=NSNotFound)message=[message substringFromIndex:NSMaxRange(last)];
        message=[message stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        return @{@"error":message.length?message:@"Could not read the meter. Check the USB connection."};
    }
    if(download) {
        NSNumber *size=nil;
        if(![capture getResourceValue:&size forKey:NSURLFileSizeKey error:&error] || size.unsignedLongLongValue>64*1024*1024)
            return @{@"error":@"Invalid recording file."};
        data=[NSData dataWithContentsOfURL:capture options:0 error:&error];
        [self.trace note:[NSString stringWithFormat:@"Read capture %lu bytes",(unsigned long)data.length]];
    }
    NSString *output=data?[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]:nil;
    [self.trace note:@"Helper output decoded"];
    return output?@{@"output":output}:@{@"error":@"Unable to read the USB helper response."};
}
// The raw USB capture is private to the job. Keep the converted CSV in
// memory for an optional later save. kmRead owns its own mutable copy.
- (NSString *)prepareGraph:(NSString *)text {
    if(![self stage:@"Preparing graph" done:0 total:0])return @"Cancelled";
    NSData *data=[text dataUsingEncoding:NSUTF8StringEncoding];
    int line=0;
    if(!data.length || !kmRead(&_graph,data.bytes,data.length,&line))
        return @"Could not plot the readings from this recording.";
    [self.trace note:[NSString stringWithFormat:@"Graph parsed %d rows",_graph.count]];
    _graphCSV=data;
    return @"";
}
- (KMGraph)takeGraph {
    KMGraph result=_graph;
    _graph=(KMGraph){0};
    return result;
}
- (void)dealloc { kmFree(&_graph); }
- (NSString *)save:(NSString *)text {
    return [self saveBytes:[text dataUsingEncoding:NSUTF8StringEncoding]];
}
- (NSString *)saveBytes:(NSData *)bytes {
    if(!bytes.length || !self.destination)return @"Missing export data or destination.";
    @synchronized(self) {
        if(self.cancelled)return @"Cancelled";
        self.committing=YES;
    }
    [self stage:@"Saving file…" done:0 total:0];
    NSError *error=nil;
    BOOL ok=[bytes writeToURL:self.destination options:NSDataWritingWithoutOverwriting error:&error];
    [self.trace note:[NSString stringWithFormat:@"Write bytes=%lu result=%ld",(unsigned long)bytes.length,(long)error.code]];
    if(ok)return @"";
    return error.localizedDescription?:@"Choose a writable folder and a new filename.";
}
- (NSDictionary *)execute:(NSDictionary *)request {
    NSFileManager *fm=NSFileManager.defaultManager;
    self.dir=[fm.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSError *error=nil;
    if(![fm createDirectoryAtURL:self.dir withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions:@0700} error:&error])
        return @{@"error":error.localizedDescription};
    @try {
        NSURL *url=[NSBundle.mainBundle URLForResource:@"Native" withExtension:@"js"];
        NSString *script=url?[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error]:nil;
        if(!script.length)return @{@"error":@"The app is missing Native.js."};
        JSContext *ctx=[[JSContext alloc] init];
        ctx[@"kmRun"]=^NSDictionary *(NSArray *args){return [self runHelper:args];};
        ctx[@"kmStage"]=^BOOL(NSString *stage,int n,int total){return [self stage:stage done:n total:total];};
        ctx[@"kmConfirm"]=^BOOL(NSString *message){
            [self.trace note:@"Waiting for user confirmation"];
            self.question=message;
            dispatch_semaphore_wait(self.gate,DISPATCH_TIME_FOREVER);
            [self.trace note:self.cancelled?@"Confirmation cancelled":@"Confirmed"];
            return !self.cancelled;
        };
        ctx[@"kmDelay"]=^{[NSThread sleepForTimeInterval:1.0];};
        ctx[@"kmGraph"]=^NSString *(NSString *text){return [self prepareGraph:text];};
        ctx[@"kmSave"]=^NSString *(NSString *text){return [self save:text];};
        [ctx evaluateScript:script];
        if(ctx.exception)return @{@"error":ctx.exception.toString};
        NSData *json=[NSJSONSerialization dataWithJSONObject:request options:0 error:&error];
        if(!json)return @{@"error":error.localizedDescription};
        NSString *input=[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
        [self.trace note:@"Starting job in JavaScriptCore"];
        JSValue *result=[ctx[@"performJob"] callWithArguments:@[input]];
        if(self.cancelled)return @{@"cancelled":@YES};
        if(ctx.exception)return @{@"error":ctx.exception.toString};
        NSData *reply=[result.toString dataUsingEncoding:NSUTF8StringEncoding];
        id dict=reply?[NSJSONSerialization JSONObjectWithData:reply options:0 error:&error]:nil;
        if([dict isKindOfClass:NSDictionary.class])return dict;
        return @{@"error":@"Could not interpret the recording data."};
    } @catch(NSException *exception) {
        return @{@"error":exception.reason?:@"USB operation failed."};
    } @finally {
        [fm removeItemAtURL:self.dir error:NULL];
        [self.trace note:@"Worker cleanup complete"];
    }
}
@end
