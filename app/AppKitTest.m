// Run on an Apple Silicon Mac with a window server. No meter or private data.
#define main kmApplicationMain
#import "Picker.m"
#undef main
#include <assert.h>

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
        PZPicker *picker=[PZPicker new];
        [picker applicationWillFinishLaunching:[NSNotification notificationWithName:NSApplicationWillFinishLaunchingNotification object:NSApp]];
        picker.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,892,638)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        picker.window.releasedWhenClosed=NO;
        picker.devices=YES;picker.meters=@[];
        [picker render];
        [picker.window makeKeyAndOrderFront:nil];
        picker.devices=NO;
        picker.device=@{@"label":@"Demo"};
        picker.records=@[@{@"name":@"Demo.d",@"interval":@"1 s",@"duration":@"7s",@"readings":@"8",@"size":@"128 bytes"}];
        picker.storageTotals=@{@"size":@"128 bytes",@"readings":@"8",@"recordings":@"1"};
        [picker render];
        [picker.window display];
        assert(picker.table.numberOfRows==1 && picker.table.menu.numberOfItems==5);
        assert([[picker.window.toolbar.items valueForKey:@"itemIdentifier"] containsObject:@"Export"]);
        snapshot(picker.window,@"Recordings.png");
        assert(NSContainsRect(picker.table.visibleRect,NSInsetRect([picker.table rectOfRow:0],5,2)));
        NSMutableArray *many=[NSMutableArray array];
        for(int i=0;i<44;i++){
            NSMutableDictionary *record=[picker.records.firstObject mutableCopy];
            record[@"name"]=[NSString stringWithFormat:@"Demo%02d.d",i];
            [many addObject:record];
        }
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
        [picker displayGraph:[job takeGraph] name:@"Demo.d" sourceData:job.graphSource original:log];
        KMGraphView *view=picker.activeGraph;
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
            view.mode.selectedSegment=i;[picker compareGraph:view.mode];waitForGraph(picker);
            assert(view.rawMeter==i && view.sourceData.length);
            [picker.window setContentSize:NSMakeSize(i?1150:710,580)];
            [picker.window display];
            NSRect frame=[view convertRect:view.bounds toView:nil];
            NSLog(@"Graph %@, content layout %@",NSStringFromRect(frame),NSStringFromRect(picker.window.contentLayoutRect));
            assert(NSMaxY(frame)<=NSMaxY(picker.window.contentLayoutRect)+1 && frame.size.height>400);
        }
        snapshot(picker.window,@"Graph.png");
        [view editLimits:nil];[view endLimits:nil];
        [picker onClose:nil];assert(!picker.catalogView && picker.table.window==picker.window);
        assert(!picker.activeGraph && !picker.window.titlebarAppearsTransparent);
        assert(picker.window.toolbarStyle==NSWindowToolbarStyleUnifiedCompact);
        picker.job=[KMJob new];
        [picker beginProgress:@"Demo.csv" graph:NO];
        [picker.job stage:@"Downloading over USB" done:4 total:8];
        [picker refreshProgress];
        [picker.timer invalidate];
        [picker.window endSheet:picker.progressSheet];
        NSLog(@"Native AppKit navigation and meter graph comparison passed");
    }
    return 0;
}
