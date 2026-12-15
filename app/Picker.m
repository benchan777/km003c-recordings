#import <AppKit/AppKit.h>
#import "USBMonitor.h"
#import "ReleaseHistory.h"
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
#include <string.h>
#include <sys/sysctl.h>

static NSColor *rgb(unsigned n) {
    return [NSColor colorWithSRGBRed:((n>>16)&255)/255. green:((n>>8)&255)/255.
                                blue:(n&255)/255. alpha:1];
}
static NSColor *tone(unsigned light, unsigned dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *a){
        NSString *match=[a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]];
        return rgb([match isEqual:NSAppearanceNameDarkAqua]?dark:light);
    }];
}
static NSColor *accent(void) { return tone(0x00695f,0x76efd1); }
static NSColor *ink(void) { return tone(0x13292b,0xe6f1ee); }
static NSColor *muted(void) { return tone(0x506466,0xadbebd); }
static NSColor *paper(void) { return tone(0xf1f5f4,0x0d1619); }
static NSColor *card(void) { return tone(0xffffff,0x182529); }
static NSColor *mint(void) { return rgb(0x76efd1); }

// Coordinates are measured from the top left. Negative origins pin to the
// opposite edge. A nonpositive size specifies the remaining edge inset.
static void place(NSView *parent,NSView *child,CGFloat x,CGFloat y,CGFloat w,CGFloat h) {
    [parent addSubview:child];
    child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[
        x>=0 ? [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:x]
             : [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:x],
        y>=0 ? [child.topAnchor constraintEqualToAnchor:parent.topAnchor constant:y]
             : [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:y],
        w>0 ? [child.widthAnchor constraintEqualToConstant:w]
            : [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:w],
        h>0 ? [child.heightAnchor constraintEqualToConstant:h]
            : [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:h]
    ]];
}
static NSTextField *text(NSString *value,CGFloat size,NSFontWeight weight,NSColor *color) {
    NSTextField *field=[NSTextField labelWithString:value?:@""];
    field.font=[NSFont systemFontOfSize:size weight:weight];
    field.textColor=color;
    field.lineBreakMode=NSLineBreakByTruncatingTail;
    [field setContentCompressionResistancePriority:250 forOrientation:NSLayoutConstraintOrientationHorizontal];
    return field;
}
static NSTextField *paragraph(NSString *value,NSColor *color) {
    NSTextField *field=[NSTextField wrappingLabelWithString:value];
    field.font=[NSFont systemFontOfSize:13];
    field.textColor=color;
    field.lineBreakMode=NSLineBreakByWordWrapping;
    return field;
}
static NSImage *symbol(NSString *name,CGFloat size) {
    NSImage *i=[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    return [i imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size
                                                                                         weight:NSFontWeightMedium]];
}
static NSImageView *glyph(NSString *name,CGFloat size,NSColor *color) {
    NSImageView *image=[NSImageView imageViewWithImage:symbol(name,size)];
    image.contentTintColor=color;
    image.imageScaling=NSImageScaleProportionallyDown;
    return image;
}
static NSButton *button(NSString *title,id target,SEL action) {
    NSButton *b=[NSButton buttonWithTitle:title target:target action:action];
    b.bezelStyle=NSBezelStyleRounded;
    b.controlSize=NSControlSizeLarge;
    b.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    return b;
}
static void fill(NSRect r,CGFloat radius,NSColor *c) {
    [c setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}
@interface PZCard:NSView
@property(nonatomic,strong) NSColor *color;
@property(nonatomic) CGFloat radius;
@end
@implementation PZCard
- (void)drawRect:(NSRect)dirty { fill(self.bounds,self.radius,self.color); }
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; self.needsDisplay=YES; }
@end
static PZCard *panel(NSColor *color,CGFloat radius) {
    PZCard *p=[[PZCard alloc] initWithFrame:NSZeroRect];
    p.color=color;p.radius=radius;
    return p;
}

// Vector illustration only. The waveform is part of the device mark.
@interface PZMeter:NSView @end
@implementation PZMeter
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t=[NSAffineTransform transform];
    [t scaleBy:NSWidth(self.bounds)/122.0]; [t concat];
    fill(NSMakeRect(2,37,26,20),4,rgb(0xb6cac9));
    fill(NSMakeRect(7,41,11,12),2,rgb(0x809f9e));
    fill(NSMakeRect(20,15,100,66),10,rgb(0x759999));
    fill(NSMakeRect(21,16,98,64),10,rgb(0x263f46));
    fill(NSMakeRect(26,21,88,53),6,rgb(0x071d22));
    fill(NSMakeRect(88,10,17,5),2,rgb(0xf7bd65));
    fill(NSMakeRect(60,10,14,5),2,rgb(0xbcd4d2));
    for(int y=31;y<=67;y+=9) fill(NSMakeRect(31,y,78,0.8),0,rgb(0x163639));
    for(int x=34;x<=109;x+=9) fill(NSMakeRect(x,27,0.8,43),0,rgb(0x163639));
    NSPoint pts[]={{31,54},{44,54},{50,46},{56,52},{64,32},{73,62},{81,44},{87,51},{108,51}};
    NSBezierPath *trace=[NSBezierPath bezierPath];
    [trace moveToPoint:pts[0]];
    for(int i=1;i<10;i++) [trace lineToPoint:pts[i]];
    trace.lineWidth=2.4;trace.lineJoinStyle=NSLineJoinStyleRound;trace.lineCapStyle=NSLineCapStyleRound;
    [mint() setStroke];[trace stroke];
    fill(NSMakeRect(104,48,6,6),3,rgb(0xffc56b));
    [NSGraphicsContext restoreGraphicsState];
}
@end

#import "GraphView.h"
#import "Worker.h"
#import "Progress.h"

static NSString *kmExportName(NSString *filename,BOOL csv) {
    NSString *base=[filename componentsSeparatedByString:@"."].firstObject;
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"] invertedSet];
    base=[[base componentsSeparatedByCharactersInSet:invalid] componentsJoinedByString:@""];
    if(!base.length)base=@"recording";
    if(base.length>48)base=[base substringToIndex:48];
    return [base stringByAppendingString:csv?@"-converted.csv":@"-raw.json"];
}

static NSString *kmMacModel(void) {
    char model[256]={0};
    size_t length=sizeof(model);
    if(sysctlbyname("hw.model",model,&length,NULL,0)!=0 || !model[0])return @"Unavailable";
    return [NSString stringWithUTF8String:model]?:@"Unavailable";
}

// Use the host CPU brand even when the Intel slice is running under Rosetta.
static NSString *kmMacCPU(void) {
    char cpu[256]={0};
    size_t length=sizeof(cpu);
    if(sysctlbyname("machdep.cpu.brand_string",cpu,&length,NULL,0)==0 && cpu[0])
        return [NSString stringWithUTF8String:cpu]?:@"Unavailable";
    int arm=0;
    length=sizeof(arm);
    return sysctlbyname("hw.optional.arm64",&arm,&length,NULL,0)==0 && arm ? @"Apple Silicon":@"Intel";
}

