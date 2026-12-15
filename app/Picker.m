#import <AppKit/AppKit.h>
#include <stdio.h>
#include <string.h>

@interface PZPicker : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic, strong) NSDictionary *request;
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) NSTableView *table;
@property(nonatomic, strong) NSButton *primary;
@property(nonatomic, copy) NSArray<NSString *> *rows;
@property(nonatomic, copy) NSArray<NSString *> *actions;
@property(nonatomic, copy) NSString *back;
@property(nonatomic, assign) BOOL recordColumns;
@property(nonatomic, assign) BOOL finished;
@end

@implementation PZPicker

- (void)emitAction:(NSString *)action {
    if (self.finished) return;
    self.finished=YES;
    NSInteger index=self.table ? self.table.selectedRow : -1;
    NSData *encoded=[NSJSONSerialization dataWithJSONObject:@{@"action":action,@"index":@(index)}
                                                    options:0 error:NULL];
    fwrite(encoded.bytes,1,encoded.length,stdout);
    fputc('\n',stdout);
    fflush(stdout);
}

- (void)finish:(NSString *)action {
    [self emitAction:action];
    [self.window orderOut:nil];
    [NSApp stop:nil];
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    [self finish:self.back];
    return NO;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    [self emitAction:self.back];
    return NSTerminateNow;
}

- (void)onClose:(id)sender { [self finish:self.back]; }

- (void)onButton:(NSButton *)sender {
    NSInteger index=sender.tag;
    if (index>=0 && index<(NSInteger)self.actions.count) [self finish:self.actions[index]];
}

- (void)onDoubleClick:(id)sender {
    if (self.table.clickedRow>=0 && self.primary.enabled) [self finish:self.actions.firstObject];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)view {return self.rows.count;}

- (NSString *)valueForColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (row<0 || row>=(NSInteger)self.rows.count) return @"";
    NSString *item=self.rows[row];
    if (!self.recordColumns) return item;
    NSArray *parts=[item componentsSeparatedByString:@"  ·  "];
    if ([column.identifier isEqualToString:@"name"]) return parts.firstObject ?: item;
    if ([column.identifier isEqualToString:@"samples"] && parts.count>1) return parts[1];
    if ([column.identifier isEqualToString:@"interval"] && parts.count>2) return parts[2];
    return @"";
}

- (NSView *)tableView:(NSTableView *)view viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSTableCellView *cell=[view makeViewWithIdentifier:column.identifier owner:self];
    if (!cell) {
        cell=[[NSTableCellView alloc] initWithFrame:NSZeroRect];
        cell.identifier=column.identifier;
        NSTextField *text=[NSTextField labelWithString:@""];
        text.translatesAutoresizingMaskIntoConstraints=NO;
        text.lineBreakMode=NSLineBreakByTruncatingTail;
        text.font=[NSFont systemFontOfSize:13];
        [cell addSubview:text];
        cell.textField=text;
        [NSLayoutConstraint activateConstraints:@[
            [text.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:5],
            [text.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-5],
            [text.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor]
        ]];
    }
    cell.textField.stringValue=[self valueForColumn:column row:row];
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notice {
    if (self.primary && self.rows.count) self.primary.enabled=self.table.selectedRow>=0;
}

- (void)addColumn:(NSString *)ident title:(NSString *)title width:(CGFloat)width {
    NSTableColumn *column=[[NSTableColumn alloc] initWithIdentifier:ident];
    column.title=title;column.width=width;column.minWidth=78;
    column.resizingMask=NSTableColumnAutoresizingMask|NSTableColumnUserResizingMask;
    [self.table addTableColumn:column];
}

- (NSTextField *)label:(NSString *)value size:(CGFloat)size weight:(NSFontWeight)weight {
    NSTextField *field=[NSTextField labelWithString:value];
    field.font=[NSFont systemFontOfSize:size weight:weight];
    field.translatesAutoresizingMaskIntoConstraints=NO;
    return field;
}

