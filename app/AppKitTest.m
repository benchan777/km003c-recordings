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

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        PZPicker *picker=[PZPicker new];
        [picker applicationWillFinishLaunching:nil];
        picker.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,892,638)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        picker.window.toolbarStyle=NSWindowToolbarStyleUnified;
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
        [picker storagePage:nil];[picker.window display];assert(picker.storage);
        [picker onClose:nil];assert(!picker.storage);
        NSMutableArray *samples=[NSMutableArray array];
        for(int i=0;i<8;i++)
            [samples addObject:@{@"index":@(i),@"voltage_uv":@12000000,@"current_ua":@(-1000000),
                                 @"energy_uwh":@(-3333*(i%4)),@"charge_uah":@(-278*(i%4))}];
        NSDictionary *data=@{@"metadata":@{@"filename":@"Demo.d",@"interval_ms":@1000,@"sample_count":@8},@"samples":samples};
        NSString *log=[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:data options:0 error:NULL] encoding:NSUTF8StringEncoding];
        KMJob *job=[KMJob new];
        NSDictionary *result=[job execute:@{@"kind":@"compareGraph",@"rawLog":log,@"rawGraph":@YES}];
        NSLog(@"Demo graph %@",result);
        assert(job.graphSource && !result[@"error"]);
        [picker displayGraph:[job takeGraph] name:@"Demo.d" sourceData:job.graphSource original:log];
        KMGraphView *view=(KMGraphView *)picker.window.contentView;
        [picker.window display];assert(view.rawMeter);
        [view zoomIn:nil];
        for(int i=0;i<2;i++){
            view.mode.selectedSegment=i;[picker compareGraph:view.mode];waitForGraph(picker);
            assert(view.rawMeter==i && view.sourceData.length);
            [picker.window setContentSize:NSMakeSize(i?1150:710,580)];
            [picker.window display];
        }
        [view editLimits:nil];[view endLimits:nil];
        [picker onClose:nil];assert(!picker.catalogView && picker.table.window==picker.window);
        NSLog(@"Native AppKit navigation and meter graph comparison passed");
    }
    return 0;
}
