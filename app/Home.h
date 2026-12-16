// Native artwork and surfaces shared by the connection and recordings pages.
static NSColor *kmAdaptive(unsigned light,unsigned dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance){
        NSString *match=[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]];
        return rgb([match isEqual:NSAppearanceNameDarkAqua]?dark:light);
    }];
}
static NSColor *kmBlue(void){return kmAdaptive(0x235d91,0xb9dcff);}
static NSColor *kmMeterText(void){return kmAdaptive(0x0a2941,0xd9ebff);}
static NSColor *kmSecondary(void){return kmAdaptive(0x334e69,0xd2e6fa);}
static NSColor *kmPageColor(void){return kmAdaptive(0xf5f7fa,0x131313);}

@interface KMHomePanel:NSView
@property BOOL meterCard;
@end
@implementation KMHomePanel
- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    self.needsDisplay=YES;
}
- (void)drawRect:(NSRect)dirty {
    CGFloat radius=self.meterCard?23:17;
    NSBezierPath *edge=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,.5,.5)
                                                       xRadius:radius yRadius:radius];
    NSColor *top=self.meterCard?kmAdaptive(0xcfe7ff,0x004e79):kmAdaptive(0xffffff,0x1e1e1e);
    NSColor *bottom=self.meterCard?kmAdaptive(0xe3f1ff,0x004971):kmAdaptive(0xfafbfc,0x1c1c1c);
    [[[NSGradient alloc] initWithStartingColor:top endingColor:bottom] drawInBezierPath:edge angle:-50];
    [(self.meterCard?[kmBlue() colorWithAlphaComponent:.30]:NSColor.separatorColor) setStroke];
    [edge stroke];
}
@end

@interface KMMeterArt:NSView @end
@implementation KMMeterArt
- (BOOL)isFlipped {return YES;}
- (NSView *)hitTest:(NSPoint)point {return nil;}
- (void)drawRect:(NSRect)dirty {
    [NSGraphicsContext saveGraphicsState];
    CGFloat scale=MIN(NSWidth(self.bounds)/240,NSHeight(self.bounds)/132);
    NSAffineTransform *t=[NSAffineTransform transform];
    [t translateXBy:NSMidX(self.bounds)-120*scale yBy:NSMidY(self.bounds)-66*scale];
    [t scaleBy:scale];[t concat];
    // USB plug, two keys, then the machined rim and recessed display.
    fill(NSMakeRect(4,48,51,42),6,rgb(0x536969));
    NSBezierPath *plug=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(5,49,48,40) xRadius:5 yRadius:5];
    [[[NSGradient alloc] initWithColors:@[rgb(0xe8eeee),rgb(0x899798),rgb(0xe8eeee)]] drawInBezierPath:plug angle:90];
    fill(NSMakeRect(8,53,28,32),3,rgb(0xa5b4b6));
    fill(NSMakeRect(116,3,27,14),4,rgb(0xd4e3e6));
    fill(NSMakeRect(173,3,30,14),4,rgb(0xffbf54));
    NSBezierPath *rim=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(36,10,200,116) xRadius:21 yRadius:21];
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow=[NSShadow new];shadow.shadowBlurRadius=5;shadow.shadowOffset=NSMakeSize(0,-2);
    shadow.shadowColor=[NSColor.blackColor colorWithAlphaComponent:.38];[shadow set];
    [rgb(0x233437) setFill];[rim fill];[NSGraphicsContext restoreGraphicsState];
    [[[NSGradient alloc] initWithColors:@[rgb(0x526567),rgb(0xc9d8da),rgb(0x526568),rgb(0x99afb0)]]
        drawInBezierPath:rim angle:28];
    fill(NSMakeRect(38,12,196,112),19,rgb(0x17292f));
    fill(NSMakeRect(44,18,184,100),14,rgb(0x041015));
    NSBezierPath *screen=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(47,21,178,94) xRadius:11 yRadius:11];
    [screen addClip];
    [[[NSGradient alloc] initWithStartingColor:rgb(0x031217) endingColor:rgb(0x092b31)] drawInBezierPath:screen angle:70];
    NSBezierPath *grid=[NSBezierPath bezierPath];
    for(int x=56;x<225;x+=16){[grid moveToPoint:NSMakePoint(x,21)];[grid lineToPoint:NSMakePoint(x,115)];}
    for(int y=28;y<115;y+=16){[grid moveToPoint:NSMakePoint(47,y)];[grid lineToPoint:NSMakePoint(225,y)];}
    [rgb(0x164249) setStroke];grid.lineWidth=.65;[grid stroke];
    NSPoint points[]={{53,76},{78,76},{92,59},{107,73},{123,38},{144,98},{161,59},{175,76},{210,76}};
    NSBezierPath *pulse=[NSBezierPath bezierPath];
    [pulse moveToPoint:points[0]];
    for(int i=1;i<9;i++)[pulse lineToPoint:points[i]];
    pulse.lineWidth=3.6;pulse.lineJoinStyle=NSLineJoinStyleRound;pulse.lineCapStyle=NSLineCapStyleRound;
    [rgb(0x7bffe0) setStroke];[pulse stroke];
    fill(NSMakeRect(205,71,10,10),5,rgb(0xffc34e));
    [NSGraphicsContext restoreGraphicsState];
}
@end