static void kmStorageTotals(NSView *hero,NSDictionary *summary) {
    NSStackView *strip=[[NSStackView alloc] initWithFrame:NSZeroRect];
    strip.orientation=NSUserInterfaceLayoutOrientationHorizontal;
    strip.distribution=NSStackViewDistributionFillEqually;
    strip.alignment=NSLayoutAttributeCenterY;
    strip.spacing=8;
    place(hero,strip,203,22,-18,70);
    for(NSArray *item in @[@[@"Recordings",@"recordings"],@[@"Readings",@"readings"],@[@"Sample data",@"size"]]) {
        NSView *cell=panel(rgb(0x1c4546),12);
        [strip addArrangedSubview:cell];
        [cell.heightAnchor constraintEqualToConstant:70].active=YES;
        NSTextField *label=text(item[0],12,NSFontWeightMedium,rgb(0xbcd4d2));
        NSTextField *value=text(summary[item[1]],19,NSFontWeightSemibold,mint());
        label.alignment=NSTextAlignmentCenter;
        value.alignment=NSTextAlignmentCenter;
        value.toolTip=[NSString stringWithFormat:@"%@  %@",item[0],value.stringValue];
        place(cell,label,4,10,-4,18);
        place(cell,value,4,30,-4,28);
    }
}

@interface KMHistoryDocument:NSView @end
@implementation KMHistoryDocument
- (BOOL)isFlipped { return YES; }
@end

@interface PZPicker : NSObject <NSApplicationDelegate,NSWindowDelegate,NSTableViewDataSource,NSTableViewDelegate>
@property(nonatomic,strong) NSDictionary *device,*data,*info,*storageTotals;
@property(nonatomic,strong) NSArray *meters,*entries,*records;
@property(nonatomic,strong) NSString *status,*savedCSV;
@property(nonatomic) NSInteger initial,formatIndex;
@property(nonatomic,strong) KMUSBMonitor *usbMonitor;
@property(nonatomic,strong) NSTimer *usbFallback;
@property(nonatomic) NSUInteger usbRevision;
@property(nonatomic) BOOL usbPending,usbScanning,usbRetry;
@property(nonatomic,strong) KMJob *job;
@property(nonatomic,strong) KMTransferLog *lastTrace;
@property(nonatomic,strong) NSButton *debugButton;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic,strong) NSWindow *progressSheet;
@property(nonatomic,strong) NSProgressIndicator *bar,*activity;
@property(nonatomic,strong) NSTextField *phase,*percent,*countText,*timing;
@property(nonatomic,strong) NSButton *cancelButton,*confirmButton,*refreshButton,*openButton;
@property(nonatomic,strong) NSWindow *window, *sheet;
@property(nonatomic,strong) NSView *catalogView;
@property(nonatomic) NSInteger loadTicket;
@property(nonatomic,strong) NSTableView *table;
@property(nonatomic,strong) NSButton *primary,*graphButton;
@property(nonatomic,strong) NSPopUpButton *format;
@property(nonatomic,copy) NSArray<NSString *> *rows, *actions;
@property(nonatomic,copy) NSString *back, *detailsHeading;
@property(nonatomic,strong) NSDictionary<NSString *,NSTextField *> *detailFields;
@property(nonatomic,copy) NSArray<NSString *> *detailKeys;
@property(nonatomic,strong) NSButton *detailsCopyButton,*historyButton;
@property(nonatomic,strong) NSView *aboutView;
@property(nonatomic) BOOL aboutOpen;
@property(nonatomic) BOOL devices,storage,finished;
@end