- (void)applicationWillFinishLaunching:(NSNotification *)notice {
    NSMenu *menu=[[NSMenu alloc] init];
    NSMenuItem *appMenu=[[NSMenuItem alloc] init];
    [menu addItem:appMenu];
    NSMenu *actions=[[NSMenu alloc] initWithTitle:@"KM003C Offline Recordings"];
    [appMenu setSubmenu:actions];
    NSMenuItem *close=[[NSMenuItem alloc] initWithTitle:@"Close Window" action:@selector(onClose:) keyEquivalent:@"w"];
    close.target=self;[actions addItem:close];
    NSMenuItem *quit=[[NSMenuItem alloc] initWithTitle:@"Quit KM003C Offline Recordings" action:@selector(onClose:) keyEquivalent:@"q"];
    quit.target=self;[actions addItem:quit];
    NSApp.mainMenu=menu;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notice {
    NSString *heading=self.request[@"heading"];
    NSString *detail=self.request[@"detail"];
    NSString *label=self.request[@"label"];
    NSImage *icon=[[NSImage alloc]initWithContentsOfFile:self.request[@"icon"]];
    if(icon) NSApp.applicationIconImage=icon;
    self.rows=self.request[@"rows"];
    self.actions=self.request[@"buttons"];
    self.back=self.request[@"back"];
    self.recordColumns=[label isEqualToString:@"Recording"];
    NSWindowStyleMask mask=NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|
        NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable;
    self.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,660,450)
                                        styleMask:mask backing:NSBackingStoreBuffered defer:NO];
    self.window.title=@"KM003C Offline Recordings";
    self.window.minSize=NSMakeSize(520,375);
    self.window.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    self.window.delegate=self;
    self.window.releasedWhenClosed=NO;
    self.window.backgroundColor=[NSColor windowBackgroundColor];
    [self.window center];
    // Restore the user's window size on a later visit to the same screen.
    if(self.recordColumns) [self.window setFrameAutosaveName:@"PZ.Recordings"];
    NSView *root=self.window.contentView;
    NSTextField *brand=[self label:@"POWER-Z  /  KM003C" size:11 weight:NSFontWeightSemibold];
    brand.textColor=[NSColor secondaryLabelColor];
    NSTextField *title=[self label:heading size:25 weight:NSFontWeightSemibold];
    NSTextField *info=[NSTextField wrappingLabelWithString:detail];
    info.font=[NSFont systemFontOfSize:13];info.textColor=[NSColor secondaryLabelColor];
    info.translatesAutoresizingMaskIntoConstraints=NO;
    NSTextField *count=[self label:self.rows.count ?
        [NSString stringWithFormat:@"%lu %@",(unsigned long)self.rows.count,self.recordColumns?@"recordings":@"items"] :
        @"Nothing to select" size:12 weight:NSFontWeightMedium];
    count.textColor=[NSColor secondaryLabelColor];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.translatesAutoresizingMaskIntoConstraints=NO;
    scroll.hasVerticalScroller=YES;
    scroll.borderType=NSBezelBorder;
    self.table=[[NSTableView alloc] initWithFrame:NSZeroRect];
    self.table.dataSource=self;self.table.delegate=self;
    self.table.rowHeight=27;self.table.usesAlternatingRowBackgroundColors=YES;
    self.table.allowsMultipleSelection=NO;self.table.allowsEmptySelection=NO;
    self.table.columnAutoresizingStyle=NSTableViewUniformColumnAutoresizingStyle;
    self.table.target=self;self.table.doubleAction=@selector(onDoubleClick:);
    self.table.headerView=[[NSTableHeaderView alloc] initWithFrame:NSZeroRect];
    [self addColumn:@"name" title:label.length?label:@"Selection" width:self.recordColumns?285:597];
    if(self.recordColumns) {
        [self addColumn:@"samples" title:@"Readings" width:137];
        [self addColumn:@"interval" title:@"Interval" width:126];
    }
    scroll.documentView=self.table;

    NSStackView *secondary=[[NSStackView alloc]initWithFrame:NSZeroRect];
    secondary.orientation=NSUserInterfaceLayoutOrientationHorizontal;
    secondary.spacing=8;secondary.translatesAutoresizingMaskIntoConstraints=NO;
    for(NSUInteger i=1;i<self.actions.count;i++){
        NSButton *b=[NSButton buttonWithTitle:self.actions[i] target:self action:@selector(onButton:)];
        b.tag=(NSInteger)i;
        if([self.actions[i] isEqualToString:self.back]) b.keyEquivalent=@"\033";
        [secondary addArrangedSubview:b];
    }
    self.primary=[NSButton buttonWithTitle:self.actions.firstObject target:self action:@selector(onButton:)];
    self.primary.tag=0;self.primary.keyEquivalent=@"\r";
    self.primary.translatesAutoresizingMaskIntoConstraints=NO;
    for(NSView *v in @[brand,title,info,scroll,count,secondary,self.primary]) [root addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [brand.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:23],
        [brand.topAnchor constraintEqualToAnchor:root.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [title.topAnchor constraintEqualToAnchor:brand.bottomAnchor constant:5],
        [info.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [info.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-23],
        [info.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:7],
        [scroll.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:info.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:info.bottomAnchor constant:15],
        [scroll.bottomAnchor constraintEqualToAnchor:count.topAnchor constant:-8],
        [scroll.heightAnchor constraintGreaterThanOrEqualToConstant:100],
        [count.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [count.bottomAnchor constraintEqualToAnchor:self.primary.topAnchor constant:-9],
        [secondary.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [secondary.centerYAnchor constraintEqualToAnchor:self.primary.centerYAnchor],
        [self.primary.trailingAnchor constraintEqualToAnchor:info.trailingAnchor],
        [self.primary.leadingAnchor constraintGreaterThanOrEqualToAnchor:secondary.trailingAnchor constant:12],
        [self.primary.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-18]
    ]];
    [self.table reloadData];
    if(self.rows.count) {
        NSInteger item=MAX(0,MIN([self.request[@"initial"] integerValue],(NSInteger)self.rows.count-1));
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)item] byExtendingSelection:NO];
        [self.table scrollRowToVisible:item];
        [self.window makeFirstResponder:self.table];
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
        if(!data||data.length>2*1024*1024) return 2;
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
