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
    NSView *view=window.contentView;
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.25]];
    [window display];
    NSBitmapImageRep *image=[view bitmapImageRepForCachingDisplayInRect:view.bounds];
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
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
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
        NSMutableArray *entries=[NSMutableArray array],*records=[NSMutableArray array];
        for(int i=1;i<=7;i++){
            NSString *name=[NSString stringWithFormat:@"A%02d.d",i];
            [entries addObject:@{@"filename":name,@"interval_ms":@1000}];
            [records addObject:@{@"name":name,@"readings":@"1,200",@"interval":@"1 s",@"duration":@"19m 59s",@"size":@"19.2 KB"}];
        }
        [picker acceptCatalog:@{@"entries":entries,@"records":records,@"summary":@{@"recordings":@"7",@"size":@"134.4 KB",@"readings":@"8,400"}}];
        [picker render];
        assert([picker.rows.firstObject isEqual:@"A07.d"]);
        [picker viewRecording:picker.graphButton];
        assert([picker.captured[@"index"] intValue]==6 && [picker.captured[@"item"][@"filename"] isEqual:@"A07.d"]);
        snapshot(picker.window,@"ListLight.png");
        picker.window.appearance=dark;
        snapshot(picker.window,@"ListDark.png");
        [picker.table selectRowIndexes:[NSIndexSet indexSetWithIndex:6] byExtendingSelection:NO];
        [picker viewRecording:picker.rawGraphButton];
        assert([picker.captured[@"index"] intValue]==0 && [picker.captured[@"rawGraph"] boolValue]);
        [picker.window setContentSize:NSMakeSize(710,580)];
        snapshot(picker.window,@"ListSmall.png");
        [picker.window setFrame:normal display:YES];
        picker.window.appearance=nil;
        NSMutableArray *many=[NSMutableArray array];
        for(int i=0;i<44;i++){
            NSMutableDictionary *record=[picker.records.firstObject mutableCopy];
            record[@"name"]=[NSString stringWithFormat:@"Demo%02d.d",i];
            [many addObject:record];
        }
        [picker.window setContentSize:NSMakeSize(804,844)];
        picker.records=[many subarrayWithRange:NSMakeRange(0,11)];
        picker.storageTotals=@{@"size":@"211.2 KB",@"readings":@"13,200",@"recordings":@"11"};
        picker.initial=0;
        [picker render];[picker.window display];
        NSScrollView *eleven=(NSScrollView *)picker.window.contentView;
        // The CI display can be shorter than the complete list. Check
        // that the last row is fully reachable by scrolling the outer page.
        NSLog(@"Display %@, document %@, viewport %@",NSStringFromRect(picker.window.screen.visibleFrame),
              NSStringFromRect(eleven.documentView.frame),NSStringFromRect(eleven.documentVisibleRect));
        if(NSHeight(picker.window.screen.visibleFrame)<740)
            [eleven.documentView scrollPoint:NSMakePoint(0,NSHeight(eleven.documentView.bounds))];
        snapshot(picker.window,@"ListEleven.png");
        NSLog(@"Eleven rows: frame %@ last %@ visible %@",NSStringFromRect(picker.window.frame),
              NSStringFromRect([picker.table rectOfRow:10]),NSStringFromRect(picker.table.visibleRect));
        assert(NSHeight(picker.window.frame)<800);
        assert(NSContainsRect(picker.table.visibleRect,NSInsetRect([picker.table rectOfRow:10],5,2)));
        [picker.window setFrame:normal display:YES];
        picker.records=many;picker.initial=43;
        [picker render];[picker.window display];
        NSScrollView *page=(NSScrollView *)picker.window.contentView;
        assert(page.documentVisibleRect.origin.y>0);
        assert(NSHeight(picker.table.enclosingScrollView.contentView.bounds)>=NSMaxY([picker.table rectOfRow:43]));
        snapshot(picker.window,@"Many.png");
        NSRect last=[picker.table rectOfRow:43];
        NSLog(@"Visible %@, last %@",NSStringFromRect(picker.table.visibleRect),NSStringFromRect(last));
        assert(NSContainsRect(picker.table.visibleRect,NSInsetRect(last,5,2)));
        [picker storagePage:nil];[picker.window display];assert(picker.storage);
        [picker onClose:nil];assert(!picker.storage);
        NSMutableArray *samples=[NSMutableArray array];
        for(int i=0;i<8;i++)
            [samples addObject:@{@"index":@(i),@"voltage_uv":@12000000,@"current_ua":@(-1000000),
                                 @"energy_uwh":@((i>=2 && i<=4)?0:-10000-i),@"charge_uah":@(-278*(i%4))}];
        NSDictionary *data=@{@"metadata":@{@"filename":@"Demo.d",@"interval_ms":@1000,@"sample_count":@8},@"samples":samples};
        NSString *log=[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:data options:0 error:NULL] encoding:NSUTF8StringEncoding];
        KMJob *job=[KMJob new];
        NSDictionary *result=[job execute:@{@"kind":@"compareGraph",@"rawLog":log,@"rawGraph":@YES}];
        NSLog(@"Demo graph %@",result);
        assert(job.graphSource && !result[@"error"]);
        NSWindow *original=picker.window;
        NSRect listFrame=original.frame;
        NSRect visible=original.screen.visibleFrame;
        [picker displayGraph:[job takeGraph] name:@"Demo.d" sourceData:job.graphSource original:log];
        KMGraphView *view=picker.activeGraph;
        NSLog(@"List %@, graph %@, screen %@",NSStringFromRect(listFrame),NSStringFromRect(original.frame),NSStringFromRect(visible));
        assert(original==picker.window && NSWidth(original.frame)==MIN(1280,NSWidth(visible)));
        assert(NSHeight(original.frame)==MIN(820,NSHeight(visible)));
        assert(picker.window.toolbarStyle==NSWindowToolbarStyleUnifiedCompact);
        if(@available(macOS 26.0,*)){
            assert([picker.window.contentView isKindOfClass:NSBackgroundExtensionView.class]);
            assert(picker.window.titlebarAppearsTransparent);
        }
        [picker.window display];assert(view.rawMeter);
        [view jumpReset:nil];
        NSButton *marker=[view valueForKey:@"jump"];
        assert([marker.title containsString:@"Uncertain Wh/Ah"]);
        [view zoomIn:nil];
        for(int i=0;i<2;i++){
            NSRect modeFrame=original.frame;
            view.mode.selectedSegment=i;[picker compareGraph:view.mode];waitForGraph(picker);
            assert(view.rawMeter==i && view.sourceData.length);
            assert(NSEqualRects(modeFrame,original.frame));
            [picker.window setContentSize:NSMakeSize(i?1150:710,580)];
            [picker.window display];
            NSRect frame=[view convertRect:view.bounds toView:nil];
            NSLog(@"Graph %@, content layout %@",NSStringFromRect(frame),NSStringFromRect(picker.window.contentLayoutRect));
            assert(NSMaxY(frame)<=NSMaxY(picker.window.contentLayoutRect)+1 && frame.size.height>400);
        }
        snapshot(picker.window,@"Graph.png");
        [view editLimits:nil];[view endLimits:nil];
        NSSize chosen=original.frame.size;
        [picker onClose:nil];assert(!picker.catalogView && picker.table.window==picker.window);
        assert(!picker.activeGraph && !picker.window.titlebarAppearsTransparent);
        assert(picker.window.toolbarStyle==NSWindowToolbarStyleUnifiedCompact);
        assert(NSEqualRects(original.frame,listFrame));
        assert(NSEqualSizes(NSSizeFromString([NSUserDefaults.standardUserDefaults stringForKey:KMGraphSizeKey]),chosen));
        KMGraph csv={0};int line=0;
        const char *fixture="Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\n5,1,5,5,0,0,0\n";
        assert(kmRead(&csv,fixture,strlen(fixture),&line));
        [picker displayGraph:csv name:@"Saved.csv" sourceData:nil original:nil];
        // A saved 1150-point viewer must fit even on the 1024-point CI screen.
        assert(NSWidth(original.frame)==MIN(NSWidth(visible),chosen.width));
        assert(NSHeight(original.frame)==MIN(NSHeight(visible),chosen.height));
        [original setContentSize:NSMakeSize(850,600)];
        NSSize custom=original.frame.size;
        [picker onClose:nil];
        assert(NSEqualRects(original.frame,listFrame));
        KMGraph reopened={0};
        assert(kmRead(&reopened,fixture,strlen(fixture),&line));
        [picker displayGraph:reopened name:@"Saved.csv" sourceData:nil original:nil];
        assert(NSEqualSizes(original.frame.size,custom));
        [picker onClose:nil];
        assert(NSEqualRects(original.frame,listFrame) && picker.window==original);
        [NSUserDefaults.standardUserDefaults removeObjectForKey:KMGraphSizeKey];
        [NSWindow removeFrameUsingName:KMCatalogFrameName];
        picker.job=[KMJob new];
        KMGraph large={0};
        assert(kmBeginRaw(&large,10000,1000));
        for(int i=0;i<large.count;i++)kmRawRow(&large,i,12000000+i%100,1500000,i,12*i);
        KMGraphView *bench=[[KMGraphView alloc] initWithGraph:large title:@"Drag" owner:picker sourceData:nil];
        [bench prepareChart];
        int built=kmOverviewBuilds;
        assert(built>0);
        NSMenuItem *choice=[NSMenuItem new];
        for(int i=0;i<=KMZero;i++){
            choice.tag=i;[bench chooseScale:choice];[bench prepareChart];
        }
        [bench toggleSmooth:nil];
        [bench zoomIn:nil];[bench prepareChart];
        double start=CFAbsoluteTimeGetCurrent();
        for(int i=0;i<120;i++)@autoreleasepool {
            [bench testPan:i/120.];
            [bench testPan:(i+.5)/120.];
        }
        assert(kmOverviewBuilds==built);
        NSLog(@"Navigator benchmark: 10000 samples, 240 pans, zero rebuilds, %.1f ms",1000*(CFAbsoluteTimeGetCurrent()-start));
        [picker beginProgress:@"Demo.csv" graph:NO];
        [picker.job stage:@"Downloading over USB" done:4 total:8];
        [picker refreshProgress];
        [picker.timer invalidate];
        [picker.window endSheet:picker.progressSheet];
        NSLog(@"Native AppKit navigation and meter graph comparison passed");
    }
    return 0;
}
