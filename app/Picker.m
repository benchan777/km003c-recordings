#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
#include <string.h>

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

@interface PZPicker : NSObject <NSApplicationDelegate,NSWindowDelegate,NSTableViewDataSource,NSTableViewDelegate>
@property(nonatomic,strong) NSDictionary *request, *data, *info;
@property(nonatomic,strong) NSWindow *window, *sheet;
@property(nonatomic,strong) NSView *catalogView;
@property(nonatomic) NSSize catalogMinimum;
@property(nonatomic) NSRect catalogFrame;
@property(nonatomic) NSInteger loadTicket;
@property(nonatomic,strong) NSTableView *table;
@property(nonatomic,strong) NSButton *primary;
@property(nonatomic,strong) NSPopUpButton *format;
@property(nonatomic,copy) NSArray<NSString *> *rows, *actions;
@property(nonatomic,copy) NSString *back, *detailsText;
@property(nonatomic) BOOL devices,storage,finished;
@end

@implementation PZPicker
- (NSInteger)selection {
    if(self.table) return self.table.selectedRow;
    return self.rows.count?0:-1;
}
- (void)emitAction:(NSString *)action {
    if(self.finished) return;
    self.finished=YES;
    NSMutableDictionary *response=[@{@"action":action,@"index":@(self.selection)} mutableCopy];
    if(self.format) response[@"format"]=@(self.format.indexOfSelectedItem);
    NSData *json=[NSJSONSerialization dataWithJSONObject:response options:0 error:NULL];
    fwrite(json.bytes,1,json.length,stdout);
    fputc('\n',stdout);fflush(stdout);
}
- (void)finish:(NSString *)action {
    [self emitAction:action];
    [self.window orderOut:nil];
    [NSApp stop:nil];
}
- (void)closeSheet:(id)sender {
    if(self.window.attachedSheet) [self.window endSheet:self.window.attachedSheet];
}
- (void)onClose:(id)sender {
    if(self.window.attachedSheet) {
        if([self.window.attachedSheet isKindOfClass:NSOpenPanel.class])
            [(NSOpenPanel *)self.window.attachedSheet cancel:nil];
        else [self closeSheet:nil];
    } else if(self.catalogView){
        self.loadTicket++;
        self.window.contentMinSize=self.catalogMinimum;
        self.window.contentView=self.catalogView;
        self.catalogView=nil;
        self.window.acceptsMouseMovedEvents=NO;
        self.window.title=@"KM003C Offline Recordings";
        if(!(self.window.styleMask & NSWindowStyleMaskFullScreen))
            [self.window setFrame:self.catalogFrame display:YES];
        [self.window makeFirstResponder:self.table?:self.primary];
    } else [self finish:self.back];
}
- (void)displayGraph:(KMGraph)g name:(NSString *)name {
    if(!self.catalogView){
        self.catalogMinimum=self.window.contentMinSize;
        self.catalogFrame=self.window.frame;
        self.catalogView=self.window.contentView;
    }
    KMGraphView *graph=[[KMGraphView alloc] initWithGraph:g title:name owner:self];
    self.window.contentView=graph;
    self.window.contentMinSize=NSMakeSize(710,580);
    self.window.title=[@"CSV Graph — " stringByAppendingString:name];
    if(!(self.window.styleMask & NSWindowStyleMaskFullScreen)){
        NSRect frame=self.window.frame;
        NSRect screen=self.window.screen.visibleFrame;
        NSRect enlarged=[self.window frameRectForContentRect:NSMakeRect(0,0,900,638)];
        CGFloat h=MIN(NSHeight(screen),MAX(NSHeight(frame),NSHeight(enlarged)));
        CGFloat w=MIN(NSWidth(screen),MAX(NSWidth(frame),NSWidth(enlarged)));
        NSRect target=NSMakeRect(NSMidX(frame)-w/2,NSMidY(frame)-h/2,w,h);
        target.origin.x=kmClamp(target.origin.x,NSMinX(screen),NSMaxX(screen)-w);
        target.origin.y=kmClamp(target.origin.y,NSMinY(screen),NSMaxY(screen)-h);
        [self.window setFrame:target display:YES];
    }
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
                }else [self displayGraph:owned name:url.lastPathComponent];
            });
        }
    });
}
- (void)openCSV:(id)sender {
    if(self.window.attachedSheet)return;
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
    [self emitAction:@"Quit"]; return NSTerminateNow;
}
- (void)onButton:(NSButton *)sender {
    NSInteger i=sender.tag;
    if(i<0 || i>=(NSInteger)self.actions.count) return;
    if(self.storage && i==0 && self.selection>=0 && self.data[@"records"]) {
        [self showDetails:self.data[@"records"][self.selection]];
        return;
    }
    [self finish:self.actions[i]];
}
- (void)onDoubleClick:(id)sender {
    if(self.table.clickedRow>=0 && self.primary.enabled) [self onButton:self.primary];
}
- (void)copyDetails:(NSButton *)sender {
    NSPasteboard *pasteboard=NSPasteboard.generalPasteboard;
    [pasteboard clearContents];
    if([pasteboard setString:self.detailsText forType:NSPasteboardTypeString]) sender.title=@"Copied";
}
- (void)showSheet:(NSString *)title subtitle:(NSString *)subtitle rows:(NSArray *)values note:(NSString *)note {
    if(self.window.attachedSheet) return;
    CGFloat bottom=106+values.count*31;
    NSWindow *sheet=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,486,bottom+132)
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
    place(root,box,24,87,-24,values.count*31+16);
    NSMutableString *copy=[NSMutableString stringWithFormat:@"%@\n%@",title,subtitle];
    int i=0;
    for(NSArray *pair in values) {
        place(box,text(pair[0],13,NSFontWeightRegular,muted()),16,15+31*i,140,20);
        NSTextField *v=text(pair[1],13,NSFontWeightMedium,ink());
        v.alignment=NSTextAlignmentRight;
        place(box,v,153,15+31*i,-16,20);
        [copy appendFormat:@"\n%@  %@",pair[0],pair[1]];
        i++;
    }
    self.detailsText=copy;
    place(root,paragraph(note,muted()),26,bottom+12,-26,54);
    NSButton *copyButton=button(@"Copy Details",self,@selector(copyDetails:));
    place(root,copyButton,22,-20,132,34);
    NSButton *done=button(@"Done",self,@selector(closeSheet:));
    done.keyEquivalent=@"\r"; done.bezelColor=rgb(0x007568);
    place(root,done,-22,-20,102,34);
    NSButton *esc=[NSButton buttonWithTitle:@"" target:self action:@selector(closeSheet:)];
    esc.keyEquivalent=@"\033";esc.bordered=NO;[root addSubview:esc];
    [self.window beginSheet:sheet completionHandler:^(NSModalResponse response) {
        self.sheet=nil; self.detailsText=nil;
    }];
}
- (void)about:(id)sender {
    NSString *name=self.info[@"CFBundleDisplayName"]?:@"KM003C Offline Recordings";
    NSString *version=self.info[@"CFBundleShortVersionString"]?:@"—";
    NSString *build=self.info[@"CFBundleVersion"]?:@"—";
    NSOperatingSystemVersion os=NSProcessInfo.processInfo.operatingSystemVersion;
    NSString *system=[NSString stringWithFormat:@"macOS %ld.%ld.%ld",(long)os.majorVersion,(long)os.minorVersion,(long)os.patchVersion];
    [self showSheet:name subtitle:[NSString stringWithFormat:@"Version %@   ·   Build %@",version,build]
        rows:@[@[@"System",system],@[@"Compatibility",@"Apple Silicon and Intel"],
               @[@"USB library",self.info[@"KMUSBVersion"]?:@"km003c-rs"],
               @[@"Export formats",@"Compatible CSV and raw JSON"]]
        note:@"Reads saved recordings locally without changing the meter. Independent software using km003c-rs by Danila Gornushko. Unaffiliated with ChargerLAB or POWER-Z."];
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
    self.primary.enabled=self.selection>=0;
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
    place(root,text(self.devices?@"Choose a meter":(self.storage?@"Read-only catalog":@"Saved on this meter"),
                    16,NSFontWeightSemibold,ink()),26,y,-180,23);
    NSTextField *total=text(count,13,NSFontWeightMedium,muted());
    total.alignment=NSTextAlignmentRight;
    place(root,total,-26,y+2,152,20);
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
        [self addColumn:@"name" title:@"Recording" width:230];
        [self addColumn:@"readings" title:@"Readings" width:122];
        [self addColumn:@"interval" title:@"Interval" width:100];
        [self addColumn:@"duration" title:@"Duration" width:145];
    }
    scroll.documentView=self.table;
    self.table.dataSource=self;self.table.delegate=self;
    [root layoutSubtreeIfNeeded];
    [self.table sizeToFit];
    [self.table reloadData];
    NSInteger item=MAX(0,MIN([self.request[@"initial"] integerValue],(NSInteger)self.rows.count-1));
    [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:item] byExtendingSelection:NO];
    [self.table scrollRowToVisible:item];
    [self.window makeFirstResponder:self.table];
}
- (void)addButtons:(NSView *)root {
    CGFloat left=22;
    for(NSInteger i=(NSInteger)self.actions.count-1;i>0;i--) {
        NSButton *b=button(self.actions[i],self,@selector(onButton:));
        b.tag=i;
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
        self.format.toolTip=@"Compatible CSV uses the interval saved with the recording.";
        place(root,self.format,-right-30,-20,168,36);
    }
}
- (void)applicationWillFinishLaunching:(NSNotification *)notice {
    NSString *resources=[self.request[@"icon"] stringByDeletingLastPathComponent];
    NSString *path=[[resources stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Info.plist"];
    self.info=[NSDictionary dictionaryWithContentsOfURL:[NSURL fileURLWithPath:path] error:NULL]?:NSBundle.mainBundle.infoDictionary;
    NSImage *icon=[[NSImage alloc] initWithContentsOfFile:self.request[@"icon"]];
    if(icon) NSApp.applicationIconImage=icon;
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
    self.data=self.request[@"presentation"];
    self.rows=self.request[@"rows"];self.actions=self.request[@"buttons"];self.back=self.request[@"back"];
    self.devices=[self.request[@"heading"] isEqual:@"Power-Z Meters"];
    self.storage=[self.request[@"heading"] isEqual:@"Meter Storage"];
    BOOL list=self.devices?self.rows.count>1:self.rows.count>0;
    BOOL connected=!self.devices||self.rows.count>0;
    NSString *status=self.data[@"status"];
    BOOL success=[status hasPrefix:@"Saved "];
    CGFloat banner=status.length?(success?58:98):0;
    CGFloat height=(list?568:396)+banner;
    NSWindowStyleMask mask=NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable;
    self.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,764,height) styleMask:mask backing:NSBackingStoreBuffered defer:NO];
    self.window.title=@"KM003C Offline Recordings";
    self.window.titlebarAppearsTransparent=YES;self.window.titleVisibility=NSWindowTitleHidden;
    self.window.contentMinSize=NSMakeSize(710,(list?460:388)+banner);
    self.window.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    self.window.delegate=self;self.window.releasedWhenClosed=NO;
    self.window.backgroundColor=paper();
    [self.window center];
    if(list && !self.devices) [self.window setFrameAutosaveName:@"PZ.Recordings.15"];
    NSView *root=self.window.contentView;
    place(root,text(@"POWER-Z",11,NSFontWeightBold,accent()),26,3,200,16);
    NSString *title=self.devices?@"USB meters":(self.storage?@"Meter storage":@"Recordings");
    place(root,text(title,27,NSFontWeightBold,ink()),25,20,-285,36);
    NSButton *open=button(@" Open CSV…",self,@selector(openCSV:));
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
    place(hero,text(detail,14,NSFontWeightRegular,rgb(0xc3dcd8)),22,77,-178,21);
    place(hero,[[PZMeter alloc] initWithFrame:NSZeroRect],-22,4,136,106);
    if(status.length) {
        NSColor *color=success?accent():tone(0x963623,0xffbaa6);
        NSView *notice=panel(success?tone(0xd8f4ea,0x163f37):tone(0xffe6dd,0x482922),12);
        place(root,notice,24,194,-24,banner-10);
        place(notice,glyph(success?@"checkmark.circle.fill":@"exclamationmark.triangle.fill",16,color),12,12,22,22);
        NSTextField *message=paragraph(status,color);
        message.toolTip=status;
        BOOL canView=success && [self.data[@"savedCSV"] length];
        place(notice,message,43,9,canView?-144:-12,-5);
        if(canView)place(notice,button(@"View Graph",self,@selector(openLastCSV:)),-10,6,123,35);
    }
    [self addButtons:root];
    if(list) [self addList:root top:203+banner];
    else {
        NSView *box=panel(card(),16);
        place(root,box,24,199+banner,-24,-74);
        NSString *headline=!connected?@"Connect your meter":(self.devices?@"Ready to read":@"No saved recordings");
        NSString *body=!connected?@"Connect the HID/PC port to your Mac with a USB data cable, then choose Refresh.":
            (self.devices?@"Choose List Recordings to see the sessions saved on this meter. Your data stays on your Mac.":
             @"Finish a recording on the meter, then go back to the device list and open it again.");
        place(box,glyph(!connected?@"cable.connector":@"waveform",26,accent()),22,23,34,34);
        place(box,text(headline,17,NSFontWeightSemibold,ink()),74,22,-22,24);
        place(box,paragraph(body,muted()),74,53,-32,50);
    }
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}
@end

int main(int argc,const char *argv[]){
    @autoreleasepool {
        if(argc!=2) return 2;
        NSString *path=[[NSFileManager defaultManager] stringWithFileSystemRepresentation:argv[1] length:strlen(argv[1])];
        NSData *data=[NSData dataWithContentsOfFile:path];
        if(!data||data.length>8*1024*1024) return 2;
        id request=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if(![request isKindOfClass:[NSDictionary class]]) return 2;
        for(NSString *k in @[@"heading",@"detail",@"label",@"back",@"icon"])
            if(![request[k] isKindOfClass:[NSString class]]) return 2;
        for(NSString *k in @[@"rows",@"buttons"]){
            if(![request[k] isKindOfClass:[NSArray class]]) return 2;
            for(id v in request[k]) if(![v isKindOfClass:[NSString class]])return 2;
        }
        if([request[@"buttons"] count]<1||[request[@"buttons"] count]>4||[request[@"rows"] count]>10000)return 2;
        if(![request[@"initial"] isKindOfClass:[NSNumber class]])return 2;
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        PZPicker *controller=[[PZPicker alloc] init];
        controller.request=request;
        NSApp.delegate=controller;
        [NSApp run];
        [controller emitAction:request[@"back"]];
        return 0;
    }
}