@implementation PZPicker
- (NSInteger)selection {
    if(self.table) return self.table.selectedRow;
    return self.rows.count?0:-1;
}
- (void)refreshProgress {
    KMJob *job=self.job;
    NSDictionary *p=job.progress;
    [job.trace tick:p];
    NSString *question=job.question;
    BOOL cancelling=job.cancelled;
    self.confirmButton.hidden=(!question || cancelling);
    self.cancelButton.enabled=!cancelling && !job.committing;
    NSString *stage=p[@"stage"]?:(job.destination?@"Preparing export":@"Preparing graph");
    int done=[p[@"done"] intValue],total=[p[@"total"] intValue];
    BOOL usb=[stage isEqual:@"Downloading over USB"];
    BOOL measured=total>0 && (usb || [stage isEqual:@"Converting to CSV"]);
    double now=NSProcessInfo.processInfo.systemUptime;
    KMUSBTiming timing={0};
    if(usb && !question && !cancelling)
        timing=kmUSBTiming(done,total,[p[@"start"] doubleValue],[p[@"last"] doubleValue],now);
    if(timing.waiting)stage=done?@"Waiting for more USB data":@"Waiting for the first readings";
    BOOL review=question && [stage isEqual:@"Final totals differ"];
    if(review)self.confirmButton.title=@"Save Raw JSON";
    self.phase.stringValue=cancelling?@"Cancelling…":(question && !review)?@"Recording changed":stage;
    self.percent.stringValue=measured && !cancelling?[NSString stringWithFormat:@"%d%%",done*100/total]:@"";
    // Keep a separate activity signal so the bar can stay at the real count.
    BOOL showActivity=(usb || cancelling) && !question;
    if(self.activity.hidden==showActivity) {
        self.activity.hidden=!showActivity;
        if(showActivity)[self.activity startAnimation:nil];
        else [self.activity stopAnimation:nil];
    }
    BOOL animate=!measured && !question;
    if(self.bar.indeterminate!=animate) {
        [self.bar stopAnimation:nil];
        self.bar.indeterminate=animate;
        if(animate)[self.bar startAnimation:nil];
    }
    if(measured) self.bar.doubleValue=(double)done/total;
    self.bar.hidden=question!=nil;
    int elapsed=(int)(now-job.started);
    NSString *time=[NSString stringWithFormat:@"%d:%02d elapsed",elapsed/60,elapsed%60];
    if(timing.waiting){
        time=[time stringByAppendingFormat:done?@"    ·    Last data %d s ago":@"    ·    Waiting for %d s",timing.idleSeconds];
    }else if(timing.estimateSeconds){
        int eta=timing.estimateSeconds;
        time=[time stringByAppendingFormat:@"    ·    About %d:%02d left on USB",eta/60,eta%60];
    }
    self.timing.stringValue=question?@"":time;
    NSString *detail=job.committing?@"Writing the completed recording.":@"Keep the meter connected.";
    if(measured){
        detail=[NSString stringWithFormat:@"%@ of %@ readings",
            [NSNumberFormatter localizedStringFromNumber:@(done) numberStyle:NSNumberFormatterDecimalStyle],
            [NSNumberFormatter localizedStringFromNumber:@(total) numberStyle:NSNumberFormatterDecimalStyle]];
        if(usb && done<total)
            detail=[detail stringByAppendingFormat:@"    ·    %@ remaining",
                [NSNumberFormatter localizedStringFromNumber:@(total-done) numberStyle:NSNumberFormatterDecimalStyle]];
    }
    self.countText.stringValue=question?:detail;
}
- (void)cancelExport:(id)sender { [self.job cancel]; [self refreshProgress]; }
- (void)confirmExport:(id)sender { [self.job accept]; [self refreshProgress]; }
- (void)beginProgress:(NSString *)filename graph:(BOOL)graph {
    NSWindow *panel=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,482,246)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    self.progressSheet=panel;
    panel.title=graph?@"Load graph":@"Export recording";panel.titleVisibility=NSWindowTitleHidden;
    panel.titlebarAppearsTransparent=YES;panel.releasedWhenClosed=NO;panel.backgroundColor=paper();
    NSView *root=panel.contentView;
    place(root,text(graph?@"LOAD GRAPH":@"EXPORT RECORDING",11,NSFontWeightBold,accent()),24,4,-24,16);
    NSTextField *name=text(filename,20,NSFontWeightSemibold,ink());
    name.lineBreakMode=NSLineBreakByTruncatingMiddle;
    place(root,name,23,24,-24,29);
    self.phase=text(@"",15,NSFontWeightSemibold,ink());
    self.percent=text(@"",15,NSFontWeightSemibold,accent());
    self.percent.alignment=NSTextAlignmentRight;
    place(root,self.phase,24,73,-116,22);
    self.activity=[[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
    self.activity.style=NSProgressIndicatorStyleSpinning;
    self.activity.controlSize=NSControlSizeSmall;
    self.activity.indeterminate=YES;
    self.activity.hidden=YES;
    self.activity.accessibilityLabel=@"USB transfer in progress";
    place(root,self.activity,-84,76,16,16);
    place(root,self.percent,-24,73,66,22);
    self.bar=[[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
    self.bar.style=NSProgressIndicatorStyleBar;
    self.bar.minValue=0;self.bar.maxValue=1;self.bar.indeterminate=YES;
    place(root,self.bar,24,102,-24,14);
    [self.bar startAnimation:nil];
    self.countText=paragraph(@"",ink());
    place(root,self.countText,24,122,-24,55);
    self.timing=text(@"",13,NSFontWeightRegular,muted());
    place(root,self.timing,24,156,-24,21);
    self.cancelButton=button(@"Cancel",self,@selector(cancelExport:));
    self.cancelButton.keyEquivalent=@"\033";
    place(root,self.cancelButton,-22,-16,104,36);
    self.confirmButton=button(graph?@"View Updated":@"Export Updated",self,@selector(confirmExport:));
    place(root,self.confirmButton,-135,-16,161,36);
    NSButton *copyLog=button(@"Copy Debug Log",self,@selector(copyTransferLog:));
    copyLog.toolTip=@"Copy the log so far. The completed log will be available under File → Debug Log.";
    place(root,copyLog,22,-16,151,36);
    [self refreshProgress];
    [self.window beginSheet:panel completionHandler:nil];
    self.timer=[NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer){[self refreshProgress];}];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSModalPanelRunLoopMode];
}
- (void)acceptCatalog:(NSDictionary *)reply {
    self.entries=reply[@"entries"];
    self.records=reply[@"records"];
    self.storageTotals=reply[@"summary"];
}
- (void)run:(NSDictionary *)request destination:(NSURL *)file {
    if(self.job)return;
    self.loadTicket++;
    KMJob *job=[KMJob new];
    self.job=job;
    job.destination=file;
    BOOL graph=[request[@"kind"] isEqual:@"graph"];
    BOOL transfer=graph || file!=nil;
    if(transfer) {
        self.lastTrace=job.trace=[[KMTransferLog alloc] initWithRequest:request];
        self.debugButton.enabled=YES;
        [self beginProgress:graph?request[@"item"][@"filename"]:file.lastPathComponent graph:graph];
    }
    else {
        self.primary.enabled=NO;
        if(!self.rows.count || ![request[@"kind"] isEqual:@"devices"])
            self.primary.title=self.rows.count?@"Reading…":@"Scanning…";
        self.table.enabled=NO;
        self.refreshButton.enabled=NO;
        self.openButton.enabled=NO;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSDictionary *reply=[job execute:request];
            dispatch_async(dispatch_get_main_queue(),^{
                if(transfer) {
                    BOOL cancelled=job.cancelled || [reply[@"cancelled"] boolValue];
                    [job.trace finish:cancelled?@"Cancelled":reply[@"error"]?@"Failed":@"Success"];
                    [self.timer invalidate];self.timer=nil;
                    [self.bar stopAnimation:nil];
                    [self.activity stopAnimation:nil];self.activity=nil;
                    [self.window endSheet:self.progressSheet];self.progressSheet=nil;
                    self.bar=nil;self.countText=nil;self.phase=nil;self.timing=nil;self.percent=nil;
                    self.cancelButton=nil;self.confirmButton=nil;
                }
                self.job=nil;
                if(self.finished){[NSApp terminate:nil];return;}
                // Returning to the cached meter page should not rebuild the same view
                // a second time when the asynchronous scan finds no change.
                if(!self.status.length && [reply[@"devices"] isEqual:self.meters]){
                    self.primary.title=self.actions.firstObject;
                    self.primary.enabled=YES;
                    self.table.enabled=YES;
                    self.refreshButton.enabled=YES;
                    self.openButton.enabled=YES;
                    [self.window makeFirstResponder:self.table?:self.primary];
                    return;
                }
                NSString *error=reply[@"error"];
                if(graph) {
                    if(job.cancelled || [reply[@"cancelled"] boolValue])return;
                    if(!error && job.graphCSV.length) {
                        // Keep the existing list, scroll position and export format.
                        // A changed catalog must be refreshed before returning to it.
                        if(reply[@"entries"]) {
                            [self acceptCatalog:reply];
                            self.initial=[reply[@"index"] integerValue];
                        }
                        if(reply[@"entries"] || self.status.length) {
                            self.status=nil;self.savedCSV=nil;[self render];
                        }
                        [self displayGraph:[job takeGraph] name:request[@"item"][@"filename"] sourceCSV:job.graphCSV];
                        return;
                    }
                    self.status=[NSString stringWithFormat:@"Could not open the graph. %@",error?:@"No readings received."];
                    self.savedCSV=nil;[self render];return;
                }
                self.savedCSV=nil;self.status=nil;
                if(error) {
                    self.status=[NSString stringWithFormat:@"%@ failed. %@",file?@"Export":@"USB read",error];
                    if([request[@"kind"] isEqual:@"devices"])self.meters=@[];
                } else if(![reply[@"cancelled"] boolValue] && !job.cancelled) {
                    if(file) {
                        if([request[@"csv"] boolValue]) self.savedCSV=file.path;
                        self.status=[NSString stringWithFormat:@"Saved %@ readings to %@.",
                            [NSNumberFormatter localizedStringFromNumber:reply[@"count"] numberStyle:NSNumberFormatterDecimalStyle],
                            file.lastPathComponent];
                        if(reply[@"entries"]) {
                            [self acceptCatalog:reply];
                            self.initial=[reply[@"index"] integerValue];
                        }
                    } else if(reply[@"devices"]) {
                        self.meters=reply[@"devices"];
                        NSUInteger match=self.device?[self.meters indexOfObject:self.device]:NSNotFound;
                        self.initial=match==NSNotFound?0:(NSInteger)match;
                    } else {
                        [self acceptCatalog:reply];
                        self.devices=NO;self.initial=0;self.formatIndex=0;
                    }
                }
                [self render];
            });
        }
    });
}
- (void)saveGraphCSV:(NSButton *)sender {
    if(self.job || self.window.attachedSheet || ![self.window.contentView isKindOfClass:KMGraphView.class])return;
    KMGraphView *graph=(KMGraphView *)self.window.contentView;
    NSData *bytes=graph.sourceCSV;
    if(!bytes.length)return;
    NSSavePanel *panel=NSSavePanel.savePanel;
    panel.allowedContentTypes=@[UTTypeCommaSeparatedText];
    panel.nameFieldStringValue=kmExportName(graph.recordingName,YES);
    panel.message=@"Save all readings from this recording under a new filename.";
    panel.canCreateDirectories=YES;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
        if(response!=NSModalResponseOK || !panel.URL || self.finished)return;
        KMJob *job=[KMJob new];job.destination=panel.URL;self.job=job;
        sender.enabled=NO;sender.title=@"Saving…";
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            @autoreleasepool {
                NSString *issue=[job saveBytes:bytes];
                dispatch_async(dispatch_get_main_queue(),^{
                    self.job=nil;
                    if(self.finished){[NSApp terminate:nil];return;}
                    sender.enabled=YES;
                    if(issue.length){
                        sender.title=@"Save CSV…";
                        NSAlert *alert=[NSAlert new];alert.messageText=@"Could not save CSV";
                        alert.informativeText=issue;
                        [alert beginSheetModalForWindow:self.window completionHandler:nil];
                    }else{
                        sender.title=@"Saved ✓";
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                            if([sender.title isEqual:@"Saved ✓"])sender.title=@"Save CSV…";
                        });
                    }
                });
            }
        });
    }];
}
- (void)viewRecording:(id)sender {
    if(self.job || self.window.attachedSheet || self.catalogView || self.devices || self.storage)return;
    [self transferRecording:YES];
}
- (void)transferRecording:(BOOL)graph {
    if(self.selection<0 || self.selection>=(NSInteger)self.entries.count)return;
    self.loadTicket++;
    self.initial=self.selection;self.formatIndex=self.format.indexOfSelectedItem;
    BOOL csv=graph || !self.formatIndex;
    NSDictionary *item=self.entries[self.initial];
    if(csv && [item[@"interval_ms"] integerValue]<=0) {
        self.status=@"The meter did not save a valid interval. Try Raw JSON.";
        [self render];return;
    }
    NSDictionary *request=@{@"kind":graph?@"graph":@"export",@"item":item,@"index":@(self.initial),@"device":self.device,@"csv":@(csv)};
    if(graph) {
        [self run:request destination:nil];
        return;
    }
    NSSavePanel *save=NSSavePanel.savePanel;
    save.allowedContentTypes=@[csv?UTTypeCommaSeparatedText:UTTypeJSON];
    save.nameFieldStringValue=kmExportName(item[@"filename"],csv);
    save.message=@"Save the recording under a new filename.";
    save.canCreateDirectories=YES;
    [save beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
        if(response==NSModalResponseOK && save.URL && !self.finished)
            [self run:request destination:save.URL];
    }];
}
// A passive scan never changes focus during a transfer, sheet or graph.
// Debounce rapid changes and discard results superseded by a foreground job.
- (void)scheduleUSBCheck:(NSTimeInterval)delay {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(checkUSB) object:nil];
    [self performSelector:@selector(checkUSB) withObject:nil afterDelay:delay];
}
- (void)usbChanged {
    self.usbRevision++;
    [self.job.trace note:@"USB device list notification"];
    if(self.aboutOpen) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refreshAboutUSB) object:nil];
        [self performSelector:@selector(refreshAboutUSB) withObject:nil afterDelay:0.4];
    }
    self.usbPending=YES;
    self.usbRetry=YES;
    [self scheduleUSBCheck:0.35];
}
- (void)checkUSB {
    if(!self.usbPending || self.finished || self.catalogView)return;
    if(self.job || self.window.attachedSheet || self.usbScanning) {
        [self scheduleUSBCheck:0.45];
        return;
    }
    self.usbScanning=YES;
    NSUInteger revision=self.usbRevision;
    NSInteger ticket=self.loadTicket;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        @autoreleasepool {
            NSDictionary *reply=[[KMJob new] execute:@{@"kind":@"devices"}];
            dispatch_async(dispatch_get_main_queue(),^{
                self.usbScanning=NO;
                if(self.finished || self.catalogView)return;
                if(revision!=self.usbRevision || ticket!=self.loadTicket || self.job || self.window.attachedSheet) {
                    [self scheduleUSBCheck:0.4];
                    return;
                }
                NSArray *next=reply[@"devices"];
                // A new USB interface can become visible after the first event.
                if(self.usbRetry && (!next || [next isEqual:self.meters])) {
                    self.usbRetry=NO;
                    [self scheduleUSBCheck:0.9];
                    return;
                }
                self.usbPending=NO;
                if(!next || [next isEqual:self.meters])return;
                NSInteger row=self.selection;
                NSDictionary *selected=self.devices && row>=0 && row<(NSInteger)self.meters.count ?
                    self.meters[row] : self.device;
                self.meters=next;
                NSUInteger index=selected?[next indexOfObject:selected]:NSNotFound;
                // Another meter changed. Preserve the active catalog and selection.
                if(!self.devices && index!=NSNotFound)return;
                self.initial=index==NSNotFound?0:(NSInteger)index;
                self.status=nil;
                self.savedCSV=nil;
                self.devices=YES;
                self.storage=NO;
                self.device=nil;
                self.entries=nil;
                self.records=nil;
                self.storageTotals=nil;
                [self render];
            });
        }
    });
}
- (void)applicationDidBecomeActive:(NSNotification *)notification {
    if(self.window && !self.job) [self usbChanged];
}
- (void)usbWake:(NSNotification *)notification { [self.job.trace note:@"Mac woke from sleep"]; [self usbChanged]; }
- (void)watchUSB {
    __weak PZPicker *weakSelf=self;
    self.usbMonitor=[KMUSBMonitor new];
    self.usbMonitor.changed=^{[weakSelf usbChanged];};
    if(![self.usbMonitor start]) {
        // Fallback only if the system notification service is unavailable.
        self.usbMonitor=nil;
        self.usbFallback=[NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(NSTimer *timer){
            if(!weakSelf.job && !weakSelf.catalogView && !weakSelf.usbPending)[weakSelf usbChanged];
        }];
    }
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(usbWake:)
        name:NSWorkspaceDidWakeNotification object:nil];
}
- (void)applicationWillTerminate:(NSNotification *)note {
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self.usbFallback invalidate];
    self.usbMonitor=nil;
}
- (void)scan {
    [self run:@{@"kind":@"devices"} destination:nil];
}
- (void)navigate:(NSString *)action {
    if([action isEqual:@"Quit"]){ [NSApp terminate:nil];return; }
    if(self.job || self.window.attachedSheet)return;
    self.loadTicket++;
    if([action isEqual:@"Refresh"]) { [self scan];return; }
    if([action isEqual:@"List Recordings"]) {
        if(self.selection<0)return;
        self.initial=self.selection;
        self.device=self.meters[self.selection];
        [self run:@{@"kind":@"catalog",@"device":self.device} destination:nil];
    } else if([action isEqual:@"Export…"]) [self transferRecording:NO];
    else if([action isEqual:@"Back to Devices"]) {
        self.devices=YES;self.storage=NO;self.status=nil;self.savedCSV=nil;
        NSUInteger index=[self.meters indexOfObject:self.device];
        self.initial=index==NSNotFound?0:(NSInteger)index;
        [self render];
        [self scan];
    } else if([action isEqual:@"Back"] || [action isEqual:@"Browse Storage"]) {
        self.initial=MAX(0,self.selection);
        if(self.format)self.formatIndex=self.format.indexOfSelectedItem;
        self.storage=!self.storage;
        [self render];
    }
}
- (void)closeSheet:(id)sender {
    if(self.window.attachedSheet) [self.window endSheet:self.window.attachedSheet];
}
- (void)onClose:(id)sender {
    if(self.window.attachedSheet) {
        if(self.progressSheet) [self cancelExport:nil];
        else if([self.window.attachedSheet isKindOfClass:NSSavePanel.class])
            [(NSSavePanel *)self.window.attachedSheet cancel:nil];
        else [self closeSheet:nil];
    } else if(self.catalogView){
        if(self.job)return;
        self.loadTicket++;
        self.window.contentView=self.catalogView;
        self.catalogView=nil;
        if(self.usbPending)[self scheduleUSBCheck:0];
        self.window.acceptsMouseMovedEvents=NO;
        self.window.title=@"KM003C Offline Recordings";
        [self.window makeFirstResponder:self.table?:self.primary];
    } else [self navigate:self.back];
}
- (void)displayGraph:(KMGraph)g name:(NSString *)name sourceCSV:(NSData *)source {
    if(!self.catalogView){
        self.catalogView=self.window.contentView;
    }
    KMGraphView *graph=[[KMGraphView alloc] initWithGraph:g title:name owner:self sourceCSV:source];
    self.window.contentView=graph;
    self.window.title=[(source?@"Meter Graph — ":@"CSV Graph — ") stringByAppendingString:name];
    self.window.acceptsMouseMovedEvents=YES;
    [self.window makeFirstResponder:graph];
}
- (void)loadCSV:(NSURL *)url {
    if(!url || self.finished)return;
    NSInteger ticket=++self.loadTicket;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            KMGraph g={0};
            int line=0;
            NSNumber *size=nil;
            [url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
            NSError *error=nil;
            NSData *data=size.unsignedLongLongValue>KM_MAX_BYTES?nil:
                [NSData dataWithContentsOfURL:url options:NSDataReadingUncached error:&error];
            NSString *issue=nil;
            if(size.unsignedLongLongValue>KM_MAX_BYTES)issue=@"Open one recording at a time, up to 16 MB.";
            else if(!data)issue=error.localizedDescription?:@"The CSV could not be read. Choose the file again.";
            else if(!kmRead(&g,data.bytes,data.length,&line)){
                issue=line>1?[NSString stringWithFormat:@"Check line %d. Use a KM003C CSV with six measurements and increasing Time(ms), up to 65,535 readings.",line]:
                   @"Choose a Compatible CSV exported by the KM003C Mac or Android app.";
            }
            dispatch_async(dispatch_get_main_queue(),^{
                KMGraph owned=g;
                if(self.finished || ticket!=self.loadTicket){kmFree(&owned);return;}
                if(issue){
                    if(self.window.attachedSheet)return;
                    NSAlert *alert=[[NSAlert alloc] init];
                    alert.messageText=@"Could not open graph";alert.informativeText=issue;
                    [alert addButtonWithTitle:@"OK"];
                    [alert beginSheetModalForWindow:self.window completionHandler:nil];
                }else [self displayGraph:owned name:url.lastPathComponent sourceCSV:nil];
            });
        }
    });
}
- (void)openCSV:(id)sender {
    if(self.job || self.window.attachedSheet)return;
    self.loadTicket++;
    NSOpenPanel *open=NSOpenPanel.openPanel;
    open.canChooseDirectories=NO;open.allowsMultipleSelection=NO;
    open.allowedContentTypes=@[UTTypeCommaSeparatedText,UTTypePlainText];
    open.prompt=@"Open Graph"; open.message=@"Choose a KM003C CSV recording.";
    [open beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result){
        if(result==NSModalResponseOK)[self loadCSV:open.URL];
    }];
}
- (void)openLastCSV:(id)sender {
    if(self.window.attachedSheet)return;
    [self loadCSV:[NSURL fileURLWithPath:self.data[@"savedCSV"]]];
}
- (BOOL)windowShouldClose:(NSWindow *)sender {
    [self onClose:sender];return NO;
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    self.finished=YES;
    if(self.job){[self.job cancel]; return NSTerminateCancel;}
    return NSTerminateNow;
}
- (void)onButton:(NSButton *)sender {
    NSInteger i=sender.tag;
    if(i<0 || i>=(NSInteger)self.actions.count) return;
    if(self.storage && i==0 && self.selection>=0 && self.data[@"records"]) {
        [self showDetails:self.data[@"records"][self.selection]];
        return;
    }
    [self navigate:self.actions[i]];
}
- (void)onDoubleClick:(id)sender {
    if(self.table.clickedRow>=0 && self.primary.enabled) [self onButton:self.primary];
}
- (void)copyTransferLog:(NSButton *)sender {
    NSString *snapshot=[self.lastTrace snapshot];
    if(!snapshot.length)return;
    NSPasteboard *pb=NSPasteboard.generalPasteboard;
    [pb clearContents];
    NSString *original=self.progressSheet?@"Copy Debug Log":@"Copy Log";
    sender.title=[pb setString:snapshot forType:NSPasteboardTypeString]?@"Copied ✓":@"Copy failed";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        sender.title=original;
    });
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if(item.action==@selector(showTransferLog:))return self.lastTrace && !self.window.attachedSheet && !self.job;
    return YES;
}
- (void)showTransferLog:(id)sender {
    if(self.window.attachedSheet || self.job || !self.lastTrace)return;
    NSWindow *sheet=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,666,458)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    sheet.title=@"Debug Log";sheet.titleVisibility=NSWindowTitleHidden;
    sheet.titlebarAppearsTransparent=YES;sheet.releasedWhenClosed=NO;sheet.backgroundColor=paper();
    NSView *root=sheet.contentView;
    place(root,text(@"LAST TRANSFER",11,NSFontWeightBold,accent()),24,6,-24,16);
    place(root,text(@"Debug Log",22,NSFontWeightSemibold,ink()),23,24,-24,30);
    place(root,text(@"Kept in memory until the next transfer or until you quit.",13,NSFontWeightRegular,muted()),24,60,-24,20);
    NSScrollView *scroll=[NSTextView scrollableTextView];
    scroll.hasVerticalScroller=YES;
    NSTextView *view=scroll.documentView;
    view.editable=NO;view.selectable=YES;view.richText=NO;
    view.automaticLinkDetectionEnabled=NO;
    view.font=[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    view.textContainerInset=NSMakeSize(9,10);view.backgroundColor=card();view.textColor=ink();
    view.string=[self.lastTrace snapshot];
    place(root,scroll,23,94,-23,-72);
    NSButton *copy=button(@"Copy Log",self,@selector(copyTransferLog:));
    copy.bezelColor=rgb(0x007568);copy.keyEquivalent=@"\r";
    place(root,copy,22,-18,129,36);
    NSButton *done=button(@"Done",self,@selector(closeSheet:));
    done.keyEquivalent=@"\033";
    place(root,done,-22,-18,104,36);
    [self.window beginSheet:sheet completionHandler:^(NSModalResponse response){
        if(self.usbPending)[self scheduleUSBCheck:0];
    }];
}
- (void)copyDetails:(NSButton *)sender {
    NSPasteboard *pasteboard=NSPasteboard.generalPasteboard;
    NSMutableString *copy=[self.detailsHeading mutableCopy];
    for(NSString *key in self.detailKeys)
        [copy appendFormat:@"\n%@  %@",key,self.detailFields[key].stringValue];
    [pasteboard clearContents];
    if([pasteboard setString:copy forType:NSPasteboardTypeString]) sender.title=@"Copied";
}
- (void)showSheet:(NSString *)title subtitle:(NSString *)subtitle rows:(NSArray *)values note:(NSString *)note {
    if(self.window.attachedSheet) return;
    CGFloat spacing=values.count>6?26:31;
    CGFloat bottom=106+values.count*spacing;
    NSWindow *sheet=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,520,bottom+132)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    self.sheet=sheet;
    sheet.title=title;sheet.titleVisibility=NSWindowTitleHidden;
    sheet.titlebarAppearsTransparent=YES;sheet.releasedWhenClosed=NO;sheet.backgroundColor=paper();
    NSView *root=sheet.contentView;
    NSImageView *icon=[NSImageView imageViewWithImage:NSApp.applicationIconImage];
    icon.imageScaling=NSImageScaleProportionallyUpOrDown;
    place(root,icon,22,7,62,62);
    place(root,text(title,21,NSFontWeightSemibold,ink()),94,12,-20,28);
    place(root,text(subtitle,14,NSFontWeightMedium,accent()),94,42,-20,21);
    NSView *box=panel(card(),14);
    place(root,box,24,87,-24,values.count*spacing+16);
    self.detailsHeading=[NSString stringWithFormat:@"%@\n%@",title,subtitle];
    NSMutableArray *keys=[NSMutableArray array];
    NSMutableDictionary *fields=[NSMutableDictionary dictionary];
    int i=0;
    for(NSArray *pair in values) {
        place(box,text(pair[0],13,NSFontWeightRegular,muted()),16,12+spacing*i,140,20);
        NSTextField *v=text(pair[1],13,NSFontWeightMedium,ink());
        v.alignment=NSTextAlignmentRight;
        place(box,v,153,12+spacing*i,-16,20);
        v.toolTip=v.stringValue;
        [keys addObject:pair[0]];
        fields[pair[0]]=v;
        i++;
    }
    self.detailKeys=keys;self.detailFields=fields;
    place(root,paragraph(note,muted()),26,bottom+12,-26,54);
    NSButton *detailsCopyButton=button(@"Copy Details",self,@selector(copyDetails:));
    self.detailsCopyButton=detailsCopyButton;
    place(root,detailsCopyButton,22,-20,132,34);
    NSButton *done=button(@"Done",self,@selector(closeSheet:));
    done.keyEquivalent=@"\r"; done.bezelColor=rgb(0x007568);
    place(root,done,-22,-20,102,34);
    NSButton *esc=[NSButton buttonWithTitle:@"" target:self action:@selector(closeSheet:)];
    esc.keyEquivalent=@"\033";esc.bordered=NO;[root addSubview:esc];
    [self.window beginSheet:sheet completionHandler:^(NSModalResponse response) {
        self.aboutView=nil;self.historyButton=nil;
        self.sheet=nil;self.detailsHeading=nil;self.detailKeys=nil;
        self.detailFields=nil;self.detailsCopyButton=nil;self.aboutOpen=NO;
        if(self.usbPending)[self scheduleUSBCheck:0];
    }];
}
// Keep the About controls and live USB fields intact behind the history page.
- (void)backToAbout:(id)sender {
    if(!self.aboutView || !self.sheet)return;
    self.sheet.contentView=self.aboutView;
    self.aboutView=nil;
    [self.sheet makeFirstResponder:self.historyButton];
}
- (void)showHistory:(id)sender {
    if(!self.aboutOpen || self.aboutView || !self.sheet)return;
    self.aboutView=self.sheet.contentView;
    NSView *root=[[NSView alloc] initWithFrame:self.aboutView.bounds];
    NSArray<NSArray *> *releases=kmMacReleases();
    place(root,text(@"What’s New",22,NSFontWeightSemibold,ink()),25,8,-20,30);
    place(root,text(@"Mac release history",13,NSFontWeightMedium,muted()),26,40,-20,20);
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.borderType=NSNoBorder;
    scroll.drawsBackground=NO;
    scroll.hasVerticalScroller=YES;
    scroll.autohidesScrollers=YES;
    scroll.hasHorizontalScroller=NO;
    place(root,scroll,24,72,-6,-68);
    CGFloat width=NSWidth(root.bounds)-48;
    KMHistoryDocument *doc=[[KMHistoryDocument alloc] initWithFrame:NSMakeRect(0,0,width,1)];
    CGFloat y=0;
    for(NSArray *entry in releases) {
        BOOL installed=[self.info[@"CFBundleShortVersionString"] isEqual:entry[0]];
        NSString *version=[NSString stringWithFormat:@"Version %@   ·   Build %@%@",entry[0],entry[1],
            installed?@"   ·   Installed":@""];
        PZCard *row=panel(installed?tone(0xd8f4ea,0x163f37):card(),14);
        NSTextField *body=paragraph(entry[3],ink());
        body.preferredMaxLayoutWidth=width-32;
        CGFloat lines=ceil([body.cell cellSizeForBounds:NSMakeRect(0,0,width-32,CGFLOAT_MAX)].height)+4;
        CGFloat height=78+lines;
        row.frame=NSMakeRect(0,y,width,height);
        [doc addSubview:row];
        place(row,text(version,12,NSFontWeightSemibold,accent()),16,11,-16,18);
        place(row,text(entry[2],16,NSFontWeightSemibold,ink()),16,33,-16,22);
        place(row,body,16,61,-16,lines);
        y+=height+10;
    }
    [doc setFrameSize:NSMakeSize(width,y-10)];
    scroll.documentView=doc;
    NSButton *back=button(@"Back to About",self,@selector(backToAbout:));
    back.keyEquivalent=@"\033";
    place(root,back,22,-20,148,34);
    NSButton *done=button(@"Done",self,@selector(closeSheet:));
    done.keyEquivalent=@"\r";done.bezelColor=rgb(0x007568);
    place(root,done,-22,-20,102,34);
    self.sheet.contentView=root;
    [root layoutSubtreeIfNeeded];
    [doc scrollPoint:NSZeroPoint];
    [self.sheet makeFirstResponder:back];
}
// Query USB independently of the catalog. In particular, a graph can outlive its meter.
- (void)refreshAboutUSB {
    if(!self.aboutOpen || !self.sheet)return;
    NSWindow *sheet=self.sheet;
    NSUInteger revision=self.usbRevision;
    NSInteger row=self.selection;
    NSDictionary *selected=self.devices?
        (row>=0 && row<(NSInteger)self.meters.count?self.meters[row]:nil):self.device;
    NSDictionary *request=@{@"kind":@"about",@"device":selected?:@{}};
    self.detailsCopyButton.enabled=NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        @autoreleasepool {
            NSDictionary *reply=[[KMJob new] execute:request];
            dispatch_async(dispatch_get_main_queue(),^{
                if(self.sheet!=sheet || self.finished || revision!=self.usbRevision)return;
                NSDictionary *live=@{@"KM003C USB":reply[@"status"]?:@"Unable to check",
                                     @"Meter serial":reply[@"serial"]?:@"—",
                                     @"Bus / address":reply[@"route"]?:@"—"};
                for(NSString *key in live) {
                    NSTextField *field=self.detailFields[key];
                    field.stringValue=live[key];
                    field.toolTip=live[key];
                }
                self.detailsCopyButton.title=@"Copy Details";
                self.detailsCopyButton.enabled=YES;
            });
        }
    });
}
- (void)about:(id)sender {
    if(self.job || self.window.attachedSheet || self.sheet)return;
    NSString *name=self.info[@"CFBundleDisplayName"]?:@"KM003C Offline Recordings";
    NSString *version=self.info[@"CFBundleShortVersionString"]?:@"—";
    NSString *build=self.info[@"CFBundleVersion"]?:@"—";
    NSOperatingSystemVersion os=NSProcessInfo.processInfo.operatingSystemVersion;
    NSString *system=[NSString stringWithFormat:@"macOS %ld.%ld.%ld",(long)os.majorVersion,(long)os.minorVersion,(long)os.patchVersion];
    [self showSheet:name subtitle:[NSString stringWithFormat:@"Version %@   ·   Build %@",version,build]
        rows:@[@[@"Mac model",kmMacModel()],@[@"Processor",kmMacCPU()],@[@"System",system],
               @[@"Compatibility",@"Apple Silicon and Intel"],
               @[@"USB library",self.info[@"KMUSBVersion"]?:@"km003c-rs"],
               @[@"Export formats",@"Compatible CSV and raw JSON"],
               @[@"KM003C USB",@"Checking…"],@[@"Meter serial",@"—"],
               @[@"USB VID / PID",@"5FC9 / 0063"],@[@"Bus / address",@"—"]]
        note:@"Reads saved recordings locally without changing the meter. Independent software using km003c-rs by Danila Gornushko. Unaffiliated with ChargerLAB or POWER-Z."];
    self.aboutOpen=YES;
    self.historyButton=button(@"What’s New",self,@selector(showHistory:));
    place(self.sheet.contentView,self.historyButton,166,-20,130,34);
    [self refreshAboutUSB];
}
- (void)showDetails:(NSDictionary *)record {
    [self showSheet:record[@"name"] subtitle:@"Recording details"
        rows:@[@[@"Readings",record[@"readings"]],@[@"Sample interval",record[@"interval"]],
               @[@"Sample duration",record[@"duration"]],@[@"Meter duration",record[@"reported"]],
               @[@"Sample limit",record[@"limit"]],@[@"Data size",record[@"size"]]]
        note:@"Sample duration is the time between the first and last readings. The meter may include part of the next interval."];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table {return self.rows.count;}
- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSString *key=column.identifier;
    BOOL name=[key isEqual:@"name"];
    NSTableCellView *cell=[table makeViewWithIdentifier:key owner:self];
    if(!cell) {
        cell=[[NSTableCellView alloc] initWithFrame:NSZeroRect];
        cell.identifier=key;
        if(name) {
            NSImageView *icon=glyph(self.devices?@"cable.connector":@"waveform",15,accent());
            place(cell,icon,6,11,20,20);
            cell.imageView=icon;
        }
        NSTextField *label=text(@"",13,name?NSFontWeightSemibold:NSFontWeightRegular,NSColor.labelColor);
        if(!name) label.font=[NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
        place(cell,label,name?36:5,13,-5,19);
        cell.textField=label;
    }
    NSString *value=self.devices?self.rows[row]:self.data[@"records"][row][key];
    cell.textField.stringValue=value?:@"";
    cell.toolTip=value;
    return cell;
}
- (void)tableViewSelectionDidChange:(NSNotification *)notice {
    self.primary.enabled=!self.job && self.selection>=0;
    self.graphButton.enabled=self.primary.enabled;
}
- (void)addColumn:(NSString *)key title:(NSString *)title width:(CGFloat)width {
    NSTableColumn *c=[[NSTableColumn alloc] initWithIdentifier:key];
    c.title=title;c.minWidth=90;c.width=width;
    c.resizingMask=NSTableColumnAutoresizingMask|NSTableColumnUserResizingMask;
    [self.table addTableColumn:c];
}
- (void)addList:(NSView *)root top:(CGFloat)y {
    NSString *what=self.devices?@"meter":@"recording";
    NSString *count=[NSString stringWithFormat:@"%lu %@%@",(unsigned long)self.rows.count,what,self.rows.count==1?@"":@"s"];
    place(root,text(self.devices?@"Choose a meter":(self.storage?@"Saved recordings":@"Saved on this meter"),
                    16,NSFontWeightSemibold,ink()),26,y,-180,23);
    NSTextField *total=text(self.storage?@"16 bytes per reading":count,13,NSFontWeightMedium,muted());
    total.alignment=NSTextAlignmentRight;
    if(!self.devices && !self.storage){
        self.graphButton=button(@" View Graph",self,@selector(viewRecording:));
        self.graphButton.image=symbol(@"chart.xyaxis.line",14);
        self.graphButton.imagePosition=NSImageLeft;
        self.graphButton.toolTip=@"Download and graph the selected recording without saving a file (⌘G)";
        self.graphButton.keyEquivalent=@"g";
        self.graphButton.keyEquivalentModifierMask=NSEventModifierFlagCommand;
        place(root,self.graphButton,-22,y-6,146,35);
        place(root,total,-180,y+2,150,20);
        y+=5;
    }else place(root,total,-26,y+2,152,20);
    NSView *box=panel(card(),15);
    place(root,box,24,y+32,-24,-74);
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,650,180)];
    scroll.hasVerticalScroller=YES;scroll.autohidesScrollers=YES;
    scroll.borderType=NSNoBorder;scroll.drawsBackground=NO;
    place(box,scroll,8,8,-8,-8);
    self.table=[[NSTableView alloc] initWithFrame:scroll.contentView.bounds];
    self.table.style=NSTableViewStyleInset;
    self.table.backgroundColor=card();
    self.table.rowHeight=42;
    self.table.gridStyleMask=NSTableViewSolidHorizontalGridLineMask;
    self.table.gridColor=NSColor.separatorColor;
    self.table.allowsMultipleSelection=NO;self.table.allowsEmptySelection=NO;
    self.table.columnAutoresizingStyle=NSTableViewUniformColumnAutoresizingStyle;
    self.table.target=self;self.table.doubleAction=@selector(onDoubleClick:);
    if(self.devices) {
        self.table.headerView=nil;
        [self addColumn:@"name" title:@"Meter" width:618];
    } else {
        [self addColumn:@"name" title:@"Recording" width:self.storage?155:230];
        [self addColumn:@"readings" title:@"Readings" width:122];
        [self addColumn:@"interval" title:@"Interval" width:100];
        [self addColumn:@"duration" title:@"Duration" width:145];
        if(self.storage)[self addColumn:@"size" title:@"Sample data" width:110];
    }
    scroll.documentView=self.table;
    self.table.dataSource=self;self.table.delegate=self;
    [root layoutSubtreeIfNeeded];
    [self.table sizeToFit];
    [self.table reloadData];
    NSInteger item=MAX(0,MIN(self.initial,(NSInteger)self.rows.count-1));
    [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:item] byExtendingSelection:NO];
    [self.table scrollRowToVisible:item];
    [self.window makeFirstResponder:self.table];
}
- (void)addButtons:(NSView *)root {
    CGFloat left=22;
    for(NSInteger i=(NSInteger)self.actions.count-1;i>0;i--) {
        NSButton *b=button(self.actions[i],self,@selector(onButton:));
        b.tag=i;
        if([b.title isEqual:@"Refresh"])self.refreshButton=b;
        if([self.actions[i] isEqual:self.back]) b.keyEquivalent=@"\033";
        CGFloat width=MAX(86,b.intrinsicContentSize.width+8);
        place(root,b,left,-20,width,36);
        left+=width+6;
    }
    self.primary=button(self.actions[0],self,@selector(onButton:));
    self.primary.tag=0;self.primary.keyEquivalent=@"\r";self.primary.bezelColor=rgb(0x007568);
    CGFloat right=MAX(112,self.primary.intrinsicContentSize.width+14);
    place(root,self.primary,-22,-20,right,36);
    if(self.data[@"formats"]) {
        self.format=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        self.format.controlSize=NSControlSizeLarge;
        self.format.font=[NSFont systemFontOfSize:13];
        [self.format addItemsWithTitles:self.data[@"formats"]];
        [self.format selectItemAtIndex:[self.data[@"format"] integerValue]];
        self.format.accessibilityLabel=@"Export format";
        self.format.toolTip=@"CSV shows positive values and uses the meter’s energy and capacity totals. Raw JSON keeps the original signs.";
        place(root,self.format,-right-30,-20,168,36);
    }
}
- (void)applicationWillFinishLaunching:(NSNotification *)notice {
    self.info=NSBundle.mainBundle.infoDictionary;
    NSMenu *main=[[NSMenu alloc] init];
    NSMenuItem *item=[[NSMenuItem alloc] init];
    [main addItem:item];
    NSMenu *menu=[[NSMenu alloc] initWithTitle:@"KM003C Offline Recordings"];
    item.submenu=menu;
    [menu addItemWithTitle:@"About KM003C Offline Recordings" action:@selector(about:) keyEquivalent:@""].target=self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Close Window" action:@selector(onClose:) keyEquivalent:@"w"].target=self;
    [menu addItemWithTitle:@"Quit KM003C Offline Recordings" action:@selector(terminate:) keyEquivalent:@"q"].target=NSApp;
    NSMenuItem *file=[[NSMenuItem alloc] init];
    [main addItem:file];
    file.submenu=[[NSMenu alloc] initWithTitle:@"File"];
    [file.submenu addItemWithTitle:@"Open CSV Graph…" action:@selector(openCSV:) keyEquivalent:@"o"].target=self;
    [file.submenu addItemWithTitle:@"Debug Log…" action:@selector(showTransferLog:) keyEquivalent:@""].target=self;
    NSApp.mainMenu=main;
}
- (void)applicationDidFinishLaunching:(NSNotification *)notice {
    NSWindowStyleMask mask=NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable;
    self.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,892,638) styleMask:mask backing:NSBackingStoreBuffered defer:NO];
    self.window.title=@"KM003C Offline Recordings";
    self.window.titlebarAppearsTransparent=YES;self.window.titleVisibility=NSWindowTitleHidden;
    self.window.contentMinSize=NSMakeSize(710,580);
    self.window.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    self.window.delegate=self;self.window.releasedWhenClosed=NO;
    self.window.backgroundColor=paper();
    [self.window center];
    [self.window setFrameAutosaveName:@"PZ.Main.17"];
    self.meters=@[];self.devices=YES;
    [self render];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self watchUSB];
    [self scan];
}
- (void)render {
    self.table.delegate=nil;self.table.dataSource=nil;
    self.table=nil;self.format=nil;self.refreshButton=nil;self.graphButton=nil;
    self.window.contentView=[[NSView alloc] initWithFrame:self.window.contentView.bounds];
    if(self.devices) {
        self.rows=[self.meters valueForKey:@"label"];
        self.back=@"Quit";
        self.actions=self.rows.count?@[@"List Recordings",@"Refresh",self.back]:@[@"Refresh",self.back];
        self.data=@{@"status":self.status?:@"",@"devices":self.rows};
    } else {
        self.rows=[self.records valueForKey:@"name"];
        self.back=self.storage?@"Back":@"Back to Devices";
        self.actions=self.storage?(self.rows.count?@[@"Details",self.back]:@[self.back]):
            (self.rows.count?@[@"Export…",@"Browse Storage",self.back]:@[@"Browse Storage",self.back]);
        NSMutableDictionary *data=[@{@"status":self.storage?@"":(self.status?:@""),
            @"savedCSV":self.savedCSV?:@"",@"records":self.records,
            @"meter":[@"POWER-Z KM003C · " stringByAppendingString:self.device[@"label"]]} mutableCopy];
        if(!self.storage && self.rows.count) {
            data[@"formats"]=@[@"Compatible CSV",@"Raw JSON"];
            data[@"format"]=@(self.formatIndex);
        }
        self.data=data;
    }
    BOOL list=self.devices?self.rows.count>1:self.rows.count>0;
    BOOL connected=!self.devices||self.rows.count>0;
    NSString *status=self.data[@"status"];
    BOOL success=[status hasPrefix:@"Saved "];
    CGFloat banner=status.length?(success?58:98):0;
    NSView *root=self.window.contentView;
    place(root,text(@"POWER-Z",11,NSFontWeightBold,accent()),26,3,200,16);
    NSString *title=self.devices?@"USB meters":(self.storage?@"Meter storage":@"Recordings");
    place(root,text(title,27,NSFontWeightBold,ink()),25,20,-414,36);
    self.debugButton=button(@"Debug Log",self,@selector(showTransferLog:));
    self.debugButton.enabled=self.lastTrace!=nil;
    self.debugButton.toolTip=@"View or copy the latest export or direct graph transfer log.";
    place(root,self.debugButton,-276,15,125,35);
    NSButton *open=button(@" Open CSV…",self,@selector(openCSV:));
    self.openButton=open;
    open.image=symbol(@"chart.xyaxis.line",14);
    open.imagePosition=NSImageLeft;open.toolTip=@"Open a CSV graph (⌘O)";
    place(root,open,-128,15,142,35);
    NSButton *about=button(@" About",self,@selector(about:));
    about.image=symbol(@"info.circle",14);
    about.imagePosition=NSImageLeft;
    place(root,about,-22,15,100,35);
    NSView *hero=panel(rgb(0x103336),19);
    place(root,hero,24,68,-24,114);
    NSColor *light=connected?mint():rgb(0xffca7a);
    place(hero,panel(light,4),22,22,8,8);
    place(hero,text(connected?@"Connected":@"Disconnected",13,NSFontWeightSemibold,light),37,17,-178,20);
    place(hero,text(@"KM003C",25,NSFontWeightBold,NSColor.whiteColor),20,40,-178,33);
    NSString *detail=@"USB-C power meter";
    if(self.devices && self.rows.count==1) detail=[self.data[@"devices"] firstObject];
    if(self.devices && self.rows.count>1) detail=@"Multiple meters detected";
    if(!self.devices) detail=[[self.data[@"meter"] componentsSeparatedByString:@" · "] count]>1?
            [[self.data[@"meter"] componentsSeparatedByString:@" · "] lastObject]:@"Read-only access";
    NSTextField *identity=text(detail,14,NSFontWeightRegular,rgb(0xc3dcd8));
    identity.toolTip=detail;
    place(hero,identity,22,77,self.storage?171:-178,21);
    if(self.storage)kmStorageTotals(hero,self.storageTotals);
    else place(hero,[[PZMeter alloc] initWithFrame:NSZeroRect],-22,4,136,106);
    if(status.length) {
        NSColor *color=success?accent():tone(0x963623,0xffbaa6);
        NSView *notice=panel(success?tone(0xd8f4ea,0x163f37):tone(0xffe6dd,0x482922),12);
        place(root,notice,24,194,-24,banner-10);
        place(notice,glyph(success?@"checkmark.circle.fill":@"exclamationmark.triangle.fill",16,color),12,12,22,22);
        NSTextField *message=paragraph(status,color);
        message.toolTip=status;
        BOOL canView=success && [self.data[@"savedCSV"] length];
        place(notice,message,43,9,canView?-169:-12,-5);
        if(canView)place(notice,button(@"View Saved CSV",self,@selector(openLastCSV:)),-10,6,149,35);
    }
    [self addButtons:root];
    if(list) [self addList:root top:203+banner];
    else {
        NSView *box=panel(card(),16);
        place(root,box,24,199+banner,-24,-74);
        NSString *headline=!connected?@"Connect your meter":(self.devices?@"Ready to read":@"No saved recordings");
        NSString *body=!connected?@"Connect the HID/PC port to your Mac with a USB data cable. The meter will appear automatically.":
            (self.devices?@"Choose List Recordings to see the sessions saved on this meter. Your data stays on your Mac.":
             @"Finish a recording on the meter, then go back to the device list and open it again.");
        place(box,glyph(!connected?@"cable.connector":@"waveform",26,accent()),22,23,34,34);
        place(box,text(headline,17,NSFontWeightSemibold,ink()),74,22,-22,24);
        place(box,paragraph(body,muted()),74,53,-32,50);
    }
    if(!list)[self.window makeFirstResponder:self.primary];
}
@end

int main(void){
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) PZPicker *controller=[[PZPicker alloc] init];
        NSApp.delegate=controller;
        [NSApp run];
        return 0;
    }
}
