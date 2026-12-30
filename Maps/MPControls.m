#import "MPControls.h"
#import "MPUI.h"

#define BS 26.0

@implementation MPButtonGroup
+ (CGFloat)buttonSize { return BS; }

- (id)initWithFrame:(NSRect)f target:(id)t
{
  if ((self = [super initWithFrame:f])) { buttons = [NSMutableArray new]; target = t; }
  return self;
}
- (void)dealloc { [buttons release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }

- (void)addGlyph:(NSString *)g action:(SEL)a tip:(NSString *)tip
{
  NSButton *b = [[[NSButton alloc] initWithFrame:NSMakeRect(0, BS * [buttons count], BS, BS)] autorelease];
  [b setButtonType:NSMomentaryPushInButton];
  [b setImage:MPGlyphImage(g, 16, nil)];
  [b setImagePosition:NSImageOnly];
  [b setTarget:target]; [b setAction:a];
  if (tip) [b setToolTip:tip];
  [buttons addObject:b];
  [self addSubview:b];
  [self setFrameSize:NSMakeSize(BS, BS * [buttons count])];
}
- (NSButton *)buttonAt:(int)i { return (i >= 0 && i < (int)[buttons count]) ? [buttons objectAtIndex:i] : nil; }
- (void)setActive:(int)i
{
  NSUInteger k;
  for (k = 0; k < [buttons count]; k++)
    {
      NSButton *b = [buttons objectAtIndex:k];
      [b setButtonType:(int)k == i ? NSOnOffButton : NSMomentaryPushInButton];
      [b setState:(int)k == i ? NSOnState : NSOffState];
    }
}
- (void)setGlyph:(NSString *)g at:(int)i { [[self buttonAt:i] setImage:MPGlyphImage(g, 16, nil)]; }
@end

@implementation MPPillButton
- (id)initWithTitle:(NSString *)t glyph:(NSString *)g target:(id)tg action:(SEL)a
{
  if ((self = [super initWithFrame:NSMakeRect(0, 0, 100, 24)]))
    {
      [self setButtonType:NSMomentaryPushInButton];
      [self setTitle:t];
      [self setFont:MPUIFont(0, NO)];
      if (g) { [self setImage:MPGlyphImage(g, 14, nil)]; [self setImagePosition:NSImageLeft]; }
      [self setTarget:tg]; [self setAction:a];
      [self sizeToFitTitle];
    }
  return self;
}
- (void)setTitle:(NSString *)t { [super setTitle:t]; [self sizeToFitTitle]; }
- (void)setFilled:(BOOL)f { }
- (void)sizeToFitTitle
{
  NSRect f = [self frame];
  CGFloat cx = NSMidX(f);
  CGFloat w = MPTextWidth([self title], [self font] ? [self font] : MPUIFont(0, NO)) + 24 + ([self image] ? 20 : 0);
  f.size = NSMakeSize(ceil(w), 24);
  f.origin.x = round(cx - f.size.width / 2);
  [self setFrame:f];
}
@end
