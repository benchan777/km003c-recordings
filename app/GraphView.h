#import "GraphCore.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <dispatch/dispatch.h>

static NSString *const kmNames[]={@"Voltage",@"Current",@"Power",@"Resistance",@"Energy",@"Capacity"};
static NSString *const kmUnits[]={@"V",@"A",@"W",@"Ω",@"Wh",@"Ah"};
static NSColor *amber(void){return rgb(0xffc56b);}
static NSColor *pale(void){return rgb(0xbdd8d5);}
static NSString *elapsedTime(int64_t ms) {
    long long s=ms/1000;
    NSString *base=s>=3600?[NSString stringWithFormat:@"%lld:%02lld:%02lld",s/3600,s/60%60,s%60]:
        [NSString stringWithFormat:@"%lld:%02lld",s/60,s%60];
    return ms%1000?[base stringByAppendingFormat:@".%03d",(int)(ms%1000)]:base;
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

@interface KMValueButton:NSButton
@property(nonatomic,copy) NSString *reading;
@property(nonatomic) BOOL chosen;
@end
@implementation KMValueButton
- (BOOL)isFlipped{return YES;}
- (void)drawRect:(NSRect)dirty {
    NSRect b=NSInsetRect(self.bounds,1,1);
    fill(b,13,self.chosen?tone(0xd5f4e9,0x17413f):card());
    if(self.chosen || self.isHighlighted){
        NSBezierPath *p=[NSBezierPath bezierPathWithRoundedRect:b xRadius:13 yRadius:13];
        [accent() setStroke];p.lineWidth=1.5;[p stroke];
    }
    graphLabel(kmNames[self.tag],15,9,b.size.width-32,12,NSFontWeightMedium,self.chosen?accent():muted(),NSTextAlignmentLeft);
    graphLabel(self.reading,15,27,b.size.width-26,17,NSFontWeightSemibold,ink(),NSTextAlignmentLeft);
    if(self.chosen)fill(NSMakeRect(b.size.width-20,14,7,7),3.5,accent());
}
@end

@interface KMGraphView:NSView {
    KMGraph _g;
    int _metric;
    KMValueButton *_cards[6];
    NSButton *_previous,*_next,*_plus,*_minus,*_reset;
    NSTrackingArea *_tracking;
    double _panStart,_dragX;
    NSBezierPath *_trace,*_area;
    NSSize _cacheSize;
    double _low,_high;
    NSGradient *_wash;
    NSButton *_rangeButton;
    BOOL _fullRange;
    KMScale _scale;
    NSBezierPath *_markers;
}
- (instancetype)initWithGraph:(KMGraph)graph title:(NSString *)title owner:(id)owner;
@end

@implementation KMGraphView
- (instancetype)initWithGraph:(KMGraph)graph title:(NSString *)title owner:(id)owner {
    if((self=[super initWithFrame:NSMakeRect(0,0,900,630)])){
        _g=graph;_metric=2;
        NSButton *back=button(@"Back",owner,@selector(onClose:));
        back.keyEquivalent=@"\033";
        place(self,back,20,12,84,35);
        place(self,text(@"CSV GRAPH",11,NSFontWeightBold,accent()),118,7,-220,16);
        NSTextField *file=text(title,20,NSFontWeightSemibold,ink());
        file.toolTip=title;
        place(self,file,117,23,-220,28);
        place(self,button(@"Open CSV…",owner,@selector(openCSV:)),-20,12,130,35);
        _minus=button(@"−",self,@selector(zoomOut:));
        _plus=button(@"+",self,@selector(zoomIn:));
        _reset=button(@"Reset",self,@selector(resetZoom:));
        _minus.toolTip=@"Zoom out";_plus.toolTip=@"Zoom in";
        _minus.accessibilityLabel=_minus.toolTip;_plus.accessibilityLabel=_plus.toolTip;
        place(self,_minus,-176,79,46,33);place(self,_plus,-128,79,46,33);
        place(self,_reset,-36,79,89,33);
        _previous=button(@"‹",self,@selector(previous:));
        _next=button(@"›",self,@selector(next:));
        _previous.toolTip=@"Previous sample (←)";_next.toolTip=@"Next sample (→)";
        _previous.accessibilityLabel=_previous.toolTip;_next.accessibilityLabel=_next.toolTip;
        place(self,_previous,35,-204,45,32);place(self,_next,-35,-204,45,32);
        _rangeButton=button(@"Full Range",self,@selector(toggleRange:));
        place(self,_rangeButton,-228,79,125,33);
        int order[]={2,1,0,4,5,3};
        for(int row=0;row<2;row++){
            NSStackView *stack=[[NSStackView alloc] initWithFrame:NSZeroRect];
            stack.orientation=NSUserInterfaceLayoutOrientationHorizontal;
            stack.distribution=NSStackViewDistributionFillEqually;
            stack.alignment=NSLayoutAttributeCenterY;
            stack.spacing=9;
            place(self,stack,20,row?-39:-110,-20,62);
            for(int j=0;j<3;j++){
                int col=order[row*3+j];
                KMValueButton *b=[[KMValueButton alloc] initWithFrame:NSMakeRect(0,0,190,62)];
                b.title=@"";b.bordered=NO;b.tag=col;
                b.target=self;b.action=@selector(metric:);
                b.translatesAutoresizingMaskIntoConstraints=NO;
                [b setContentCompressionResistancePriority:200 forOrientation:NSLayoutConstraintOrientationHorizontal];
                [stack addArrangedSubview:b];_cards[col]=b;
                [b.heightAnchor constraintEqualToConstant:62].active=YES;
            }
        }
        _wash=[[NSGradient alloc] initWithStartingColor:[mint() colorWithAlphaComponent:.23]
                                            endingColor:[mint() colorWithAlphaComponent:.01]];
        [self refresh:YES];
    }
    return self;
}
- (void)dealloc {kmFree(&_g);}
- (BOOL)isFlipped{return YES;}
- (BOOL)acceptsFirstResponder{return YES;}
- (NSRect)plot {
    return NSMakeRect(98,140,MAX(1,NSWidth(self.bounds)-146),MAX(1,NSHeight(self.bounds)-420));
}
- (void)refresh:(BOOL)redraw {
    if(redraw){
        _trace=nil;_area=nil;
        _scale=kmScale(&_g,_metric,kmAt(&_g,0),kmAt(&_g,1));
        _rangeButton.hidden=!(_scale.below+_scale.above);
        _rangeButton.title=_fullRange?@"Focus Scale":@"Full Range";
    }
    _previous.enabled=_g.selected>0;
    _next.enabled=_g.selected+1<_g.count;
    _plus.enabled=_g.span>_g.minSpan;
    _reset.enabled=_minus.enabled=_g.span<kmFull(&_g);
    for(int i=0;i<6;i++){
        KMValueButton *card=_cards[i];
        card.chosen=i==_metric;
        card.reading=[NSString stringWithFormat:@"%s %@",_g.rows[_g.selected].raw[i],kmUnits[i]];
        card.accessibilityLabel=[NSString stringWithFormat:@"%@, %@",kmNames[i],card.reading];
        card.toolTip=[@"Plot " stringByAppendingString:kmNames[i]];
        card.needsDisplay=YES;
    }
    self.needsDisplay=YES;
}
- (void)toggleRange:(id)sender {
    _fullRange=!_fullRange;[self refresh:YES];[self.window makeFirstResponder:self];
}
- (void)metric:(NSButton *)b { _fullRange=NO;_metric=(int)b.tag;[self refresh:YES];[self.window makeFirstResponder:self]; }
- (void)previous:(id)sender { kmStep(&_g,-1);[self refresh:NO]; }
- (void)next:(id)sender { kmStep(&_g,1);[self refresh:NO]; }
- (void)zoomIn:(id)sender { kmZoom(&_g,2,kmFraction(&_g,_g.selected));[self refresh:YES]; }
- (void)zoomOut:(id)sender { kmZoom(&_g,.5,kmFraction(&_g,_g.selected));[self refresh:YES]; }
- (void)resetZoom:(id)sender {kmReset(&_g);[self refresh:YES];}
- (void)keyDown:(NSEvent *)e {
    NSString *key=e.charactersIgnoringModifiers;
    if(e.keyCode==123)[self previous:nil];
    else if(e.keyCode==124)[self next:nil];
    else if([key isEqual:@"+"]||[key isEqual:@"="])[self zoomIn:nil];
    else if([key isEqual:@"-"])[self zoomOut:nil];
    else if([key isEqual:@"0"])[self resetZoom:nil];
    else [super keyDown:e];
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(_tracking)[self removeTrackingArea:_tracking];
    _tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:_tracking];
}
- (void)resetCursorRects {
    [super resetCursorRects];
    [self addCursorRect:self.plot cursor:NSCursor.crosshairCursor];
}
- (NSPoint)location:(NSEvent *)event{return [self convertPoint:event.locationInWindow fromView:nil];}
- (double)fraction:(NSEvent *)event {
    NSRect r=self.plot;
    return kmClamp(([self location:event].x-r.origin.x)/r.size.width,0,1);
}
- (void)mouseMoved:(NSEvent *)e {
    if(!NSPointInRect([self location:e],self.plot))return;
    int i=kmAt(&_g,[self fraction:e]);
    if(i!=_g.selected){_g.selected=i;[self refresh:NO];}
}
- (void)mouseDown:(NSEvent *)e {
    [self.window makeFirstResponder:self];
    _dragX=NAN;
    if(!NSPointInRect([self location:e],self.plot))return;
    [self mouseMoved:e];
    if(e.clickCount==2){[self zoomIn:nil];return;}
    _dragX=[self location:e].x;_panStart=_g.start;
}
- (void)mouseDragged:(NSEvent *)e {
    if(!isfinite(_dragX))return;
    kmMove(&_g,_panStart+(_dragX-[self location:e].x)*_g.span/self.plot.size.width);
    _g.selected=kmAt(&_g,[self fraction:e]);[self refresh:YES];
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
    kmZoom(&_g,exp(e.magnification),[self fraction:e]);
    _g.selected=kmAt(&_g,[self fraction:e]);[self refresh:YES];
}
- (NSPoint)point:(int)i rect:(NSRect)r {
    double y=(_high-_g.rows[i].value[_metric])/(_high-_low);
    return NSMakePoint(r.origin.x+kmFraction(&_g,i)*r.size.width,r.origin.y+kmClamp(y,0,1)*r.size.height);
}
// Rebuild only on a zoom, resize or metric change. Preserve min and max
// samples per screen column so that very short peaks remain visible.
- (void)buildTrace:(NSRect)r {
    _cacheSize=self.bounds.size;
    int first=kmAt(&_g,0),last=kmAt(&_g,1);
    _low=_high=_g.rows[first].value[_metric];
    for(int i=first+1;i<=last;i++){
        double v=_g.rows[i].value[_metric];
        _low=fmin(v,_low);_high=fmax(v,_high);
    }
    if(!_fullRange){_low=_scale.low;_high=_scale.high;}
    double pad=_high==_low?fmax(.001,fabs(_high)*.05):(_high-_low)*.075;
    _low-=pad;_high+=pad;
    _markers=[NSBezierPath bezierPath];
    if(!_fullRange && (_scale.below+_scale.above)){
        double previousX=-100;
        int previousSide=0;
        for(int i=first;i<=last;i++){
            double v=_g.rows[i].value[_metric];
            if(v>=_low && v<=_high)continue;
            NSPoint pt=[self point:i rect:r];
            int sign=v<_low?1:-1;
            if(sign==previousSide && pt.x-previousX<8)continue;
            [_markers moveToPoint:NSMakePoint(pt.x-4,pt.y+sign*3)];
            [_markers lineToPoint:NSMakePoint(pt.x+4,pt.y+sign*3)];
            [_markers lineToPoint:NSMakePoint(pt.x,pt.y+sign*11)];
            [_markers closePath];
            previousX=pt.x;previousSide=sign;
        }
    }
    _trace=[NSBezierPath bezierPath];
    _trace.lineJoinStyle=NSLineJoinStyleRound;_trace.lineWidth=1.8;
    [_trace moveToPoint:[self point:first rect:r]];
    for(int i=first;i<=last;){
        int end=i,lo=i,hi=i;
        double x=floor(kmFraction(&_g,i)*r.size.width*2);
        while(end<last && floor(kmFraction(&_g,end+1)*r.size.width*2)==x){
            end++;
            if(_g.rows[end].value[_metric]<_g.rows[lo].value[_metric])lo=end;
            if(_g.rows[end].value[_metric]>_g.rows[hi].value[_metric])hi=end;
        }
        [_trace lineToPoint:[self point:i rect:r]];
        if(end>i){
            [_trace lineToPoint:[self point:MIN(lo,hi) rect:r]];
            [_trace lineToPoint:[self point:MAX(lo,hi) rect:r]];
            [_trace lineToPoint:[self point:end rect:r]];
        }
        i=end+1;
    }
    _area=[_trace copy];
    [_area lineToPoint:NSMakePoint([self point:last rect:r].x,NSMaxY(r))];
    [_area lineToPoint:NSMakePoint([self point:first rect:r].x,NSMaxY(r))];
    [_area closePath];
}
- (void)drawRect:(NSRect)dirty {
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    NSRect r=self.plot;
    if(!_trace || !NSEqualSizes(_cacheSize,self.bounds.size))[self buildTrace:r];
    fill(NSMakeRect(20,65,w-40,h-255),19,rgb(0x103336));
    KMRow cursor=_g.rows[_g.selected];
    NSString *title=kmNames[_metric];
    if(!_fullRange && (_scale.below+_scale.above)){
        NSString *which=(_scale.above&&_scale.below)?@"off":(_scale.below?@"below":@"above");
        title=[title stringByAppendingFormat:@"    ·    %d %@ scale",_scale.below+_scale.above,which];
    }
    graphLabel(title,41,78,w-407,13,NSFontWeightMedium,(!_fullRange && (_scale.below+_scale.above))?amber():pale(),NSTextAlignmentLeft);
    graphLabel(_cards[_metric].reading,40,96,w-300,22,NSFontWeightSemibold,mint(),NSTextAlignmentLeft);
    double range=_high-_low;
    double decade=pow(10,floor(log10(range/4)));
    double steps[]={1,1.5,2,2.5,3,4,5,6,8,10};
    double tick=decade;
    for(int j=1;j<10;j++){
        double candidate=steps[j]*decade;
        if(fabs(range/candidate-4)<fabs(range/tick-4))tick=candidate;
    }
    NSColor *grid=[pale() colorWithAlphaComponent:.18];
    for(int i=0;i<7;i++){
        double v=(ceil(_low/tick)+i)*tick;
        if(v>_high)break;
        CGFloat y=r.origin.y+(_high-v)/range*r.size.height;
        graphLine(NSMakePoint(NSMinX(r),y),NSMakePoint(NSMaxX(r),y),grid,1);
        graphLabel([NSString stringWithFormat:@"%.9g",v==0?0:v],25,y-7,64,11,NSFontWeightRegular,pale(),NSTextAlignmentRight);
    }
    int intervals=_g.span<2?1:(r.size.width>=660 && _g.span>=4?4:2);
    if(_g.count==1)intervals=0;
    for(int i=0;i<=intervals;i++){
        double f=intervals?(double)i/intervals:.5;
        CGFloat x=NSMinX(r)+f*r.size.width;
        graphLine(NSMakePoint(x,NSMinY(r)),NSMakePoint(x,NSMaxY(r)),grid,1);
        int64_t t=intervals?llround(_g.start+_g.span*f):cursor.ms;
        graphLabel(elapsedTime(t),f==0?x:(f==1?x-130:x-65),NSMaxY(r)+9,130,11,NSFontWeightRegular,pale(),
                   f==0?NSTextAlignmentLeft:(f==1?NSTextAlignmentRight:NSTextAlignmentCenter));
    }
    if(_area.bounds.size.width>0)[_wash drawInBezierPath:_area angle:90];
    [mint() setStroke];[_trace stroke];
    [amber() setFill];[_markers fill];
    NSPoint dot=[self point:_g.selected rect:r];
    graphLine(NSMakePoint(dot.x,NSMinY(r)-5),NSMakePoint(dot.x,NSMaxY(r)),amber(),1.4);
    fill(NSMakeRect(dot.x-11,dot.y-11,22,22),11,[amber() colorWithAlphaComponent:.23]);
    fill(NSMakeRect(dot.x-7,dot.y-7,14,14),7,rgb(0x103336));
    fill(NSMakeRect(dot.x-5,dot.y-5,10,10),5,amber());
    graphLabel([NSString stringWithFormat:@"%@    ·    %lld ms",elapsedTime(cursor.ms),(long long)cursor.ms],
        86,h-239,w-172,16,NSFontWeightSemibold,amber(),NSTextAlignmentCenter);
    graphLabel([NSString stringWithFormat:@"Sample %d of %d",_g.selected+1,_g.count],
        86,h-217,w-172,12,NSFontWeightRegular,pale(),NSTextAlignmentCenter);
    graphLabel(@"Hover to inspect   ·   Scroll or pinch to zoom   ·   Drag to pan   ·   Click a measurement to plot it",
        14,h-29,w-28,12,NSFontWeightRegular,muted(),NSTextAlignmentCenter);
}
@end
