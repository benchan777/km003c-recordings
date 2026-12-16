// Run on an Apple Silicon Mac with a window server. No meter or private data.
#define KM_GRAPH_TEST 1
static int kmOverviewBuilds;
#define main kmApplicationMain
#import "Picker.m"
#undef main
#include <assert.h>

@interface KMTestPicker:PZPicker
@property(nonatomic,strong) NSDictionary *captured;
@end
@implementation KMTestPicker
- (void)run:(NSDictionary *)request destination:(NSURL *)file {self.captured=request;}
@end

static void waitForGraph(PZPicker *picker) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(picker.job && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
    assert(!picker.job && !picker.window.attachedSheet);
}

static void snapshot(NSWindow *window, NSString *page) {
    NSString *folder=NSProcessInfo.processInfo.environment[@"KM_TEST_OUTPUT"];
    if(!folder)return;
    NSView *view=[page containsString:@"Content"]?window.contentView:window.contentView.superview;
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.25]];
    [window display];
    NSBitmapImageRep *image=[view bitmapImageRepForCachingDisplayInRect:view.bounds];
    NSGraphicsContext *context=[NSGraphicsContext graphicsContextWithBitmapImageRep:image];
    [NSGraphicsContext saveGraphicsState];[NSGraphicsContext setCurrentContext:context];
    [[NSColor colorWithSRGBRed:.075 green:.075 blue:.075 alpha:1] setFill];NSRectFill(view.bounds);
    [NSGraphicsContext restoreGraphicsState];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
    NSData *png=[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    assert([png writeToFile:[folder stringByAppendingPathComponent:page] atomically:YES]);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        NSRect small=NSMakeRect(-1200,45,1050,720);
        assert(NSEqualRects(kmFitFrame(NSMakeRect(-1600,-10,1280,820),small,NSMakeSize(710,580)),small));
        [NSUserDefaults.standardUserDefaults removeObjectForKey:KMGraphSizeKey];
        KMTestPicker *picker=[KMTestPicker new];
        [picker applicationWillFinishLaunching:[NSNotification notificationWithName:NSApplicationWillFinishLaunchingNotification object:NSApp]];
        picker.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,892,638)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        picker.window.releasedWhenClosed=NO;
        picker.window.contentMinSize=NSMakeSize(710,580);
        [picker.window center];
        picker.devices=YES;picker.meters=@[];
        [picker render];
        [picker.window makeKeyAndOrderFront:nil];
        assert([picker.primary.title isEqual:@"Check Connection"]);
        assert(!picker.primary.keyEquivalent.length);
        NSEvent *enter=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:picker.window.windowNumber context:nil
            characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
        assert([picker.window.contentView performKeyEquivalent:enter]);
        assert([picker.captured[@"kind"] isEqual:@"devices"]);
        NSAppearance *dark=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        NSAppearance *light=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
        picker.window.appearance=dark;
        snapshot(picker.window,@"HomeDark.png");
        picker.window.appearance=light;
        snapshot(picker.window,@"HomeLight.png");
        NSRect normal=picker.window.frame;
        [picker.window setContentSize:NSMakeSize(710,580)];
        picker.status=@"USB read failed. Check the data cable and try again.";
        [picker render];
        snapshot(picker.window,@"HomeSmall.png");
        picker.status=nil;
        [picker.window setFrame:normal display:YES];
        picker.meters=@[@{@"label":@"Demo"}];
        [picker render];
        assert([picker.captured[@"kind"] isEqual:@"catalog"]);
        picker.status=@"USB read failed.";
        [picker render];
        assert([picker.primary.title isEqual:@"Retry"]);
        assert(picker.window.firstResponder!=picker.primary);
        picker.status=nil;
        picker.devices=NO;
        picker.device=picker.meters.firstObject;
        picker.records=@[@{@"name":@"Demo.d",@"interval":@"1 s",@"duration":@"7s",@"readings":@"8",@"size":@"128 bytes"}];
        picker.storageTotals=@{@"size":@"128 bytes",@"readings":@"8",@"recordings":@"1"};
        [picker render];
        [picker.window display];
        assert(picker.table.numberOfRows==1 && picker.table.menu.numberOfItems==5);
        assert([[picker.window.toolbar.items valueForKey:@"itemIdentifier"] containsObject:@"Export"]);
        for(NSToolbarItem *item in picker.window.toolbar.items){
            if(![@[@"Open CSV",@"Refresh",@"Storage",@"Export"] containsObject:item.itemIdentifier])continue;
            assert(item.image.isTemplate && NSEqualSizes(item.image.size,NSMakeSize(20,20)));
            assert(item.image.TIFFRepresentation.length>0);
        }
        assert(![[picker.window.toolbar.items valueForKey:@"itemIdentifier"] containsObject:@"Back"]);
        picker.meters=@[picker.device,@{@"label":@"Second"}];
        [picker updateToolbar];
        assert([[picker.window.toolbar.items valueForKey:@"itemIdentifier"] containsObject:@"Back"]);
        picker.meters=@[picker.device];
        [picker updateToolbar];
        snapshot(picker.window,@"Recordings.png");
        assert(NSContainsRect(picker.table.visibleRect,NSInsetRect([picker.table rectOfRow:0],5,2)));
        picker.device=@{@"label":@"Serial 000123"};
        picker.window.appearance=dark;
        picker.meters=@[picker.device];
        [picker.window setContentSize:NSMakeSize(770,580)];
        NSMutableArray *entries=[NSMutableArray array],*records=[NSMutableArray array];
        NSArray *counts=@[@"6",@"7,681",@"545",@"4,376",@"1,126",@"4,132",@"1,614"];
        NSArray *times=@[@"5s",@"2h 8m 0s",@"9m 4s",@"1h 12m 55s",@"18m 45s",@"1h 8m 51s",@"13m 26s"];
        for(int i=1;i<=7;i++){
            NSString *name=[NSString stringWithFormat:@"A%02d.d",i];
            [entries addObject:@{@"filename":name,@"interval_ms":i==7?@500:@1000}];
            [records addObject:@{@"name":name,@"readings":counts[i-1],@"interval":i==7?@"0.5 s":@"1 s",@"duration":times[i-1]}];
        }
        [picker acceptCatalog:@{@"entries":entries,@"records":records,@"summary":@{@"recordings":@"7",@"size":@"311.68 KB",@"readings":@"19,480"}}];
        [picker render];
        snapshot(picker.window,@"MacList.png");snapshot(picker.window,@"MacListContent.png");
        NSMutableString *csv=[NSMutableString stringWithString:@"Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\n"];
        double wh=0,ah=0;
        for(int i=0;i<1614;i++){
            double t=i/1613.,v=14.84+.09*t+.006*sin(i*.088);
            double a=(i<22?.55:2.76-.15*t-1.95*(1-exp(-4.1*fmax(0,t-.38))))+.023*sin(.077*i)+.009*sin(2.3*i);
            if(i>0){wh+=v*a/7200;ah+=a/7200;}
            [csv appendFormat:@"%.3f,%.3f,%.4f,%.4f,%.6f,%.6f,%d\n",v,a,v*a,v/a,wh,ah,i*500];
        }
        KMGraph g={0};int line;
        assert(kmRead(&g,csv.UTF8String,strlen(csv.UTF8String),&line));g.selected=936;
        [NSUserDefaults.standardUserDefaults setInteger:20 forKey:@"KMGraphVisible"];
        [picker displayGraph:g name:@"A07.d" sourceData:[NSData data] original:nil];
        snapshot(picker.window,@"MacGraph.png");snapshot(picker.window,@"MacGraphContent.png");
    }
    return 0;
}
