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
static NSColor *accent(void) { return NSColor.controlAccentColor; }
static NSColor *ink(void) { return NSColor.labelColor; }
static NSColor *muted(void) { return NSColor.secondaryLabelColor; }
static NSColor *paper(void) { return NSColor.windowBackgroundColor; }
static NSColor *card(void) { return NSColor.controlBackgroundColor; }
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
// AppKit scales toolbar symbols to a standard slot. Give only the artwork
// an inset so the native glass group, menu arrow and hit targets stay intact.
static NSImage *toolbarImage(NSString *name) {
    NSImage *source=symbol(name,14);
    CGFloat longest=MAX(source.size.width,source.size.height);
    if(longest<=0)return source;
    CGFloat scale=16.0/longest;
    NSSize size=NSMakeSize(source.size.width*scale,source.size.height*scale);
    NSImage *image=[NSImage imageWithSize:NSMakeSize(20,20) flipped:NO drawingHandler:^BOOL(NSRect rect){
        NSRect dest=NSMakeRect(NSMidX(rect)-size.width/2,NSMidY(rect)-size.height/2,size.width,size.height);
        [source drawInRect:dest fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
        return YES;
    }];
    image.template=YES;
    return image;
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

// A recording page scrolls as a single document beneath the unified toolbar.
// The inner table scroll view only hosts AppKit's native column headers.
@interface KMHeaderScroll:NSScrollView @end
@implementation KMHeaderScroll
- (void)scrollWheel:(NSEvent *)event { [self.nextResponder scrollWheel:event]; }
@end

@interface KMRecordingTable:NSTableView @end
@implementation KMRecordingTable
- (NSMenu *)menuForEvent:(NSEvent *)event {
    NSInteger row=[self rowAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if(!self.enabled || row<0)return nil;
    [self selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    return [super menuForEvent:event];
}
@end

static NSView *sheetSurface(NSWindow *sheet) {
    NSVisualEffectView *surface=[[NSVisualEffectView alloc] initWithFrame:sheet.contentView.bounds];
    surface.material=NSVisualEffectMaterialSheet;
    surface.blendingMode=NSVisualEffectBlendingModeBehindWindow;
    sheet.contentView=surface;
    return surface;
}

#import "Home.h"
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

static NSString *kmMacCPU(void) {
    char cpu[256]={0};
    size_t length=sizeof(cpu);
    if(sysctlbyname("machdep.cpu.brand_string",cpu,&length,NULL,0)==0 && cpu[0])
        return [NSString stringWithUTF8String:cpu]?:@"Unavailable";
    return @"Apple Silicon";
}

static void kmStorageTotals(NSView *hero,NSDictionary *summary) {
    NSStackView *strip=[[NSStackView alloc] initWithFrame:NSZeroRect];
    strip.orientation=NSUserInterfaceLayoutOrientationHorizontal;
    strip.distribution=NSStackViewDistributionFillEqually;
    strip.alignment=NSLayoutAttributeCenterY;
    strip.spacing=8;
    place(hero,strip,245,4,-14,70);
    for(NSArray *item in @[@[@"Recordings",@"recordings"],@[@"Readings",@"readings"],@[@"Sample data",@"size"]]) {
        NSView *cell=[NSView new];
        [strip addArrangedSubview:cell];
        [cell.heightAnchor constraintEqualToConstant:70].active=YES;
        NSTextField *label=text(item[0],12,NSFontWeightMedium,muted());
        NSTextField *value=text(summary[item[1]],19,NSFontWeightSemibold,ink());
        label.alignment=NSTextAlignmentCenter;
        value.alignment=NSTextAlignmentCenter;
        value.toolTip=[NSString stringWithFormat:@"%@  %@",item[0],value.stringValue];
        place(cell,label,4,10,-4,18);
        place(cell,value,4,30,-4,28);
    }
}

@interface KMFlippedDocument:NSView @end
@implementation KMFlippedDocument
- (BOOL)isFlipped { return YES; }
@end

@interface PZPicker : NSObject <NSApplicationDelegate,NSWindowDelegate,NSTableViewDataSource,NSTableViewDelegate,NSToolbarDelegate>
@property(nonatomic,strong) NSDictionary *device,*data,*info,*storageTotals;
@property(nonatomic,strong) NSArray *meters,*entries,*records,*slots;
@property(nonatomic,strong) NSString *status,*savedCSV;
@property(nonatomic) NSInteger initial;
@property(nonatomic,strong) KMUSBMonitor *usbMonitor;
@property(nonatomic,strong) NSTimer *usbFallback;
@property(nonatomic) NSUInteger usbRevision;
@property(nonatomic) BOOL usbPending,usbScanning,usbRetry;
@property(nonatomic,strong) KMJob *job;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic,strong) NSWindow *progressSheet;
@property(nonatomic,strong) NSProgressIndicator *bar,*activity;
@property(nonatomic,strong) NSTextField *phase,*percent,*countText,*timing;
@property(nonatomic,strong) NSButton *cancelButton,*confirmButton;
@property(nonatomic,strong) NSWindow *window, *sheet;
@property(nonatomic,strong) NSView *catalogView;
@property(nonatomic) NSRect catalogFrame;
@property(nonatomic) NSSize appliedGraphSize;
@property(nonatomic) BOOL fullScreenTransition,graphBeforeFullScreen;
@property(nonatomic,weak) KMGraphView *activeGraph;
@property(nonatomic) NSInteger loadTicket;
@property(nonatomic,strong) NSTableView *table;
@property(nonatomic,strong) NSButton *primary,*graphButton,*rawGraphButton;
@property(nonatomic,copy) NSArray<NSString *> *rows;
@property(nonatomic,copy) NSString *primaryTitle;
@property(nonatomic,copy) NSString *back, *detailsHeading;
@property(nonatomic,strong) NSDictionary<NSString *,NSTextField *> *detailFields;
@property(nonatomic,copy) NSArray<NSString *> *detailKeys;
@property(nonatomic,strong) NSButton *detailsCopyButton,*historyButton;
@property(nonatomic,strong) NSView *aboutView;
@property(nonatomic) BOOL aboutOpen;
@property(nonatomic) BOOL devices,storage,finished;
@end

// Only the catalog stores its position. Open the viewer on the display
// containing the current window, even after a change of monitors.
static NSString *const KMCatalogFrameName=@"PZ.Catalog.1";
static NSString *const KMGraphSizeKey=@"PZ.GraphSize.1";

static NSRect kmFitFrame(NSRect frame,NSRect visible,NSSize minimum) {
    if(NSIsEmptyRect(visible))return frame;
    frame.size.width=MIN(NSWidth(visible),MAX(minimum.width,NSWidth(frame)));
    frame.size.height=MIN(NSHeight(visible),MAX(minimum.height,NSHeight(frame)));
    frame.origin.x=MAX(NSMinX(visible),MIN(NSMinX(frame),NSMaxX(visible)-NSWidth(frame)));
    frame.origin.y=MAX(NSMinY(visible),MIN(NSMinY(frame),NSMaxY(visible)-NSHeight(frame)));
    return frame;
}

@implementation PZPicker
- (BOOL)canSizeWindow {
    return !self.fullScreenTransition && !(self.window.styleMask & NSWindowStyleMaskFullScreen);
}
- (void)rememberWindowFrame {
    if(![self canSizeWindow])return;
    NSRect frame=self.window.frame;
    if(self.catalogView){
        // A screen-size clamp alone should not replace a larger preference.
        if(!NSEqualSizes(frame.size,self.appliedGraphSize)){
            [NSUserDefaults.standardUserDefaults setObject:NSStringFromSize(frame.size) forKey:KMGraphSizeKey];
            self.appliedGraphSize=frame.size;
        }
    }else{
        self.catalogFrame=frame;
        [self.window saveFrameUsingName:KMCatalogFrameName];
    }
}
- (void)applyPageFrame {
    if(![self canSizeWindow])return;
    NSWindow *window=self.window;
    NSScreen *screen=window.screen?:NSScreen.mainScreen;
    NSRect visible=screen.visibleFrame, current=window.frame;
    NSRect target=self.catalogFrame;
    if(self.catalogView){
        NSString *stored=[NSUserDefaults.standardUserDefaults stringForKey:KMGraphSizeKey];
        NSSize size=stored?NSSizeFromString(stored):NSZeroSize;
        if(!isfinite(size.width) || !isfinite(size.height) || size.width<=0 || size.height<=0)
            size=NSMakeSize(1280,820);
        target=NSMakeRect(round(NSMidX(current)-size.width/2),round(NSMidY(current)-size.height/2),
                          size.width,size.height);
    }
    if(NSIsEmptyRect(target))return;
    NSSize minimum=[window frameRectForContentRect:(NSRect){NSZeroPoint,window.contentMinSize}].size;
    target=kmFitFrame(target,visible,minimum);
    if(!NSEqualRects(current,target))
        [window setFrame:target display:NO animate:NO];
    if(self.catalogView)self.appliedGraphSize=window.frame.size;
}
- (void)windowWillEnterFullScreen:(NSNotification *)note {
    [self rememberWindowFrame];
    self.graphBeforeFullScreen=self.catalogView!=nil;
    self.fullScreenTransition=YES;
}
- (void)windowDidEnterFullScreen:(NSNotification *)note {self.fullScreenTransition=NO;}
- (void)windowWillExitFullScreen:(NSNotification *)note {self.fullScreenTransition=YES;}
- (void)windowDidExitFullScreen:(NSNotification *)note {
    self.fullScreenTransition=NO;
    if(self.graphBeforeFullScreen!=(self.catalogView!=nil))[self applyPageFrame];
}
- (void)windowDidFailToEnterFullScreen:(NSWindow *)window {self.fullScreenTransition=NO;}
- (void)windowDidFailToExitFullScreen:(NSWindow *)window {self.fullScreenTransition=NO;}

- (NSInteger)selection {
    if(self.table) return self.table.selectedRow;
    return self.rows.count?0:-1;
}
- (void)refreshProgress {
    KMJob *job=self.job;
    NSDictionary *p=job.progress;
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
    self.phase.stringValue=cancelling?@"Cancelling…":question?@"Recording changed":stage;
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
    if(measured){
        double fraction=(double)done/total;
        if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion || fraction<=self.bar.doubleValue)
            self.bar.doubleValue=fraction;
        else [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context){
            context.duration=.09;
            [self.bar.animator setDoubleValue:fraction];
        } completionHandler:nil];
    }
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
    NSView *root=sheetSurface(panel);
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
    [self refreshProgress];
    [self.window beginSheet:panel completionHandler:nil];
    self.timer=[NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer){[self refreshProgress];}];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSModalPanelRunLoopMode];
}
- (void)acceptCatalog:(NSDictionary *)reply {
    self.entries=reply[@"entries"];
    // Display higher recording numbers first, but always send the actual
    // meter slot to the USB helper, including after a catalog refresh.
    NSArray *records=reply[@"records"];
    NSMutableArray<NSNumber *> *slots=[NSMutableArray array];
    for(NSUInteger i=0;i<records.count;i++)[slots addObject:@(i)];
    [slots sortUsingComparator:^NSComparisonResult(NSNumber *a,NSNumber *b){
        NSString *left=records[a.unsignedIntegerValue][@"name"];
        NSString *right=records[b.unsignedIntegerValue][@"name"];
        return [right compare:left options:NSNumericSearch];
    }];
    self.slots=slots;
    NSMutableArray *ordered=[NSMutableArray array];
    for(NSNumber *slot in slots)[ordered addObject:records[slot.unsignedIntegerValue]];
    self.records=ordered;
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
    if(transfer) [self beginProgress:graph?request[@"item"][@"filename"]:file.lastPathComponent graph:graph];
    else {
        self.primary.enabled=NO;
        if(!self.rows.count || ![request[@"kind"] isEqual:@"devices"])
            self.primary.title=self.rows.count?@"Reading…":@"Scanning…";
        self.table.enabled=NO;
        self.graphButton.enabled=self.rawGraphButton.enabled=NO;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSDictionary *reply=[job execute:request];
            dispatch_async(dispatch_get_main_queue(),^{
                if(transfer) {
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
                    self.primary.title=self.primaryTitle;
                    self.primary.enabled=YES;
                    self.table.enabled=YES;
                    [self.window makeFirstResponder:self.table];
                    return;
                }
                NSString *error=reply[@"error"];
                if(graph) {
                    if(job.cancelled || [reply[@"cancelled"] boolValue])return;
                    if(!error && job.graphSource.length) {
                        // Keep the existing list, scroll position and export format.
                        // A changed catalog must be refreshed before returning to it.
                        if(reply[@"entries"]) {
                            [self acceptCatalog:reply];
                            self.initial=[self.slots indexOfObject:reply[@"index"]];
                        }
                        if(reply[@"entries"] || self.status.length) {
                            self.status=nil;self.savedCSV=nil;[self render];
                        }
                        [self displayGraph:[job takeGraph] name:request[@"item"][@"filename"] sourceData:job.graphSource original:job.originalLog];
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
                            self.initial=[self.slots indexOfObject:reply[@"index"]];
                        }
                    } else if(reply[@"devices"]) {
                        BOOL changed=![self.meters isEqual:reply[@"devices"]];
                        self.meters=reply[@"devices"];
                        if(changed && [self openSingleMeter])return;
                        NSUInteger match=self.device?[self.meters indexOfObject:self.device]:NSNotFound;
                        self.initial=match==NSNotFound?0:(NSInteger)match;
                    } else {
                        [self acceptCatalog:reply];
                        self.devices=NO;self.initial=0;
                    }
                }
                [self render];
            });
        }
    });
}
- (void)saveGraphCSV:(NSButton *)sender {
    if(self.job || self.window.attachedSheet || !self.activeGraph)return;
    KMGraphView *graph=self.activeGraph;
    BOOL raw=graph.rawMeter;
    NSData *bytes=graph.sourceData;
    if(!bytes.length)return;
    NSSavePanel *panel=NSSavePanel.savePanel;
    panel.allowedContentTypes=@[UTTypeCommaSeparatedText];
    panel.nameFieldStringValue=kmExportName(graph.recordingName,YES);
    panel.message=@"Save CSV with Wh and Ah counted in both directions. Abrupt counter jumps are excluded.";
    panel.canCreateDirectories=YES;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
        if(response!=NSModalResponseOK || !panel.URL || self.finished)return;
        KMJob *job=[KMJob new];job.destination=panel.URL;self.job=job;
        sender.enabled=NO;sender.title=@"Saving…";
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            @autoreleasepool {
                NSString *issue=nil;
                if(raw){
                    NSString *log=[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
                    NSDictionary *result=[job execute:@{@"kind":@"saveGraphCSV",@"rawLog":log}];
                    issue=result[@"error"];
                }else issue=[job saveBytes:bytes];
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
    [self transferRecording:YES raw:sender==self.rawGraphButton];
}
- (void)transferRecording:(BOOL)graph raw:(BOOL)raw {
    if(self.selection<0 || self.selection>=(NSInteger)self.entries.count)return;
    self.loadTicket++;
    self.initial=self.selection;
    BOOL csv=!raw;
    NSNumber *slot=self.slots[self.initial];
    NSDictionary *item=self.entries[slot.unsignedIntegerValue];
    if((csv || graph) && [item[@"interval_ms"] integerValue]<=0) {
        self.status=@"The meter did not save a valid interval. Try Raw JSON.";
        [self render];return;
    }
    NSDictionary *request=@{@"kind":graph?@"graph":@"export",@"item":item,@"index":slot,@"device":self.device,@"csv":@(csv),@"rawGraph":@(graph && raw)};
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
                if(!self.devices && index!=NSNotFound){
                    // A second meter can appear or disappear without changing the open list.
                    [self updateToolbar];
                    return;
                }
                self.initial=index==NSNotFound?0:(NSInteger)index;
                self.status=nil;
                self.savedCSV=nil;
                self.devices=YES;
                self.storage=NO;
                self.device=nil;
                self.entries=nil;self.slots=nil;
                self.records=nil;
                self.storageTotals=nil;
                if(![self openSingleMeter])[self render];
            });
        }
    });
}
- (void)applicationDidBecomeActive:(NSNotification *)notification {
    if(self.window && !self.job) [self usbChanged];
}
- (void)usbWake:(NSNotification *)notification { [self usbChanged]; }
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
    [self rememberWindowFrame];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self.usbFallback invalidate];
    self.usbMonitor=nil;
}
// A single meter opens directly. Failed reads wait for an explicit retry.
- (BOOL)openSingleMeter {
    if(self.meters.count!=1 || !self.devices || self.catalogView || self.window.attachedSheet || self.job)return NO;
    self.initial=0;
    self.device=self.meters.firstObject;
    [self run:@{@"kind":@"catalog",@"device":self.device} destination:nil];
    return YES;
}
- (void)scan {
    [self run:@{@"kind":@"devices"} destination:nil];
}
- (void)navigate:(NSString *)action {
    if([action isEqual:@"Quit"]){ [NSApp terminate:nil];return; }
    if(self.job || self.window.attachedSheet)return;
    self.loadTicket++;
    if([action isEqual:@"Check Connection"] || [action isEqual:@"Refresh"]) { [self scan];return; }
    if([action isEqual:@"Retry"]){[self openSingleMeter];return;}
    if([action isEqual:@"List Recordings"]) {
        if(self.selection<0)return;
        self.initial=self.selection;
        self.device=self.meters[self.selection];
        [self run:@{@"kind":@"catalog",@"device":self.device} destination:nil];
    } else if([action isEqual:@"Back to Devices"]) {
        self.devices=YES;self.storage=NO;self.status=nil;self.savedCSV=nil;
        NSUInteger index=[self.meters indexOfObject:self.device];
        self.initial=index==NSNotFound?0:(NSInteger)index;
        [self render];
        [self scan];
    } else if([action isEqual:@"Back"] || [action isEqual:@"Browse Storage"]) {
        self.initial=MAX(0,self.selection);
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
        [self rememberWindowFrame];
        self.loadTicket++;
        if([self.catalogView isKindOfClass:NSScrollView.class])
            self.window.styleMask|=NSWindowStyleMaskFullSizeContentView;
        else self.window.styleMask&=~NSWindowStyleMaskFullSizeContentView;
        self.activeGraph=nil;
        self.window.titlebarAppearsTransparent=NO;
        self.window.appearance=nil;
        NSView *catalog=self.catalogView;
        self.catalogView=nil;
        if(self.usbPending)[self scheduleUSBCheck:0];
        self.window.acceptsMouseMovedEvents=NO;
        [self updateToolbar];
        [self applyPageFrame];
        self.window.contentView=catalog;
        [self.window makeFirstResponder:self.table];
    } else if(!self.storage && !self.devices && self.meters.count<=1) {
        [self navigate:@"Quit"];
    } else [self navigate:self.back];
}
- (void)displayGraph:(KMGraph)g name:(NSString *)name sourceData:(NSData *)source original:(NSString *)original {
    BOOL entering=!self.catalogView;
    if(entering){
        [self rememberWindowFrame];
        self.catalogView=self.window.contentView;
    }
    KMGraphView *graph=[[KMGraphView alloc] initWithGraph:g title:name owner:self sourceData:source];
    self.activeGraph=graph;
    if(@available(macOS 26.0,*)){
        // Extend the graph background under the system glass. AppKit keeps
        // the interactive graph inside the unobscured safe area.
        self.window.styleMask|=NSWindowStyleMaskFullSizeContentView;
        self.window.titlebarAppearsTransparent=YES;
        self.window.appearance=graph.appearance;
        NSBackgroundExtensionView *background=[[NSBackgroundExtensionView alloc] initWithFrame:self.window.contentView.bounds];
        background.contentView=graph;
        self.window.contentView=background;
    }else{
        self.window.styleMask&=~NSWindowStyleMaskFullSizeContentView;
        self.window.contentView=graph;
    }
    graph.originalLog=original;
    self.window.title=name;
    self.window.subtitle=g.rawMeter?@"Raw meter samples":source?@"CSV preview":@"CSV graph";
    [self updateToolbar];
    if(entering)[self applyPageFrame];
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
                }else [self displayGraph:owned name:url.lastPathComponent sourceData:nil original:nil];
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
    if(self.storage && self.selection>=0 && self.data[@"records"]) {
        [self showDetails:self.data[@"records"][self.selection]];
        return;
    }
    [self navigate:self.primaryTitle];
}
- (void)onDoubleClick:(id)sender {
    if(self.table.clickedRow<0 || self.job)return;
    if(self.graphButton)[self viewRecording:self.graphButton];
    else if(self.primary.enabled)[self onButton:self.primary];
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
    NSView *root=sheetSurface(sheet);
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
    done.keyEquivalent=@"\r";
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
    NSVisualEffectView *root=[[NSVisualEffectView alloc] initWithFrame:self.aboutView.bounds];
    root.material=NSVisualEffectMaterialSheet;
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
    KMFlippedDocument *doc=[[KMFlippedDocument alloc] initWithFrame:NSMakeRect(0,0,width,1)];
    CGFloat y=0;
    for(NSArray *entry in releases) {
        BOOL installed=[self.info[@"CFBundleShortVersionString"] isEqual:entry[0]];
        NSString *version=[NSString stringWithFormat:@"Version %@   ·   Build %@%@",entry[0],entry[1],
            installed?@"   ·   Installed":@""];
        PZCard *row=panel(installed?[accent() colorWithAlphaComponent:.12]:card(),14);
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
    done.keyEquivalent=@"\r";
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
               @[@"Compatibility",@"Apple Silicon (arm64)"],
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

- (NSTableRowView *)tableView:(NSTableView *)table rowViewForRow:(NSInteger)row {
    if(!self.graphButton)return nil;
    KMRecordingRow *view=[table makeViewWithIdentifier:@"RecordingRow" owner:self];
    if(!view){view=[KMRecordingRow new];view.identifier=@"RecordingRow";}
    return view;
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
            NSImageView *icon=glyph(self.devices?@"cable.connector":@"waveform",15,self.graphButton?kmBlue():accent());
            place(cell,icon,6,self.graphButton?9:11,20,20);
            cell.imageView=icon;
        }
        NSTextField *label=text(@"",13,name?NSFontWeightSemibold:NSFontWeightRegular,NSColor.labelColor);
        if(!name) label.font=[NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
        place(cell,label,name?36:5,self.graphButton?10:13,-5,19);
        cell.textField=label;
    }
    NSString *value=self.devices?self.rows[row]:self.data[@"records"][row][key];
    cell.textField.stringValue=value?:@"";
    cell.toolTip=value;
    return cell;
}
- (void)tableViewSelectionDidChange:(NSNotification *)notice {
    if(self.graphButton && self.selection>=0 && self.table.window && NSApp.currentEvent.type==NSEventTypeKeyDown){
        NSView *page=self.table.enclosingScrollView.superview;
        [page scrollRectToVisible:[self.table convertRect:[self.table rectOfRow:self.selection] toView:page]];
    }
    self.primary.enabled=!self.job && self.selection>=0;
    self.graphButton.enabled=self.rawGraphButton.enabled=!self.job && self.selection>=0;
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
    place(root,text(self.devices?@"Choose a meter":(self.storage?@"Saved recordings":@"Saved on meter"),
                    self.devices||self.storage?16:20,NSFontWeightSemibold,ink()),26,y,-315,26);
    NSTextField *total=text(self.storage?@"16 bytes per reading":count,13,NSFontWeightMedium,muted());
    total.alignment=NSTextAlignmentRight;
    if(!self.devices && !self.storage){
        self.graphButton=kmPrimaryButton(@" View Graph",self,@selector(viewRecording:));
        self.graphButton.image=symbol(@"chart.xyaxis.line",14);
        self.graphButton.imagePosition=NSImageLeft;
        self.graphButton.imageHugsTitle=YES;
        self.graphButton.toolTip=@"Preview the CSV with Wh and Ah corrections (⌘G)";
        self.graphButton.keyEquivalent=@"g";
        self.graphButton.keyEquivalentModifierMask=NSEventModifierFlagCommand;
        self.rawGraphButton=button(@" Raw Graph",self,@selector(viewRecording:));
        self.rawGraphButton.image=symbol(@"waveform",14);
        self.rawGraphButton.imagePosition=NSImageLeft;
        self.rawGraphButton.toolTip=@"Inspect stored readings directly, including Wh drops, with no CSV conversion";
        place(root,self.rawGraphButton,-166,y-5,128,35);
        place(root,self.graphButton,-22,y-5,136,35);
        y+=5;
    }else place(root,total,-26,y+2,152,20);
    NSView *box=self.graphButton?[KMHomePanel new]:[NSView new];
    CGFloat inset=self.graphButton?22:12;
    place(root,box,inset,y+32,-inset,self.primary?-70:-10);
    Class host=self.graphButton?KMHeaderScroll.class:NSScrollView.class;
    NSScrollView *scroll=[[host alloc] initWithFrame:NSMakeRect(0,0,650,180)];
    scroll.automaticallyAdjustsContentInsets=NO;
    scroll.hasVerticalScroller=!self.graphButton;scroll.autohidesScrollers=YES;
    scroll.borderType=NSNoBorder;scroll.drawsBackground=NO;
    place(box,scroll,8,8,-8,-8);
    self.table=[[KMRecordingTable alloc] initWithFrame:scroll.contentView.bounds];
    if(self.graphButton)self.table.menu=[self recordingMenu:YES];
    self.table.style=NSTableViewStyleInset;
    self.table.backgroundColor=NSColor.clearColor;
    self.table.rowHeight=self.graphButton?38:42;
    self.table.gridStyleMask=NSTableViewGridNone;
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
    if(self.graphButton){
        NSScrollView *page=(NSScrollView *)self.window.contentView;
        CGFloat bottom=NSMaxY([self.table rectOfRow:self.rows.count-1]);
        // AppKit installs the column header on the next layout pass. Reserve
        // it explicitly so the last row is never clipped on initial display.
        CGFloat header=MAX(32,ceil(NSHeight(self.table.headerView.frame)));
        // The outer page already handles the toolbar inset. Keep the list
        // snug around its last row, with a small margin below the card.
        // The full-size content view can still have its previous frame
        // until the next layout pass. Reserve the compact toolbar then too.
        CGFloat covered=MAX(40,NSHeight(self.window.frame)-NSHeight(self.window.contentLayoutRect));
        CGFloat height=y+32+8+header+ceil(bottom)+8+10;
        if([self canSizeWindow] && !self.status.length && !self.window.zoomed &&
           NSHeight(self.window.frame)>height+covered+12) {
            NSRect frame=self.window.frame;
            CGFloat top=NSMaxY(frame);
            frame.size.height=MAX(self.window.contentMinSize.height,height+covered+6);
            frame.origin.y=top-frame.size.height;
            self.catalogFrame=frame;
            [self applyPageFrame];
        }
        [root setFrameSize:NSMakeSize(NSWidth(root.bounds),height)];
        [root layoutSubtreeIfNeeded];
        [page tile];
        [root scrollPoint:NSMakePoint(0,-page.contentInsets.top)];
        if(item>0){
            NSRect row=[self.table rectOfRow:item];
            CGFloat top=y+40+header+NSMidY(row)-NSHeight(page.contentView.bounds)/2;
            // AppKit applies the toolbar inset after the first layout.
            // Recenter once the outer scroll range includes that inset.
            void (^reveal)(void)=^{
                if(page.window && self.table.selectedRow==item)
                    [root scrollPoint:NSMakePoint(0,MAX(-page.contentInsets.top,top))];
            };
            reveal();
            dispatch_async(dispatch_get_main_queue(),reveal);
        }
    }else [self.table scrollRowToVisible:item];
    [self.window makeFirstResponder:self.table];
}
- (void)addButtons:(NSView *)root {
    if(!self.primaryTitle)return;
    self.primary=button(self.primaryTitle,self,@selector(onButton:));
    self.primary.keyEquivalent=@"\r";
    place(root,self.primary,-22,-18,MAX(112,self.primary.intrinsicContentSize.width+14),36);
}
- (void)compareGraph:(NSSegmentedControl *)sender {
    KMGraphView *graph=self.activeGraph;
    if(!graph.originalLog)return;
    BOOL raw=sender.selectedSegment==1;
    if(self.job || self.window.attachedSheet || raw==graph.rawMeter){
        sender.selectedSegment=graph.rawMeter?1:0;return;
    }
    self.loadTicket++;
    KMJob *job=[KMJob new];self.job=job;
    NSString *log=graph.originalLog;
    sender.enabled=NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSDictionary *result=[job execute:@{@"kind":@"compareGraph",@"rawLog":log,@"rawGraph":@(raw)}];
        dispatch_async(dispatch_get_main_queue(),^{
            self.job=nil;sender.enabled=YES;
            if(self.finished){[NSApp terminate:nil];return;}
            if(self.activeGraph!=graph)return;
            if(result[@"error"] || !job.graphSource){
                sender.selectedSegment=graph.rawMeter?1:0;
                NSAlert *alert=[NSAlert new];
                alert.messageText=@"Could not switch graphs";
                alert.informativeText=result[@"error"]?:@"No samples available.";
                [alert beginSheetModalForWindow:self.window completionHandler:nil];
                return;
            }
            [graph replaceSeries:[job takeGraph] source:job.graphSource];
            self.window.subtitle=raw?@"Raw meter samples":@"CSV preview";
        });
    });
}
- (void)refreshMeter:(id)sender {
    if(self.job || self.catalogView || self.window.attachedSheet)return;
    if(self.devices && self.meters.count==1)[self openSingleMeter];
    else if(self.devices)[self scan];
    else [self run:@{@"kind":@"catalog",@"device":self.device} destination:nil];
}
- (void)storagePage:(id)sender { [self navigate:@"Browse Storage"]; }
- (void)exportItem:(NSMenuItem *)sender {
    if(self.job || self.catalogView || self.window.attachedSheet || self.devices || self.storage)return;
    [self transferRecording:NO raw:sender.tag==1];
}
- (void)rowGraph:(NSMenuItem *)sender {
    [self viewRecording:sender.tag?self.rawGraphButton:self.graphButton];
}
- (NSMenu *)recordingMenu:(BOOL)context {
    NSMenu *menu=[[NSMenu alloc] initWithTitle:@"Export"];
    NSArray *names=@[@"Export CSV…",@"Export Raw JSON…",@"View Graph",@"Raw Graph"];
    NSArray *symbols=@[@"tablecells",@"curlybraces",@"chart.xyaxis.line",@"waveform"];
    for(NSNumber *index in (context?@[@2,@3,@0,@1]:@[@0,@1])){
        NSInteger k=index.integerValue;
        if(k==0 && context)[menu addItem:NSMenuItem.separatorItem];
        NSMenuItem *item=[menu addItemWithTitle:names[k] action:k>1?@selector(rowGraph:):@selector(exportItem:) keyEquivalent:@""];
        item.target=self;item.tag=k%2;item.image=symbol(symbols[k],14);
    }
    return menu;
}
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
    NSMutableArray *items=[NSMutableArray array];
    if(self.catalogView || self.storage || (!self.devices && self.meters.count>1))[items addObject:@"Back"];
    [items addObject:NSToolbarFlexibleSpaceItemIdentifier];
    [items addObject:@"Open CSV"];
    if(!self.catalogView){
        if(!self.storage)[items addObject:@"Refresh"];
        if(!self.devices && !self.storage){
            [items addObject:@"Storage"];
            if(self.rows.count)[items addObjectsFromArray:@[NSToolbarSpaceItemIdentifier,@"Export"]];
        }
    }
    return items;
}
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
    return [self toolbarDefaultItemIdentifiers:toolbar];
}
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)key willBeInsertedIntoToolbar:(BOOL)flag {
    NSDictionary *images=@{@"Back":@"chevron.left",@"Open CSV":@"folder",@"Refresh":@"arrow.clockwise",
                           @"Storage":@"internaldrive",@"Export":@"square.and.arrow.up"};
    if(!images[key])return nil;
    NSToolbarItem *item;
    if([key isEqual:@"Export"]){
        NSMenuToolbarItem *export=[[NSMenuToolbarItem alloc] initWithItemIdentifier:key];
        export.menu=[self recordingMenu:NO];
        item=export;
    }else{
        item=[[NSToolbarItem alloc] initWithItemIdentifier:key];
        item.navigational=[key isEqual:@"Back"];
        item.target=self;
        item.action=item.navigational?@selector(onClose:):[key isEqual:@"Refresh"]?@selector(refreshMeter:):
                    [key isEqual:@"Storage"]?@selector(storagePage:):@selector(openCSV:);
    }
    item.label=key;item.image=item.navigational?symbol(images[key],14):toolbarImage(images[key]);
    item.toolTip=item.navigational?(self.catalogView?@"Back":self.back):[key isEqual:@"Open CSV"]?@"Open CSV (⌘O)":key;
    return item;
}
- (BOOL)validateToolbarItem:(NSToolbarItem *)item {return !self.job && !self.window.attachedSheet;}
- (void)updateToolbar {
    self.window.toolbarStyle=NSWindowToolbarStyleUnifiedCompact;
    NSString *page=self.catalogView?@"Graph":self.devices?@"USB Meters":self.storage?@"Meter Storage":@"Recordings";
    if(!self.catalogView){
        self.window.title=self.devices && !self.rows.count?@"KM003C Recordings":page;self.window.subtitle=@"";
    }
    if([self.window.toolbar.identifier isEqual:page] &&
       [[self.window.toolbar.items valueForKey:@"itemIdentifier"] isEqual:[self toolbarDefaultItemIdentifiers:self.window.toolbar]])return;
    NSToolbar *toolbar=[[NSToolbar alloc] initWithIdentifier:page];
    toolbar.delegate=self;
    toolbar.displayMode=NSToolbarDisplayModeIconOnly;
    self.window.toolbar=toolbar;
    self.window.titlebarSeparatorStyle=NSTitlebarSeparatorStyleAutomatic;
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
    NSApp.mainMenu=main;
}
- (void)applicationDidFinishLaunching:(NSNotification *)notice {
    NSWindowStyleMask mask=NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable;
    self.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,892,638) styleMask:mask backing:NSBackingStoreBuffered defer:NO];
    self.window.title=@"KM003C Offline Recordings";
    self.window.contentMinSize=NSMakeSize(710,580);
    self.window.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    self.window.delegate=self;self.window.releasedWhenClosed=NO;
    self.window.backgroundColor=paper();
    [self.window center];
    [self.window setFrameUsingName:KMCatalogFrameName];
    self.meters=@[];self.devices=YES;
    [self render];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self watchUSB];
    [self scan];
}
- (void)addStartScreen:(NSView *)root top:(CGFloat)banner {
    BOOL ready=self.rows.count==1;
    NSView *stack=[NSView new];
    [root addSubview:stack];
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    NSLayoutConstraint *width=[stack.widthAnchor constraintEqualToAnchor:root.widthAnchor constant:-60];
    NSLayoutConstraint *height=[stack.heightAnchor constraintEqualToAnchor:root.heightAnchor constant:-74-banner];
    width.priority=height.priority=750;
    [NSLayoutConstraint activateConstraints:@[width,height,
        [stack.widthAnchor constraintLessThanOrEqualToConstant:920],
        [stack.heightAnchor constraintLessThanOrEqualToConstant:482],
        [stack.heightAnchor constraintGreaterThanOrEqualToConstant:375],
        [stack.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:root.centerYAnchor constant:banner/2]]];
    KMHomePanel *hero=[KMHomePanel new];hero.meterCard=YES;
    place(stack,hero,0,0,0,-130);
    kmIdentity(hero,NO,ready,ready?self.rows.firstObject:@"USB-C power meter");
    KMMeterArt *art=[KMMeterArt new];
    place(hero,art,-34,22,242,-109);
    place(hero,panel([kmSecondary() colorWithAlphaComponent:.35],0),34,-99,-34,1);
    NSString *instruction=ready?@"Couldn’t load recordings. Check the USB connection and try again.":
        @"Connect the meter’s HID/PC port to your Mac with a USB-C data cable.";
    NSTextField *hint=paragraph(instruction,kmMeterText());
    hint.font=[NSFont systemFontOfSize:16];
    hint.maximumNumberOfLines=2;
    hint.translatesAutoresizingMaskIntoConstraints=NO;
    [hero addSubview:hint];
    [NSLayoutConstraint activateConstraints:@[
        [hint.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:38],
        [hint.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor constant:-238],
        [hint.centerYAnchor constraintEqualToAnchor:hero.bottomAnchor constant:-50]]];
    KMPrimaryButton *connect=kmPrimaryButton(self.primaryTitle,self,@selector(onButton:));
    connect.handlesReturn=YES;
    self.primary=connect;
    place(hero,self.primary,-32,-30,186,40);
    KMHomePanel *open=[KMHomePanel new];
    place(stack,open,0,-1,0,106);
    place(open,glyph(@"folder",30,kmBlue()),30,33,44,40);
    place(open,text(@"Open a saved recording",18,NSFontWeightSemibold,ink()),91,25,-185,26);
    place(open,text(@"View a CSV without connecting a meter.",14,NSFontWeightRegular,muted()),91,55,-176,23);
    place(open,button(@"Open CSV…",self,@selector(openCSV:)),-30,33,134,40);
}
- (void)render {
    // A single connected meter needs a separate page only for a failed read.
    if(self.devices && self.meters.count==1 && !self.status.length && [self openSingleMeter])return;
    self.table.delegate=nil;self.table.dataSource=nil;
    self.table=nil;self.primary=nil;self.graphButton=nil;self.rawGraphButton=nil;
    if(self.devices) {
        self.rows=[self.meters valueForKey:@"label"];
        self.back=@"Quit";
        self.primaryTitle=self.rows.count>1?@"List Recordings":self.rows.count?@"Retry":@"Check Connection";
        self.data=@{@"status":self.status?:@"",@"devices":self.rows};
    } else {
        self.rows=[self.records valueForKey:@"name"];
        self.back=self.storage?@"Back":@"Back to Devices";
        self.primaryTitle=self.storage?(self.rows.count?@"Details":self.back):nil;
        self.data=@{@"status":self.storage?@"":(self.status?:@""),
            @"savedCSV":self.savedCSV?:@"",@"records":self.records,
            @"meter":self.device[@"label"]?:@"KM003C"};
    }
    BOOL list=self.devices?self.rows.count>1:self.rows.count>0;
    NSString *status=self.data[@"status"];
    BOOL success=[status hasPrefix:@"Saved "];
    CGFloat banner=status.length?(success?54:98):0;
    [self updateToolbar];
    NSView *root;
    if(list && !self.devices && !self.storage){
        self.window.styleMask|=NSWindowStyleMaskFullSizeContentView;
        NSScrollView *page=[[NSScrollView alloc] initWithFrame:self.window.contentView.bounds];
        page.borderType=NSNoBorder;page.drawsBackground=NO;
        page.hasVerticalScroller=YES;page.autohidesScrollers=YES;
        self.window.contentView=page;
        root=[[KMFlippedDocument alloc] initWithFrame:NSMakeRect(0,0,page.contentSize.width,640)];
        root.autoresizingMask=NSViewWidthSizable;
        page.documentView=root;
    }else{
        self.window.styleMask&=~NSWindowStyleMaskFullSizeContentView;
        root=[[NSView alloc] initWithFrame:self.window.contentView.bounds];
        self.window.contentView=root;
    }
    BOOL start=self.devices && !list;
    BOOL recordings=!self.devices && !self.storage;
    self.window.backgroundColor=(start||recordings)?kmPageColor():paper();
    CGFloat noticeY=start?14:recordings?144:78;
    if(start){
        [self addStartScreen:root top:banner];
    }else if(recordings){
        kmSummaryCard(root,self.data[@"meter"],self.storageTotals,self.records.count);
    }else{
        NSView *hero=[NSView new];
        place(root,hero,0,0,0,78);
        place(hero,glyph(@"circle.fill",9,NSColor.systemGreenColor),25,19,12,12);
        place(hero,text(@"KM003C connected",16,NSFontWeightSemibold,ink()),43,13,202,24);
        NSString *detail=self.devices?@"Multiple meters detected":self.data[@"meter"];
        NSTextField *identity=text(detail,13,NSFontWeightRegular,muted());
        identity.toolTip=detail;
        place(hero,identity,43,39,self.storage?194:-24,21);
        if(self.storage)kmStorageTotals(hero,self.storageTotals);
    }
    if(status.length) {
        NSColor *color=success?NSColor.systemGreenColor:NSColor.systemOrangeColor;
        NSView *notice=panel([color colorWithAlphaComponent:.10],13);
        place(root,notice,24,noticeY,-24,banner-10);
        place(notice,glyph(success?@"checkmark.circle.fill":@"exclamationmark.triangle.fill",16,color),12,12,22,22);
        NSTextField *message=paragraph(status,ink());
        message.toolTip=status;
        BOOL canView=success && [self.data[@"savedCSV"] length];
        place(notice,message,43,9,canView?-169:-12,-5);
        if(canView)place(notice,button(@"View Saved CSV",self,@selector(openLastCSV:)),-10,6,149,35);
    }
    if(!start)[self addButtons:root];
    CGFloat top=noticeY+10+banner;
    if(list)[self addList:root top:top];
    else if(!start){
        NSView *box=panel(card(),16);
        place(root,box,24,top,-24,-74);
        place(box,glyph(@"waveform",26,kmBlue()),22,23,34,34);
        place(box,text(@"No saved recordings",17,NSFontWeightSemibold,ink()),74,22,-22,24);
        place(box,paragraph(@"Finish a recording on the meter, then refresh the list.",muted()),74,53,-32,50);
    }
    if(!list)[self.window makeFirstResponder:start?nil:self.primary];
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
