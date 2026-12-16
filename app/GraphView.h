#import "Chart.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <dispatch/dispatch.h>

static NSString *const kmNames[]={@"Voltage",@"Current",@"Power",@"Resistance",@"Energy",@"Capacity"};
static NSString *const kmUnits[]={@"V",@"A",@"W",@"Ω",@"Wh",@"Ah"};
static NSColor *amber(void){return rgb(0xffc56b);}
static NSColor *pale(void){return rgb(0xc1c1c1);}
static NSString *kmDurationText(int64_t seconds) {
    char text[48];
    kmFormatDuration(seconds,text);
    return [NSString stringWithUTF8String:text];
}
// Compact clock labels keep the horizontal axis legible.
static NSString *elapsedTime(long long s) {
    return s>=3600?[NSString stringWithFormat:@"%lld:%02lld:%02lld",s/3600,s/60%60,s%60]:
        [NSString stringWithFormat:@"%lld:%02lld",s/60,s%60];
}
static void graphLabel(NSString *s,CGFloat x,CGFloat y,CGFloat w,CGFloat size,NSFontWeight weight,NSColor *color,NSTextAlignment align){
    NSMutableParagraphStyle *p=[[NSMutableParagraphStyle alloc] init];
    p.alignment=align;p.lineBreakMode=NSLineBreakByTruncatingTail;
    [s drawInRect:NSMakeRect(x,y,w,ceil(size*1.6)) withAttributes:@{
        NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:size weight:weight],
        NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:p}];
}
static void graphLine(NSPoint a,NSPoint b,NSColor *c,CGFloat width) {
    [c setStroke];
    NSBezierPath *p=[NSBezierPath bezierPath];
    p.lineWidth=width;[p moveToPoint:a];[p lineToPoint:b];[p stroke];
}

static NSColor *kmColor(int col) {
    static const unsigned values[]={0x4be2a0,0xff6589,0x54b1ff,0x56dce8,0xffb34e,0xba99ff};
    return rgb(values[col]);
}
static void kmOutline(NSRect b,CGFloat radius,NSColor *color,CGFloat width) {
    NSBezierPath *p=[NSBezierPath bezierPathWithRoundedRect:b xRadius:radius yRadius:radius];
    [color setStroke];p.lineWidth=width;[p stroke];
}
static CGFloat kmFit(NSString *str,CGFloat width,CGFloat size,CGFloat minimum) {
    NSFont *font=[NSFont monospacedDigitSystemFontOfSize:size weight:NSFontWeightSemibold];
    CGFloat length=[str sizeWithAttributes:@{NSFontAttributeName:font}].width;
    return MAX(minimum,MIN(size,floor(size*width/MAX(length,1))));
}
static NSString *kmTick(double v,double step,CGFloat width) {
    if(fabs(v)<step*.00001)v=0;
    int decimals=0;
    while(decimals<12 && (step<.999999 || fabs(round(step)-step)>1e-6)){decimals++;step*=10;}
    NSString *s=[NSString stringWithFormat:@"%.*f",decimals,v];
    if(decimals){
        while([s hasSuffix:@"0"])s=[s substringToIndex:s.length-1];
        if([s hasSuffix:@"."])s=[s substringToIndex:s.length-1];
    }
    if(s.length>(NSUInteger)(width/5.6) || (decimals==12 && step<1))
        s=[NSString stringWithFormat:@"%.*g",(int)kmClamp(ceil(log10(fabs(v)/step+1))+decimals+2,6,16),v];
    return s;
}

static NSString *kmLimitText(double v) {
    return [NSString stringWithFormat:@"%.14g",v];
}
static NSString *kmAxisTick(KMAxis a,int j,int divisions,BOOL fixed) {
    double v=a.low+j*a.step;
    if(!fixed)return kmTick(v,a.step,76);
    if(!j || j==divisions)return kmLimitText(j?a.high:a.low);
    int digits=(int)kmClamp(ceil(-log10(a.step))+1,0,14);
    double factor=pow(10,digits);
    return kmLimitText(fabs(v)<a.step*.00001?0:round(v*factor)/factor);
}

@interface KMValueButton:NSButton
@property(nonatomic,copy) NSString *reading;
@property(nonatomic) BOOL chosen;
@end
@implementation KMValueButton
- (BOOL)isFlipped{return YES;}
- (void)drawRect:(NSRect)dirty {
    NSRect b=NSInsetRect(self.bounds,1,1);
    int col=(int)self.tag;
    NSColor *color=kmColor(col);
    CGFloat w=NSWidth(self.bounds),pad=w<124?8:12;
    fill(b,10,rgb(0x242424));
    if(self.chosen || self.isHighlighted) {
        fill(b,10,[color colorWithAlphaComponent:self.isHighlighted?.24:.115]);
        kmOutline(b,10,[color colorWithAlphaComponent:.63],1.1);
    }
    NSRect indicator=NSMakeRect(pad,12,12,12);
    if(self.chosen){
        fill(indicator,3,color);
        graphLine(NSMakePoint(pad+2.5,18),NSMakePoint(pad+5,20.5),rgb(0x151515),1.7);
        graphLine(NSMakePoint(pad+4.3,20.5),NSMakePoint(pad+9.5,15.4),rgb(0x151515),1.7);
    }else kmOutline(indicator,3,[color colorWithAlphaComponent:.85],1.2);
    graphLabel(kmNames[col],pad+18,9,w-2*pad-16,w<124?11:12,NSFontWeightSemibold,
               self.chosen?color:pale(),NSTextAlignmentLeft);
    CGFloat size=kmFit(self.reading,w-2*pad,MIN(23,w*.145),9);
    graphLabel(self.reading,pad,41-.54*size,w-2*pad+1,size,NSFontWeightSemibold,
               self.chosen?rgb(0xf7fbff):rgb(0xb0b0b0),NSTextAlignmentLeft);
}
@end