@interface KMRecordingRow:NSTableRowView @end
@implementation KMRecordingRow
- (NSBackgroundStyle)interiorBackgroundStyle {return NSBackgroundStyleNormal;}
- (void)drawSelectionInRect:(NSRect)dirty {
    NSRect frame=NSInsetRect(self.bounds,2,1);
    fill(frame,9,kmAdaptive(0xc3defa,0x394859));
    if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast){
        [kmBlue() setStroke];
        [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:9 yRadius:9] stroke];
    }
}
- (void)drawSeparatorInRect:(NSRect)dirty {
    if(!self.selected)fill(NSMakeRect(12,NSHeight(self.bounds)-.5,MAX(0,NSWidth(self.bounds)-24),.5),0,NSColor.separatorColor);
}
@end

// Keep the primary action legible over the meter card, even in inactive windows.
@interface KMPrimaryButton:NSButton
@property BOOL handlesReturn;
@end
@implementation KMPrimaryButton
// A default-button key equivalent adds a rectangular system bezel to the pill.
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if(self.handlesReturn && self.enabled && !self.hiddenOrHasHiddenAncestor &&
       !(event.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagOption|
                                NSEventModifierFlagControl|NSEventModifierFlagShift)) &&
       [event.charactersIgnoringModifiers isEqual:@"\r"]) {
        [self performClick:nil];
        return YES;
    }
    return [super performKeyEquivalent:event];
}
- (NSRect)focusRingMaskBounds {return NSInsetRect(self.bounds,1,2);}
- (void)drawFocusRingMask {
    NSRect pill=self.focusRingMaskBounds;
    CGFloat radius=NSHeight(pill)/2;
    [[NSBezierPath bezierPathWithRoundedRect:pill xRadius:radius yRadius:radius] fill];
}
- (void)drawRect:(NSRect)dirty {
    NSRect pill=self.focusRingMaskBounds;
    NSColor *tint=self.highlighted?rgb(0x67b2f6):rgb(0x99ccff);
    fill(pill,NSHeight(pill)/2,self.enabled?tint:[tint colorWithAlphaComponent:.45]);
    [super drawRect:dirty];
}
@end
static KMPrimaryButton *kmPrimaryButton(NSString *title,id target,SEL action) {
    KMPrimaryButton *b=[KMPrimaryButton buttonWithTitle:title target:target action:action];
    b.bordered=NO;
    b.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
    b.contentTintColor=rgb(0x082e4b);
    b.font=[NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    return b;
}
static void kmIdentity(NSView *card,BOOL compact,BOOL connected,NSString *detail) {
    CGFloat x=compact?26:40,y=compact?14:35;
    NSColor *status=connected?kmAdaptive(0x007654,0x21cf94):kmSecondary();
    place(card,glyph(@"circle.fill",compact?11:14,status),x,y+5,16,16);
    place(card,text(connected?@"Connected":@"Disconnected",compact?15:18,NSFontWeightMedium,kmMeterText()),x+23,y,195,26);
    place(card,text(@"KM003C",compact?29:46,NSFontWeightBold,kmMeterText()),x,y+(compact?25:39),230,compact?36:59);
    NSTextField *label=text(detail,compact?14:18,NSFontWeightRegular,kmSecondary());
    label.toolTip=detail;
    place(card,label,x,y+(compact?64:102),compact?185:300,25);
}
static void kmSummaryCard(NSView *root,NSString *identity,NSDictionary *summary,NSUInteger count){
    KMHomePanel *hero=[KMHomePanel new];hero.meterCard=YES;
    place(root,hero,22,14,-22,116);
    kmIdentity(hero,YES,YES,identity);
    place(hero,panel([kmSecondary() colorWithAlphaComponent:.36],0),225,22,1,-22);
    place(hero,glyph(@"internaldrive",22,kmMeterText()),251,42,30,30);
    NSString *title=[NSString stringWithFormat:@"%@ recording%@",summary[@"recordings"]?:@(count),count==1?@"":@"s"];
    place(hero,text(title,17,NSFontWeightSemibold,kmMeterText()),295,18,-170,25);
    place(hero,text(summary[@"size"]?:@"—",18,NSFontWeightMedium,kmMeterText()),295,45,-170,25);
    place(hero,text(@"Sample data",13,NSFontWeightRegular,kmSecondary()),295,73,-170,20);
    place(hero,[KMMeterArt new],-21,13,150,88);
}