typedef enum { KMDragNone,KMDragPlot,KMDragSelect,KMDragMove,KMDragLeft,KMDragRight } KMDrag;
@interface KMGraphView:NSView {
    KMGraph _g;
    unsigned _shown,_beforeSolo;
    int _resetCursor;
    KMChart _c;
    KMValueButton *_cards[6];
    NSPopover *_editor;
    NSButton *_jump;
    NSSegmentedControl *_timeZoom;
    NSPopUpButton *_axisButton;
    NSMenuItem *_scaleItems[5], *_smoothItem;
    KMAxis _navAxes[6];
    int _scaleMode,_otherScale;
    BOOL _smooth;
    KMLimits _limits[6],_autoLimits[6],_otherLimits[6];
    NSTextField *_minimum[6],*_maximum[6],*_axisError;
    BOOL _clearHidden;
    NSTrackingArea *_tracking;
    NSBezierPath *_trace[6],*_markers[6],*_overview[6];
    NSSize _cacheSize;
    BOOL _dirty,_hover;
    KMDrag _drag;
    CGFloat _dragX;
    double _panStart,_left,_right;
}
@property(nonatomic,strong,readonly) NSData *sourceData;
@property(nonatomic,strong) NSSegmentedControl *mode;
@property(nonatomic,copy) NSString *originalLog;
- (void)replaceSeries:(KMGraph)graph source:(NSData *)data;
@property(nonatomic,readonly) BOOL rawMeter;
@property(nonatomic,copy,readonly) NSString *recordingName;
- (instancetype)initWithGraph:(KMGraph)graph title:(NSString *)title owner:(id)owner sourceData:(NSData *)source;
@end

@implementation KMGraphView
- (instancetype)initWithGraph:(KMGraph)graph title:(NSString *)title owner:(id)owner sourceData:(NSData *)source {
    if((self=[super initWithFrame:NSMakeRect(0,0,892,638)])){
        _g=graph;_rawMeter=graph.rawMeter;
        _shown=(unsigned)[NSUserDefaults.standardUserDefaults integerForKey:@"KMGraphVisible"]&KM_ALL;
        if(!_shown)_shown=KM_DEFAULT;
        if(_g.resetCount)_shown|=(1u<<4)|(1u<<5);
        self.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        if(source){
            self.mode=[NSSegmentedControl segmentedControlWithLabels:@[@"Processed",@"Raw"]
                trackingMode:NSSegmentSwitchTrackingSelectOne target:owner action:@selector(compareGraph:)];
            self.mode.selectedSegment=_rawMeter?1:0;
            self.mode.accessibilityLabel=@"Graph data";
            [self.mode setToolTip:@"Preview the corrected CSV" forSegment:0];
            [self.mode setToolTip:@"Stored sample magnitudes before counter correction" forSegment:1];
            place(self,self.mode,18,10,184,30);
        }else{
            place(self,glyph(@"doc.text",16,pale()),19,14,20,20);
            NSTextField *file=text(title,16,NSFontWeightSemibold,NSColor.labelColor);
            file.toolTip=title;file.lineBreakMode=NSLineBreakByTruncatingMiddle;
            place(self,file,47,13,-18,24);
        }
        if(_g.resetCount){
            NSButton *jump=_jump=button(@"",self,@selector(jumpReset:));
            place(self,jump,-152,8,190,35);
        }
        if(source){
            _sourceData=source;_recordingName=[title copy];
            NSButton *save=button(@"Save CSV…",owner,@selector(saveGraphCSV:));
            save.keyEquivalent=@"s";save.keyEquivalentModifierMask=NSEventModifierFlagCommand;
            save.toolTip=@"Save all readings without downloading again (⌘S)";
            place(self,save,-17,8,130,35);
        }
        NSStackView *stack=[[NSStackView alloc] init];
        stack.orientation=NSUserInterfaceLayoutOrientationHorizontal;
        stack.distribution=NSStackViewDistributionFillEqually;
        stack.alignment=NSLayoutAttributeCenterY;
        stack.spacing=5;
        place(self,stack,17,48,-17,61);
        for(int k=0;k<6;k++){
            int col=kmOrder[k];
            KMValueButton *b=[[KMValueButton alloc] initWithFrame:NSMakeRect(0,0,125,61)];
            b.title=@"";b.bordered=NO;b.tag=col;b.target=self;b.action=@selector(metric:);
            b.translatesAutoresizingMaskIntoConstraints=NO;
            [b setContentCompressionResistancePriority:200 forOrientation:NSLayoutConstraintOrientationHorizontal];
            [stack addArrangedSubview:b];_cards[col]=b;
            [b.heightAnchor constraintEqualToConstant:61].active=YES;
        }
        // Keep both groups stationary as the range and selection change.
        _axisButton=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:YES];
        _axisButton.controlSize=NSControlSizeRegular;
        [_axisButton addItemWithTitle:@"Y-axis"];
        NSMenuItem *edit=[_axisButton.menu addItemWithTitle:@"Edit Limits…" action:@selector(editLimits:) keyEquivalent:@""];
        edit.target=self;
        NSArray *titles=@[@"Auto",@"Full Range",@"Precision",@"Zero-based",@"Restore Limits"];
        for(int i=0;i<5;i++){
            NSMenuItem *item=[_axisButton.menu addItemWithTitle:titles[i] action:@selector(chooseScale:) keyEquivalent:@""];
            item.tag=i;item.target=self;_scaleItems[i]=item;
        }
        [_axisButton.menu addItem:NSMenuItem.separatorItem];
        _smoothItem=[_axisButton.menu addItemWithTitle:@"Smooth Lines" action:@selector(toggleSmooth:) keyEquivalent:@""];
        _smoothItem.target=self;
        _smoothItem.toolTip=@"Five-sample average for V, A, W and Ω. Readouts, totals and exports stay exact.";
        _axisButton.toolTip=@"Adjust vertical limits or change the scale";
        NSView *controls=[[NSView alloc] initWithFrame:NSMakeRect(0,0,266,40)];
        NSView *surface=controls;
        if(@available(macOS 26.0,*)){
            NSGlassEffectView *glass=[[NSGlassEffectView alloc] initWithFrame:controls.bounds];
            glass.style=NSGlassEffectViewStyleRegular;
            glass.cornerRadius=20;
            glass.contentView=controls;
            surface=glass;
            _axisButton.bordered=NO;
        }
        place(self,surface,-16,115,266,40);
        place(controls,_axisButton,7,6,101,28);
        _timeZoom=[NSSegmentedControl segmentedControlWithLabels:@[@"−",@"+",@"Reset"]
            trackingMode:NSSegmentSwitchTrackingMomentary target:self action:@selector(timeZoom:)];
        _timeZoom.segmentStyle=NSSegmentStyleRounded;
        _timeZoom.accessibilityLabel=@"Timeline zoom";
        [_timeZoom setWidth:38 forSegment:0];
        [_timeZoom setWidth:38 forSegment:1];
        [_timeZoom setToolTip:@"Zoom out on the timeline (−)" forSegment:0];
        [_timeZoom setToolTip:@"Zoom in on the timeline (+)" forSegment:1];
        [_timeZoom setToolTip:@"Show the entire timeline (0)" forSegment:2];
        place(controls,_timeZoom,-9,6,146,28);
        _otherScale=(!_rawMeter && _g.resetCount)?KMFull:KMAuto;
        if(_rawMeter && _g.resetCount)_scaleMode=KMFull;
        [self refresh:YES];
    }
    return self;
}
// Both series originate in the same immutable USB snapshot. Keep time and
// selection aligned, and let each series use its own vertical scale.
- (void)replaceSeries:(KMGraph)graph source:(NSData *)data {
    graph.start=_g.start;graph.span=_g.span;graph.selected=_g.selected;
    kmFree(&_g);_g=graph;_sourceData=data;_rawMeter=graph.rawMeter;
    _mode.selectedSegment=_rawMeter?1:0;
    int previous=_scaleMode;
    _scaleMode=_otherScale;_otherScale=previous;
    memset(_navAxes,0,sizeof(_navAxes));
    for(int i=0;i<6;i++){
        KMLimits scale=_limits[i];
        _limits[i]=_otherLimits[i];_otherLimits[i]=scale;
    }
    for(int i=0;i<6;i++)_overview[i]=nil;
    [self refresh:YES];
    [self.window makeFirstResponder:self];
}
- (void)dealloc {kmFree(&_g);}
- (BOOL)isFlipped{return YES;}
- (BOOL)acceptsFirstResponder{return YES;}
- (BOOL)isOpaque{return YES;}
- (NSRect)plot {return NSMakeRect(_c.x,_c.y,_c.w,_c.h);}
- (NSRect)strip {return NSMakeRect(24,NSHeight(self.bounds)-80,NSWidth(self.bounds)-48,42);}
- (NSRect)viewport {
    NSRect s=self.strip;
    double a=(_g.start-_g.rows[0].ms)/kmFull(&_g);
    return NSMakeRect(s.origin.x+s.size.width*a,s.origin.y,s.size.width*_g.span/kmFull(&_g),s.size.height);
}
- (void)refresh:(BOOL)redraw {
    if(redraw)_dirty=YES;
    if(_g.resetCount){
        int next=_g.resets[_resetCursor];
        BOOL here=_g.uncertain && _g.uncertain[_g.selected];
        BOOL upcoming=_g.uncertain && _g.uncertain[next];
        NSString *label=here?@"Uncertain Wh/Ah":upcoming?@"Next uncertain":_rawMeter?@"Raw":@"Adjusted";
        _jump.title=[NSString stringWithFormat:@"%@ · %d/%d ↗",label,_resetCursor+1,_g.resetCount];
        _jump.toolTip=[NSString stringWithFormat:@"Jump to change %d of %d at sample %d. %@",
            _resetCursor+1,_g.resetCount,next+1,here || upcoming?
            @"A jump or prolonged dropout makes the correction uncertain. Compare the raw counters.":@"Inspect each counter break or reversal."];
    }
    [_timeZoom setEnabled:_g.span>_g.minSpan forSegment:1];
    [_timeZoom setEnabled:_g.span<kmFull(&_g) forSegment:0];
    [_timeZoom setEnabled:_g.span<kmFull(&_g) forSegment:2];
    for(int k=0;k<6;k++){
        int i=kmOrder[k];
        KMValueButton *card=_cards[i];
        card.chosen=(_shown&(1u<<i))!=0;
        card.reading=[NSString stringWithFormat:@"%s %@",_g.rows[_g.selected].raw[i],kmUnits[i]];
        card.accessibilityLabel=[NSString stringWithFormat:@"%@, %@, %@",kmNames[i],card.reading,card.chosen?@"plotted":@"hidden"];
        card.toolTip=[NSString stringWithFormat:@"%@  ·  %@\nClick to toggle (%d). Option-click to isolate or restore.",kmNames[i],card.reading,k+1];
        card.needsDisplay=YES;
    }
    self.needsDisplay=YES;
}
- (void)timeZoom:(NSSegmentedControl *)control {
    switch(control.selectedSegment){
        case 0:[self zoomOut:control];break;
        case 1:[self zoomIn:control];break;
        case 2:[self resetZoom:control];break;
    }
}
- (void)chooseScale:(NSMenuItem *)sender {
    _scaleMode=(int)sender.tag;
    [self refresh:YES];[self.window makeFirstResponder:self];
}
- (void)toggleSmooth:(id)sender {
    _smooth=!_smooth;
    _smoothItem.state=_smooth?NSControlStateValueOn:NSControlStateValueOff;
    [self refresh:YES];[self.window makeFirstResponder:self];
}
- (void)jumpReset:(id)sender {
    if(!_g.resetCount)return;
    int i=_g.resets[_resetCursor];
    _resetCursor=(_resetCursor+1)%_g.resetCount;
    _shown|=(1u<<4)|(1u<<5);
    kmMove(&_g,_g.rows[i].ms-_g.span*.5);
    _g.selected=i;
    _scaleMode=KMFull;
    [self refresh:YES];
    [self.window makeFirstResponder:self];
}
- (void)endLimits:(id)sender {
    [_editor close];
    [self.window makeFirstResponder:self];
}
- (BOOL)readLimits:(int)col into:(KMLimits *)out {
    NSCharacterSet *space=NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *a=[[_minimum[col].stringValue stringByTrimmingCharactersInSet:space] stringByReplacingOccurrencesOfString:@"," withString:@"."];
    NSString *b=[[_maximum[col].stringValue stringByTrimmingCharactersInSet:space] stringByReplacingOccurrencesOfString:@"," withString:@"."];
    *out=(KMLimits){0,0};
    if(!a.length && !b.length)return YES;
    if(kmParseLimit(a.UTF8String,&out->low) && kmParseLimit(b.UTF8String,&out->high) && kmLimitsValid(*out))return YES;
    _axisError.stringValue=[NSString stringWithFormat:@"%@ needs two numbers with maximum above minimum.",kmNames[col]];
    return NO;
}
- (void)applyLimits:(id)sender {
    KMLimits values[6]={0};
    if(!_clearHidden)memcpy(values,_limits,sizeof(values));
    for(int i=0;i<6;i++)if(_minimum[i] && ![self readLimits:i into:&values[i]])return;
    memcpy(_limits,values,sizeof(values));
    _scaleMode=KMAuto;
    for(int i=0;i<6;i++)if(kmLimitsValid(values[i]))_scaleMode=KMManual;
    [self endLimits:sender];
    [self refresh:YES];
}
- (void)autoLimits:(NSButton *)sender {
    _axisError.stringValue=@"";
    if(sender.tag<0)_clearHidden=YES;
    for(int i=0;i<6;i++)if(sender.tag<0 || sender.tag==i){
        _minimum[i].stringValue=@"";
        _maximum[i].stringValue=@"";
    }
}
- (void)resizeLimits:(NSButton *)sender {
    int col=(int)sender.tag/2;
    KMLimits r;
    if(![self readLimits:col into:&r])return;
    if(!kmLimitsValid(r))r=_autoLimits[col];
    r=kmResizeLimits(r,sender.tag%2?.5:2);
    if(!kmLimitsValid(r)){_axisError.stringValue=@"This scale cannot be adjusted any further.";return;}
    _axisError.stringValue=@"";
    _minimum[col].stringValue=kmLimitText(r.low);
    _maximum[col].stringValue=kmLimitText(r.high);
}
- (void)editLimits:(id)sender {
    if(self.window.attachedSheet || _editor.shown)return;
    [self prepareChart];
    KMChart automatic=kmChart(&_g,_shown,_scaleMode,_cacheSize.width,_cacheSize.height);
    _clearHidden=NO;
    for(int i=0;i<6;i++){_minimum[i]=nil;_maximum[i]=nil;}
    CGFloat height=173+40*automatic.count;
    NSViewController *controller=[NSViewController new];
    NSView *root=[[NSView alloc] initWithFrame:NSMakeRect(0,0,570,height)];
    controller.view=root;
    root.appearance=self.appearance;
    _editor=[NSPopover new];
    _editor.behavior=NSPopoverBehaviorTransient;
    _editor.animates=!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    _editor.contentViewController=controller;
    place(root,text(@"Y-axis limits",18,NSFontWeightSemibold,NSColor.labelColor),23,5,500,25);
    place(root,text(@"Set both limits or leave both blank for auto. Use − and + to zoom vertically.",13,NSFontWeightRegular,pale()),23,32,530,22);
    NSString *headings[]={@"Measurement",@"Minimum",@"Maximum"};
    for(int j=0;j<3;j++)place(root,text(headings[j],12,NSFontWeightSemibold,pale()),j?158+(j-1)*116:23,65,110,18);
    for(int k=0;k<automatic.count;k++){
        int col=automatic.column[k];
        KMAxis axis=automatic.axis[col];
        _autoLimits[col]=(KMLimits){axis.low,axis.high};
        CGFloat y=86+40*k;
        NSString *name=[NSString stringWithFormat:@"%@ · %@",kmNames[col],kmUnits[col]];
        place(root,text(name,13,NSFontWeightSemibold,kmColor(col)),23,y+6,130,20);
        for(int j=0;j<2;j++){
            double v=j?_limits[col].high:_limits[col].low;
            NSTextField *f=[NSTextField textFieldWithString:kmLimitsValid(_limits[col])?kmLimitText(v):@""];
            f.font=[NSFont monospacedDigitSystemFontOfSize:14 weight:NSFontWeightRegular];
            f.placeholderString=kmLimitText(j?axis.high:axis.low);
            f.alignment=NSTextAlignmentRight;
            f.accessibilityLabel=[NSString stringWithFormat:@"%@ %@",name,headings[j+1]];
            if(j)_maximum[col]=f;else _minimum[col]=f;
            place(root,f,155+j*116,y+2,108,26);
            NSButton *b=button(j?@"+":@"−",self,@selector(resizeLimits:));
            b.tag=col*2+j;
            b.toolTip=[NSString stringWithFormat:@"%@ %@",j?@"Zoom in on":@"Zoom out on",kmNames[col]];
            b.accessibilityLabel=b.toolTip;
            place(root,b,387+41*j,y,40,31);
        }
        NSButton *autoOne=button(@"Auto",self,@selector(autoLimits:));autoOne.tag=col;
        autoOne.accessibilityLabel=[@"Auto " stringByAppendingString:kmNames[col]];
        place(root,autoOne,471,y,77,31);
    }
    _axisError=text(@"",12,NSFontWeightMedium,amber());
    place(root,_axisError,23,height-83,525,20);
    NSButton *all=button(@"Auto All",self,@selector(autoLimits:));all.tag=-1;
    NSButton *cancel=button(@"Cancel",self,@selector(endLimits:));cancel.keyEquivalent=@"\033";
    NSButton *apply=button(@"Apply",self,@selector(applyLimits:));apply.keyEquivalent=@"\r";
    place(root,all,19,-18,100,35);place(root,cancel,-120,-18,94,35);place(root,apply,-19,-18,96,35);
    [_editor showRelativeToRect:_axisButton.bounds ofView:_axisButton preferredEdge:NSRectEdgeMinY];
}
- (void)metric:(NSButton *)b {
    unsigned bit=1u<<b.tag;
    if(NSApp.currentEvent.modifierFlags & NSEventModifierFlagOption){
        if(_shown==bit){_shown=_beforeSolo?:KM_ALL;_beforeSolo=0;}
        else {if(!_beforeSolo)_beforeSolo=_shown;_shown=bit;}
    }else{
        _shown=kmToggle(_shown,bit);_beforeSolo=0;
    }
    if(!_beforeSolo)[NSUserDefaults.standardUserDefaults setInteger:_shown forKey:@"KMGraphVisible"];
    [self refresh:YES];[self.window makeFirstResponder:self];
}
- (void)step:(int)d {
    double start=_g.start;kmStep(&_g,d);
    [self refresh:start!=_g.start];[self.window makeFirstResponder:self];
}
- (void)zoomIn:(id)sender {kmZoom(&_g,2,kmFraction(&_g,_g.selected));[self refresh:YES];[self.window makeFirstResponder:self];}
- (void)zoomOut:(id)sender {kmZoom(&_g,.5,kmFraction(&_g,_g.selected));[self refresh:YES];[self.window makeFirstResponder:self];}
- (void)resetZoom:(id)sender {kmReset(&_g);[self refresh:YES];[self.window makeFirstResponder:self];}
- (void)keyDown:(NSEvent *)e {
    NSString *key=e.charactersIgnoringModifiers;
    if(e.keyCode==53)[self.window performClose:nil];
    else if(e.keyCode==123)[self step:-1];
    else if(e.keyCode==124)[self step:1];
    else if([key isEqual:@"+"]||[key isEqual:@"="])[self zoomIn:nil];
    else if([key isEqual:@"-"])[self zoomOut:nil];
    else if([key isEqual:@"0"])[self resetZoom:nil];
    else if(key.integerValue>=1 && key.integerValue<=6)[self metric:_cards[kmOrder[key.integerValue-1]]];
    else [super keyDown:e];
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(_tracking)[self removeTrackingArea:_tracking];
    _tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved|NSTrackingMouseEnteredAndExited|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:_tracking];
}
- (void)resetCursorRects {
    [super resetCursorRects];
    [self addCursorRect:self.plot cursor:NSCursor.crosshairCursor];
    [self addCursorRect:self.strip cursor:NSCursor.crosshairCursor];
    NSRect v=self.viewport;
    if(_g.span<kmFull(&_g)){
        [self addCursorRect:v cursor:NSCursor.openHandCursor];
        if(v.size.width>20)for(int j=0;j<2;j++){
            CGFloat x=j?NSMaxX(v):NSMinX(v);
            [self addCursorRect:NSMakeRect(x-5,v.origin.y,10,v.size.height) cursor:NSCursor.resizeLeftRightCursor];
        }
    }
}
- (NSPoint)location:(NSEvent *)event{return [self convertPoint:event.locationInWindow fromView:nil];}
- (double)fraction:(NSEvent *)event {
    NSRect r=self.plot;
    return kmClamp(([self location:event].x-r.origin.x)/MAX(r.size.width,1),0,1);
}
- (void)mouseExited:(NSEvent *)e { _hover=NO;self.needsDisplay=YES; }
- (void)mouseMoved:(NSEvent *)e {
    if(!NSPointInRect([self location:e],NSInsetRect(self.plot,-2,-2))){
        if(_hover)[self mouseExited:e];
        return;
    }
    int i=kmAt(&_g,[self fraction:e]);
    if(!_hover || i!=_g.selected){_hover=YES;_g.selected=i;[self refresh:NO];}
}
- (void)mouseDown:(NSEvent *)e {
    [self.window makeFirstResponder:self];_drag=KMDragNone;
    NSPoint pt=[self location:e];
    if(NSPointInRect(pt,self.strip) && _g.count>1) {
        _hover=NO;
        if(e.clickCount==2){[self resetZoom:nil];return;}
        NSRect v=self.viewport;
        _dragX=pt.x;_panStart=_g.start;
        _left=(_g.start-_g.rows[0].ms)/kmFull(&_g);_right=_left+_g.span/kmFull(&_g);
        if(_g.span<kmFull(&_g) && v.size.width>20 && fabs(pt.x-NSMinX(v))<=5)_drag=KMDragLeft;
        else if(_g.span<kmFull(&_g) && v.size.width>20 && fabs(pt.x-NSMaxX(v))<=5)_drag=KMDragRight;
        else if(_g.span<kmFull(&_g) && NSPointInRect(pt,NSInsetRect(v,-2,0)))_drag=KMDragMove;
        else _drag=KMDragSelect;
        return;
    }
    if(!NSPointInRect(pt,self.plot))return;
    [self mouseMoved:e];
    if(e.clickCount==2){[self zoomIn:nil];return;}
    _drag=KMDragPlot;_dragX=pt.x;_panStart=_g.start;
}
- (void)mouseDragged:(NSEvent *)e {
    if(_drag==KMDragNone)return;
    CGFloat x=[self location:e].x;
    NSRect s=self.strip;
    double t=kmClamp((x-s.origin.x)/s.size.width,0,1);
    if(_drag==KMDragPlot){
        kmMove(&_g,_panStart+(_dragX-x)*_g.span/self.plot.size.width);
        _g.selected=kmAt(&_g,[self fraction:e]);
    }else if(_drag==KMDragMove)kmMove(&_g,_panStart+(x-_dragX)*kmFull(&_g)/s.size.width);
    else if(_drag==KMDragLeft)kmSelectRange(&_g,MIN(t,_right-_g.minSpan/kmFull(&_g)),_right);
    else if(_drag==KMDragRight)kmSelectRange(&_g,_left,MAX(t,_left+_g.minSpan/kmFull(&_g)));
    else {
        if(fabs(x-_dragX)<3)return;
        kmSelectRange(&_g,(_dragX-s.origin.x)/s.size.width,t);
    }
    [self refresh:YES];
}
- (void)mouseUp:(NSEvent *)e {
    if(_drag==KMDragSelect && fabs([self location:e].x-_dragX)<3){
        double t=(_dragX-self.strip.origin.x)/self.strip.size.width;
        double ms=_g.rows[0].ms+t*kmFull(&_g);
        kmMove(&_g,ms-_g.span*.5);_g.selected=kmAt(&_g,(ms-_g.start)/_g.span);
        [self refresh:YES];
    }
    _drag=KMDragNone;
    self.needsDisplay=YES;
}
- (void)scrollWheel:(NSEvent *)e {
    if(!NSPointInRect([self location:e],self.plot))return;
    double dx=e.scrollingDeltaX,dy=e.scrollingDeltaY;
    if(fabs(dx)>fabs(dy)){
        kmMove(&_g,_g.start-dx*(e.hasPreciseScrollingDeltas?1:18)*_g.span/self.plot.size.width);
    }else{
        kmZoom(&_g,exp(kmClamp(dy*(e.hasPreciseScrollingDeltas?.012:.18),-.8,.8)),[self fraction:e]);
    }
    _g.selected=kmAt(&_g,[self fraction:e]);[self refresh:YES];
}
- (void)magnifyWithEvent:(NSEvent *)e {
    if(!NSPointInRect([self location:e],self.plot))return;
    kmZoom(&_g,exp(e.magnification),[self fraction:e]);
    _g.selected=kmAt(&_g,[self fraction:e]);[self refresh:YES];
}
- (NSPoint)point:(int)i column:(int)col {
    KMAxis a=_c.axis[col];double value=_g.rows[i].value[col];
    double y=kmY(a,value);
    if(!kmAllValues(_scaleMode) && kmOutside(a,value))y=value<a.focus.low?1:0;
    return NSMakePoint(_c.x+kmFraction(&_g,i)*_c.w,_c.y+y*_c.h);
}
- (void)buildTrace:(int)col {
    NSBezierPath *line=[NSBezierPath bezierPath];
    line.lineJoinStyle=NSLineJoinStyleRound;line.lineCapStyle=NSLineCapStyleRound;
    line.lineWidth=_c.count==1?1.8:1.35;
    NSBezierPath *markers=[NSBezierPath bezierPath];
    CGFloat lastX=-100;int lastSide=0,priorSide=0;
    for(int start=_c.first;start<=_c.last;){
        KMBucket b=kmBucket(&_g,col,start,_c.last,_c.w*2);
        for(int j=0;j<b.count;j++){
            int i=b.index[j];NSPoint p=[self point:i column:col];
            int side=kmAllValues(_scaleMode)?0:kmOutside(_c.axis[col],_g.rows[i].value[col]);
            if(_smooth && !side && col<4)
                p.y=_c.y+kmY(_c.axis[col],kmDisplayValue(&_g,col,i,1))*_c.h;
            if(i==_c.first || kmGap(&_g,i) || (side && side==priorSide && _scaleMode==KMManual && kmLimitsValid(_limits[col]))) [line moveToPoint:p];
            else [line lineToPoint:p];
            priorSide=side;
            if(!side || (lastSide==side && p.x-lastX<8))continue;
            [markers moveToPoint:NSMakePoint(p.x-4,p.y-side*2)];
            [markers lineToPoint:NSMakePoint(p.x+4,p.y-side*2)];
            [markers lineToPoint:NSMakePoint(p.x,p.y-side*9)];
            [markers closePath];lastX=p.x;lastSide=side;
        }
        start=b.index[b.count-1]+1;
    }
    _trace[col]=line;_markers[col]=markers;
    if(_overview[col])return;
#ifdef KM_GRAPH_TEST
    kmOverviewBuilds++;
#endif
    // The navigator keeps its full-recording scale and paths while zooming.
    KMGraph all=_g;kmReset(&all);
    if(!_navAxes[col].step)_navAxes[col]=kmAxis(&all,col,0,all.count-1,8,KMNavigator,KM_ALL);
    KMAxis a=_navAxes[col];
    NSRect s=NSInsetRect(self.strip,0,3);
    NSBezierPath *small=[NSBezierPath bezierPath];small.lineWidth=1;
    small.lineJoinStyle=NSLineJoinStyleRound;
    for(int start=0;start<all.count;){
        KMBucket b=kmBucket(&all,col,start,all.count-1,s.size.width);
        for(int j=0;j<b.count;j++){
            int i=b.index[j];
            NSPoint p=NSMakePoint(s.origin.x+kmFraction(&all,i)*s.size.width,
                                  s.origin.y+kmY(a,all.rows[i].value[col])*s.size.height);
            if(!i || kmGap(&all,i))[small moveToPoint:p];else [small lineToPoint:p];
        }
        start=b.index[b.count-1]+1;
    }
    _overview[col]=small;
}
#ifdef KM_GRAPH_TEST
- (void)testPan:(double)fraction {
    kmMove(&_g,_g.rows[0].ms+fraction*(kmFull(&_g)-_g.span));
    [self refresh:YES];[self prepareChart];
}
#endif
- (void)prepareChart {
    if(!NSEqualSizes(_cacheSize,self.bounds.size)){
        _cacheSize=self.bounds.size;_dirty=YES;
        for(int i=0;i<6;i++)_overview[i]=nil;
    }
    if(!_dirty)return;
    _dirty=NO;
    _c=kmChart(&_g,_shown,_scaleMode,_cacheSize.width,_cacheSize.height);
    BOOL fixed=NO;
    for(int k=0;k<_c.count;k++)if(kmLimitsValid(_limits[_c.column[k]]))fixed=YES;
    if(_scaleMode==KMManual && fixed)kmApplyLimits(&_c,&_g,_limits);
    _scaleItems[KMManual].hidden=!fixed;
    for(int i=0;i<5;i++)_scaleItems[i].state=i==_scaleMode?NSControlStateValueOn:NSControlStateValueOff;
    NSArray *labels=@[@"Y-axis",@"Y-axis: Full",@"Precision",@"Zero-based",@"Y-axis •"];
    _axisButton.itemArray.firstObject.title=labels[_scaleMode];
    _axisButton.accessibilityLabel=[@"Y-axis, " stringByAppendingString:_scaleItems[_scaleMode].title];
    double measured[6]={0};
    NSDictionary *tickFont=@{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium]};
    NSDictionary *unitFont=@{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightBold]};
    for(int k=0;k<_c.count;k++){
        int col=_c.column[k];
        KMAxis a=_c.axis[col];
        measured[col]=[kmUnits[col] sizeWithAttributes:unitFont].width;
        for(int j=0;j<=_c.divisions;j++){
            NSString *label=kmAxisTick(a,j,_c.divisions,_scaleMode==KMManual && kmLimitsValid(_limits[col]));
            measured[col]=MAX(measured[col],[label sizeWithAttributes:tickFont].width);
        }
    }
    kmLayoutAxes(&_c,_cacheSize.width,measured);
    for(int k=0;k<_c.count;k++)[self buildTrace:_c.column[k]];
    [self.window invalidateCursorRectsForView:self];
}
- (void)drawAxes {
    NSRect r=self.plot;
    fill(r,0,rgb(0x1e1e1e));
    NSBezierPath *grid=[NSBezierPath bezierPath];
    CGFloat dash[]={3,3};[grid setLineDash:dash count:2 phase:0];grid.lineWidth=.7;
    int rows=_c.divisions;
    for(int j=1;j<rows;j++){
        CGFloat y=_c.y+_c.h*j/rows;
        [grid moveToPoint:NSMakePoint(_c.x,y)];[grid lineToPoint:NSMakePoint(NSMaxX(r),y)];
    }
    int intervals=(int)kmClamp(floor(_c.w/105),2,10);
    KMVisibleTimes times=kmVisibleTimes(&_g);
    if(times.width<intervals)intervals=(int)times.width;
    for(int j=0;j<=intervals;j++){
        double f=intervals?(double)j/intervals:.5;
        CGFloat x=_c.x+_c.w*f;
        if(j>0 && j<intervals){
            [grid moveToPoint:NSMakePoint(x,_c.y)];[grid lineToPoint:NSMakePoint(x,NSMaxY(r))];
        }
        CGFloat width=intervals?_c.w/intervals:130;
        CGFloat center=x;
        if(f==0)center+=MAX(0,width/2-x+10);
        if(f==1)center-=MAX(0,width/2-(NSWidth(self.bounds)-x)+10);
        NSString *t=elapsedTime(kmTickSeconds(times,j,intervals));
        graphLabel(t,center-width/2,NSMaxY(r)+12,width,kmFit(t,width,11,9),NSFontWeightRegular,pale(),NSTextAlignmentCenter);
    }
    [rgb(0x454545) setStroke];[grid stroke];kmOutline(r,0,rgb(0x505050),1);
    int left=(_c.count+1)/2;
    for(int k=0;k<_c.count;k++) {
        int col=_c.column[k];KMAxis a=_c.axis[col];NSColor *color=kmColor(col);
        BOOL before=k<left;
        CGFloat x=_c.labelX[col];
        CGFloat width=_c.labelWidth[col];
        NSTextAlignment align=before?NSTextAlignmentRight:NSTextAlignmentLeft;
        graphLabel(kmUnits[col],x,_c.y-26,width,12,NSFontWeightBold,color,align);
        for(int j=0;j<=rows;j++){
            NSString *label=kmAxisTick(a,rows-j,rows,_scaleMode==KMManual && kmLimitsValid(_limits[col]));
            CGFloat y=_c.y+_c.h*j/rows;
            CGFloat size=kmFit(label,width,11,8);
            graphLabel(label,x,y-.64*size,width,size,NSFontWeightMedium,color,align);
        }
    }
}
- (void)drawOverview {
    NSRect s=self.strip,v=self.viewport;
    fill(s,5,rgb(0x282828));
    for(int k=0;k<_c.count;k++){
        int col=_c.column[k];
        [[kmColor(col) colorWithAlphaComponent:.75] setStroke];[_overview[col] stroke];
    }
    NSColor *shade=[rgb(0x090909) colorWithAlphaComponent:.72];
    if(_g.span<kmFull(&_g)){
        fill(NSMakeRect(s.origin.x,s.origin.y,MAX(0,NSMinX(v)-NSMinX(s)),s.size.height),0,shade);
        fill(NSMakeRect(NSMaxX(v),s.origin.y,MAX(0,NSMaxX(s)-NSMaxX(v)),s.size.height),0,shade);
    }
    CGFloat x=NSMinX(s)+s.size.width*(_g.count==1?.5:(_g.rows[_g.selected].ms-_g.rows[0].ms)/kmFull(&_g));
    graphLine(NSMakePoint(x,NSMinY(s)),NSMakePoint(x,NSMaxY(s)),rgb(0xf1f6fe),1);
    kmOutline(s,4,rgb(0x595959),1);
    if(_g.span<kmFull(&_g)){
        fill(v,2,[rgb(0x96c8ff) colorWithAlphaComponent:.08]);
        kmOutline(v,MIN(3,v.size.width*.5),rgb(0xa2d2ff),1.5);
        for(int side=0;side<2;side++) {
            CGFloat edge=side?NSMaxX(v):NSMinX(v);
            fill(NSMakeRect(edge-2,NSMidY(v)-8,4,16),2,rgb(0xd3eaff));
        }
    }
}
- (void)drawCursor {
    CGFloat x=_c.x+kmFraction(&_g,_g.selected)*_c.w;
    graphLine(NSMakePoint(x,_c.y),NSMakePoint(x,_c.y+_c.h),[rgb(0xf6faff) colorWithAlphaComponent:.75],1.1);
    for(int k=0;k<_c.count;k++){
        int col=_c.column[k];NSPoint p=[self point:_g.selected column:col];
        fill(NSMakeRect(p.x-5,p.y-5,10,10),5,rgb(0x121212));
        fill(NSMakeRect(p.x-3.5,p.y-3.5,7,7),3.5,kmColor(col));
    }
    if(!_hover || _drag==KMDragPlot)return;
    // Anchor the inspector to the side with more space. Its values are
    // original CSV strings from a single row, including out-of-range values.
    CGFloat width=MIN(224,floor(_c.w*.5)-16);
    CGFloat height=40+21*_c.count;
    CGFloat left=x>NSMidX(self.plot)?x-width-12:x+12;
    CGFloat top=_c.y+10;
    NSRect box=NSMakeRect(left,top,width,height);
    BOOL contrast=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
    BOOL solid=contrast || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency;
    fill(box,14,[rgb(0x101010) colorWithAlphaComponent:solid?1:.94]);
    kmOutline(box,14,contrast?pale():rgb(0x585858),1);
    KMRow row=_g.rows[_g.selected];
    NSString *time=[NSString stringWithFormat:@"Elapsed   %@",kmDurationText(kmSeconds(row.ms))];
    graphLabel(time,left+11,top+8,width-22,kmFit(time,width-22,12,9),NSFontWeightMedium,rgb(0xf0f5fc),NSTextAlignmentLeft);
    graphLine(NSMakePoint(left+10,top+28),NSMakePoint(left+width-10,top+28),rgb(0x383838),1);
    for(int k=0;k<_c.count;k++){
        int col=_c.column[k];CGFloat y=top+33+21*k;
        NSColor *color=kmColor(col);
        int side=kmAllValues(_scaleMode)?0:kmOutside(_c.axis[col],row.value[col]);
        NSString *name=width<179?kmUnits[col]:kmNames[col];
        NSString *val=[NSString stringWithFormat:@"%s %@%@",row.raw[col],kmUnits[col],side?(side>0?@" ↑":@" ↓"):@""];
        CGFloat label=width<179?23:65;
        graphLabel(name,left+10,y,label,11,NSFontWeightMedium,color,NSTextAlignmentLeft);
        CGFloat space=width-label-22;
        graphLabel(val,left+label+11,y,space,kmFit(val,space,12,9),NSFontWeightSemibold,color,NSTextAlignmentRight);
    }
}
- (void)drawRect:(NSRect)dirty {
    [self prepareChart];
    CGFloat w=NSWidth(self.bounds),h=NSHeight(self.bounds);
    fill(self.bounds,0,rgb(0x131313));
    fill(NSMakeRect(14,161,w-28,h-189),12,rgb(0x1b1b1b));
    KMRow row=_g.rows[_g.selected];
    NSString *readout=[NSString stringWithFormat:@"%@    ·    Sample %d of %d",kmDurationText(kmSeconds(row.ms)),_g.selected+1,_g.count];
    BOOL zoomed=_g.span<kmFull(&_g);
    KMVisibleTimes times=kmVisibleTimes(&_g);
    NSString *values[]={kmDurationText(times.start),kmDurationText(times.end),kmDurationText(times.width)};
    NSString *labels[]={@"Start",@"End",@"Width"};
    CGFloat limit=w-290;
    if(!kmAllValues(_scaleMode) && _c.clipped) {
        NSString *note=[NSString stringWithFormat:@"%d off scale",_c.clipped];
        graphLabel(note,limit-100,128,100,12,NSFontWeightMedium,amber(),NSTextAlignmentRight);
        limit-=106;
    }
    CGFloat left=18,space=limit-left-3;
    NSColor *widthColor=zoomed?rgb(0x76efd1):rgb(0xeaeaea);
    if(space>=520) {
        // Fixed columns keep the values stationary as the cursor moves.
        CGFloat cell=MIN(122,floor((space-224)/3)),x=left+space-cell*3;
        graphLabel(readout,left,127,x-left-10,kmFit(readout,x-left-10,13,10),
                   NSFontWeightMedium,rgb(0xeaeaea),NSTextAlignmentLeft);
        for(int i=0;i<3;i++,x+=cell) {
            graphLabel(labels[i],x,118,cell-5,11,NSFontWeightMedium,pale(),NSTextAlignmentRight);
            graphLabel(values[i],x,133,cell-5,kmFit(values[i],cell-5,13,9),
                       NSFontWeightSemibold,i==2?widthColor:rgb(0xeaeaea),NSTextAlignmentRight);
        }
    } else {
        // A second line clears the zoom buttons and off-scale count on small windows.
        NSString *range=[NSString stringWithFormat:@"Start %@   ·   End %@   ·   Width %@",values[0],values[1],values[2]];
        graphLabel(readout,left,118,space,kmFit(readout,space,12,9),NSFontWeightMedium,rgb(0xeaeaea),NSTextAlignmentLeft);
        graphLabel(range,left,135,space,kmFit(range,space,12,9),NSFontWeightMedium,widthColor,NSTextAlignmentLeft);
    }
    [self drawAxes];
    for(int k=0;k<_c.count;k++){
        int col=_c.column[k];[kmColor(col) setStroke];[_trace[col] stroke];
    }
    if(!kmAllValues(_scaleMode) && _c.clipped)for(int k=0;k<_c.count;k++){[amber() setFill];[_markers[_c.column[k]] fill];}
    [self drawOverview];
    [self drawCursor];
    NSString *help=w>=855?@"Click tiles to toggle  ·  Option-click to isolate  ·  Hover to inspect  ·  Scroll or pinch to zoom  ·  Drag below the plot to select a range":
                           @"Click tiles to toggle  ·  Option-click to isolate  ·  Hover to inspect  ·  Drag the timeline to zoom";
    graphLabel(help,14,h-23,w-28,11,NSFontWeightRegular,pale(),NSTextAlignmentCenter);
}
@end
