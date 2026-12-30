#import "MPListView.h"
#import "MPUI.h"
#import "MPGlyphs.h"
#include <math.h>


@implementation MPItem
+ (MPItem *)type:(MPItemType)t { MPItem *i = [[MPItem new] autorelease]; i->type = t; i->selectedIndex = -1; return i; }
+ (MPItem *)title:(NSString *)t subtitle:(NSString *)s
{ MPItem *i = [self type:MPItemTitle]; i->title = [t copy]; i->subtitle = [s copy]; return i; }
+ (MPItem *)section:(NSString *)t link:(NSString *)l
{ MPItem *i = [self type:MPItemSection]; i->title = [t copy]; i->detail = [l copy]; return i; }
+ (MPItem *)row:(NSString *)t subtitle:(NSString *)s glyph:(NSString *)g color:(NSColor *)c
{
  MPItem *i = [self type:MPItemRow];
  i->title = [t copy]; i->subtitle = [s copy]; i->glyph = [g copy]; i->color = [c retain];
  return i;
}
+ (MPItem *)note:(NSString *)t { MPItem *i = [self type:MPItemNote]; i->title = [t copy]; return i; }
+ (MPItem *)text:(NSString *)t { MPItem *i = [self type:MPItemText]; i->title = [t copy]; return i; }
+ (MPItem *)detail:(NSString *)label value:(NSString *)v link:(BOOL)l
{ MPItem *i = [self type:MPItemDetail]; i->title = [label copy]; i->subtitle = [v copy]; i->link = l; return i; }
+ (MPItem *)button:(NSString *)t { MPItem *i = [self type:MPItemButton]; i->title = [t copy]; return i; }
+ (MPItem *)spacer:(int)h { MPItem *i = [self type:MPItemSpacer]; i->tag = h; return i; }
- (MPItem *)target:(id)t action:(SEL)a object:(id)o
{ target = t; action = a; [object autorelease]; object = [o retain]; return self; }
- (void)dealloc
{
  [title release]; [subtitle release]; [detail release]; [glyph release]; [accessory release];
  [footer release]; [color release]; [textColor release]; [image release]; [chips release];
  [object release]; [values release]; [lines release];
  [super dealloc];
}
@end

@interface MPListView (Private)
- (void)layout;
@end

#define HP 8.0       /* horizontal padding */

static NSFont *F(CGFloat s) { return MPUIFont(s, NO); }
static NSFont *B(CGFloat s) { return MPUIFont(s, YES); }

static BOOL chipsHaveSubtitles(MPItem *it)
{
  NSEnumerator *e = [it->chips objectEnumerator];
  NSDictionary *c;
  while ((c = [e nextObject])) if ([c objectForKey:@"subtitle"]) return YES;
  return NO;
}

@implementation MPListView

- (id)initWithFrame:(NSRect)f
{
  if ((self = [super initWithFrame:f])) { items = [NSMutableArray new]; pressedSub = -1; }
  return self;
}
- (void)dealloc { [items release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (NSArray *)items { return items; }
- (CGFloat)contentHeight { return contentHeight; }

/* ---------- measuring ---------- */

- (CGFloat)heightOf:(MPItem *)it width:(CGFloat)W
{
  CGFloat iw = W - HP * 2;
  switch (it->type)
    {
    case MPItemTitle:
      {
        CGFloat tw = iw - (it->closeButton ? 28 : 0);
        CGFloat h = 10 + MPWrappedHeight(it->title, B(15), tw);
        if ([it->subtitle length]) h += 2 + MPWrappedHeight(it->subtitle, F(12), tw);
        if ([it->detail length]) h += 2 + 16;
        return h + 8;
      }
    case MPItemSection: return 30;
    case MPItemRow:
      if (it->wrapTitle)
        return MAX(36, 10 + MPWrappedHeight(it->title, F(12), iw - 26 - 24) + ([it->subtitle length] ? 14 : 0));
      return [it->subtitle length] ? 36 : 24;
    case MPItemChips:
      {
        int per = it->tag > 0 ? it->tag : 4;
        int rows = (int)(([it->chips count] + per - 1) / per);
        return rows * (52 + (chipsHaveSubtitles(it) ? 14 : 0) + 4) + 4;
      }
    case MPItemActions: return 50;
    case MPItemText:
      {
        CGFloat h = MPWrappedHeight(it->title, F(12), iw);
        if (it->footer) h += 26;
        return h + 10;
      }
    case MPItemImage:
      {
        if (!it->image) return 0;
        NSSize s = [it->image size];
        CGFloat h = s.width > 0 ? iw * s.height / s.width : 160;
        return MIN(MAX(h, 100), 200) + 10;
      }
    case MPItemDetail:
      return 20 + MPWrappedHeight(it->subtitle, F(12), iw - (it->glyph ? 22 : 0)) + 6;
    case MPItemHours:
      return it->expanded ? 38 + 7 * 16 + 4 : 38;
    case MPItemRoute: return [it->footer length] ? 76 : 62;
    case MPItemStep:
      return MAX(36, (it->detail ? 24 : 10) + MPWrappedHeight(it->title, F(12), iw - 36) + 8);
    case MPItemNote:
      return 14 + MPWrappedHeight(it->title, F(10), iw);
    case MPItemButton: return 32;
    case MPItemSpacer: return it->tag;
    case MPItemElevation: return 84;
    case MPItemSegments: return 32;
    }
  return 0;
}

- (NSScrollView *)scroller { return [self enclosingScrollView]; }

/* size ourselves to the clip view: full width, at least its height */
- (void)fitToClip
{
  NSView *clip = [self superview];
  if (!clip) return;
  NSSize cs = [clip bounds].size;
  CGFloat W = cs.width;
  if (W != laidOutWidth) { laidOutWidth = W; [self reload]; return; }
  NSSize want = NSMakeSize(W, MAX(contentHeight, cs.height));
  if (!NSEqualSizes([self frame].size, want)) [super setFrameSize:want];
}

- (void)layout
{
  NSView *clip = [self superview];
  CGFloat W = clip ? [clip bounds].size.width : [self bounds].size.width, y = 0;
  NSEnumerator *e = [items objectEnumerator];
  MPItem *it;
  while ((it = [e nextObject]))
    {
      if (it->cachedW != W) { it->cachedH = [self heightOf:it width:W]; it->cachedW = W; }
      it->frame = NSMakeRect(0, y, W, it->cachedH);
      y += it->cachedH;
    }
  contentHeight = y + 8;
  laidOutWidth = W;
  [self fitToClip];
}

- (void)setItems:(NSArray *)a keepOffset:(BOOL)keep
{
  NSPoint keepAt = [self visibleRect].origin;
  [items setArray:a];
  pressed = nil;
  [self layout];
  [self scrollPoint:keep ? keepAt : NSZeroPoint];
  [self setNeedsDisplay:YES];
}
- (void)setItems:(NSArray *)a { [self setItems:a keepOffset:NO]; }
- (void)reload
{
  NSEnumerator *e = [items objectEnumerator];
  MPItem *it;
  while ((it = [e nextObject])) it->cachedW = 0;
  [self layout];
  [self setNeedsDisplay:YES];
}
- (void)scrollToTop { [self scrollPoint:NSZeroPoint]; }
- (void)scrollItemVisible:(MPItem *)it { [self scrollRectToVisible:NSInsetRect(it->frame, 0, -6)]; }

/* ---------- drawing ---------- */

static void drawLine(NSRect f, CGFloat inset)
{
  [[NSColor controlShadowColor] set];
  NSRectFill(NSMakeRect(f.origin.x + inset, NSMaxY(f) - 1, f.size.width - inset - HP, 1));
}

static void drawRowGlyph(MPItem *it, NSRect ir)
{
  if (it->image) { MPDrawImageFill(it->image, ir, 0); return; }
  if (!it->glyph) return;
  [MPGlyphs draw:it->glyph inRect:NSInsetRect(ir, 1, 1) color:it->color ? it->color : MPSecondary()];
}

- (void)drawItem:(MPItem *)it index:(NSUInteger)idx next:(MPItem *)next
{
  NSRect f = it->frame;
  CGFloat iw = f.size.width - HP * 2, x = HP;
  BOOL isPressed = (pressed == it);
  it->nhit = 0;
  switch (it->type)
    {
    case MPItemTitle:
      {
        CGFloat tw = iw - (it->closeButton ? 28 : 0);
        CGFloat y = f.origin.y + 10;
        CGFloat th = MPWrappedHeight(it->title, B(15), tw);
        MPDrawWrapped(it->title, NSMakeRect(x, y, tw, th), B(15), MPLabel());
        y += th + 2;
        if ([it->subtitle length])
          {
            CGFloat sh = MPWrappedHeight(it->subtitle, F(12), tw);
            MPDrawWrapped(it->subtitle, NSMakeRect(x, y, tw, sh), F(12), MPSecondary());
            y += sh + 2;
          }
        if ([it->detail length])
          MPDrawText(it->detail, NSMakePoint(x, y), B(12), it->textColor ? it->textColor : MPSecondary(), tw);
        if (it->closeButton)
          {
            NSRect c = NSMakeRect(NSMaxX(f) - HP - 22, f.origin.y + 8, 22, 22);
            MPDrawButton(c, self, nil, MPGlyphImage(it->accessory ? it->accessory : @"xmark", 12, nil), NSImageOnly,
                         isPressed && pressedSub == 0, NO, YES, nil);
            it->hit[0] = c; it->nhit = 1;
          }
        drawLine(f, HP);
        break;
      }
    case MPItemSection:
      {
        MPDrawText(it->title, NSMakePoint(x, f.origin.y + 10), B(12), MPLabel(), iw - 90);
        if (it->detail)
          {
            CGFloat w = MPTextWidth(it->detail, F(11)) + 16;
            NSRect br = NSMakeRect(NSMaxX(f) - HP - w, f.origin.y + 6, w, 20);
            MPDrawButton(br, self, it->detail, nil, NSNoImage, isPressed && pressedSub == 0, NO, YES, F(11));
            it->hit[0] = br; it->nhit = 1;
          }
        NSDrawGroove(NSMakeRect(x, NSMaxY(f) - 2, iw, 2), NSMakeRect(x, NSMaxY(f) - 2, iw, 2));
        break;
      }
    case MPItemRow:
      {
        if (it->selected) { [[NSColor selectedControlColor] set]; NSRectFill(f); }
        else if (isPressed && pressedSub < 0) { [MPFill() set]; NSRectFill(f); }
        CGFloat d = 16;
        drawRowGlyph(it, NSMakeRect(x, NSMidY(f) - d / 2, d, d));
        CGFloat tx = x + d + 8;
        CGFloat right = NSMaxX(f) - HP;
        if (it->accessory)
          {
            NSRect ar = NSMakeRect(right - 18, NSMidY(f) - 9, 18, 18);
            if ([it->accessory isEqual:@"caret-right"])
              [MPGlyphs draw:it->accessory inRect:NSInsetRect(ar, 4, 4) color:MPSecondary()];
            else
              MPDrawButton(ar, self, nil, MPGlyphImage(it->accessory, 10, nil), NSImageOnly,
                           isPressed && pressedSub == 0, NO, YES, nil);
            it->hit[0] = ar; it->nhit = 1;
            right -= 24;
          }
        if (it->detail)
          {
            CGFloat w = MPTextWidth(it->detail, F(11));
            MPDrawText(it->detail, NSMakePoint(right - w, NSMidY(f) - ([it->subtitle length] ? 14 : 7)), F(11), MPSecondary(), 0);
            right -= w + 6;
          }
        NSColor *tc = it->textColor ? it->textColor : (it->disabled ? MPTertiary() : MPLabel());
        if (it->wrapTitle)
          {
            CGFloat th = MPWrappedHeight(it->title, F(12), right - tx);
            CGFloat top = NSMidY(f) - (th + ([it->subtitle length] ? 14 : 0)) / 2;
            MPDrawWrapped(it->title, NSMakeRect(tx, top, right - tx, th), F(12), tc);
            if ([it->subtitle length])
              MPDrawText(it->subtitle, NSMakePoint(tx, top + th), F(10), MPSecondary(), right - tx);
          }
        else if ([it->subtitle length])
          {
            MPDrawText(it->title, NSMakePoint(tx, NSMidY(f) - 15), F(12), tc, right - tx);
            MPDrawText(it->subtitle, NSMakePoint(tx, NSMidY(f) + 1), F(10), MPSecondary(), right - tx);
          }
        else
          MPDrawText(it->title, NSMakePoint(tx, NSMidY(f) - 8), F(12), tc, right - tx);
        if (next && next->type == MPItemRow) drawLine(f, tx);
        break;
      }
    case MPItemChips:
      {
        int per = it->tag > 0 ? it->tag : 4;
        BOOL subs = chipsHaveSubtitles(it);
        CGFloat gap = 4, cw = (iw - gap * (per - 1)) / per, ch = 52, rowh = ch + (subs ? 14 : 0) + 4;
        NSUInteger i;
        for (i = 0; i < [it->chips count] && i < 12; i++)
          {
            NSDictionary *c = [it->chips objectAtIndex:i];
            NSRect br = NSMakeRect(x + (i % per) * (cw + gap), f.origin.y + 4 + (i / per) * rowh, cw, ch);
            NSColor *col = [c objectForKey:@"color"];
            MPDrawButton(br, self, [c objectForKey:@"title"], MPGlyphImage([c objectForKey:@"glyph"], 20, col),
                         NSImageAbove, isPressed && pressedSub == (int)i, NO, YES, F(10));
            NSString *st = [c objectForKey:@"subtitle"];
            if (st) MPDrawTextCentered(st, NSMakeRect(br.origin.x, NSMaxY(br) + 1, cw, 12), F(10), MPSecondary());
            it->hit[i] = br;
          }
        it->nhit = (int)MIN([it->chips count], 12);
        break;
      }
    case MPItemActions:
      {
        NSUInteger n = [it->chips count], i;
        if (!n) break;
        CGFloat gap = 4, bw = (iw - gap * (n - 1)) / n;
        for (i = 0; i < n && i < 12; i++)
          {
            NSDictionary *c = [it->chips objectAtIndex:i];
            NSRect br = NSMakeRect(x + i * (bw + gap), f.origin.y + 4, bw, 42);
            BOOL dis = [[c objectForKey:@"disabled"] boolValue];
            MPDrawButton(br, self, [c objectForKey:@"title"], MPGlyphImage([c objectForKey:@"glyph"], 16, nil),
                         NSImageAbove, isPressed && pressedSub == (int)i, NO, !dis, F(10));
            it->hit[i] = br;
          }
        it->nhit = (int)MIN(n, 12);
        break;
      }
    case MPItemText:
      {
        CGFloat h = MPWrappedHeight(it->title, F(12), iw);
        MPDrawWrapped(it->title, NSMakeRect(x, f.origin.y + 4, iw, h), F(12), MPLabel());
        if (it->footer)
          {
            CGFloat w = MPTextWidth(it->footer, F(11)) + 16;
            NSRect br = NSMakeRect(x, f.origin.y + 8 + h, w, 20);
            MPDrawButton(br, self, it->footer, nil, NSNoImage, isPressed && pressedSub == 0, NO, YES, F(11));
            it->hit[0] = br; it->nhit = 1;
          }
        break;
      }
    case MPItemImage:
      if (it->image)
        {
          NSRect r = NSMakeRect(x, f.origin.y + 4, iw, f.size.height - 8);
          NSDrawGrayBezel(r, r);
          MPDrawImageFill(it->image, NSInsetRect(r, 2, 2), 0);
        }
      break;
    case MPItemDetail:
      {
        if (isPressed && it->link) { [MPFill() set]; NSRectFill(f); }
        MPDrawText(it->title, NSMakePoint(x, f.origin.y + 5), F(10), MPSecondary(), iw);
        CGFloat vw = iw - (it->glyph ? 22 : 0);
        CGFloat h = MPWrappedHeight(it->subtitle, F(12), vw);
        NSColor *vc = it->textColor ? it->textColor : MPLabel();
        MPDrawWrapped(it->subtitle, NSMakeRect(x, f.origin.y + 19, vw, h), F(12), vc);
        if (it->link && !it->glyph)
          {
            /* underline the first line to mark it as a link */
            CGFloat w = MIN(vw, MPTextWidth(it->subtitle, F(12)));
            [vc set]; NSRectFill(NSMakeRect(x, f.origin.y + 19 + 14, w, 1));
          }
        if (it->glyph)
          [MPGlyphs draw:it->glyph inRect:NSMakeRect(NSMaxX(f) - HP - 14, NSMidY(f) - 7, 14, 14) color:MPSecondary()];
        if (next && (next->type == MPItemDetail || next->type == MPItemHours)) drawLine(f, HP);
        break;
      }
    case MPItemHours:
      {
        MPDrawText(@"Hours", NSMakePoint(x, f.origin.y + 5), F(10), MPSecondary(), iw);
        MPDrawText(it->subtitle, NSMakePoint(x, f.origin.y + 19), B(12), it->textColor ? it->textColor : MPLabel(), iw - 30);
        if (it->lines)
          [MPGlyphs draw:(it->expanded ? @"caret-down" : @"caret-right")
                  inRect:NSMakeRect(NSMaxX(f) - HP - 12, f.origin.y + 20, 10, 10) color:MPSecondary()];
        if (it->expanded && it->lines)
          {
            static NSString *dn[] = { @"Monday", @"Tuesday", @"Wednesday", @"Thursday", @"Friday", @"Saturday", @"Sunday" };
            int i, today = ([[NSCalendarDate calendarDate] dayOfWeek] + 6) % 7;
            for (i = 0; i < 7 && i < (int)[it->lines count]; i++)
              {
                CGFloat y = f.origin.y + 38 + i * 16;
                NSFont *ff = i == today ? B(11) : F(11);
                MPDrawText(dn[i], NSMakePoint(x, y), ff, MPLabel(), 90);
                MPDrawText([it->lines objectAtIndex:i], NSMakePoint(x + 90, y), ff, MPLabel(), iw - 90);
              }
          }
        if (next && next->type == MPItemDetail) drawLine(f, HP);
        break;
      }
    case MPItemRoute:
      {
        NSRect card = NSMakeRect(x, f.origin.y + 3, iw, f.size.height - 6);
        if (it->selected) NSDrawWhiteBezel(card, card);
        else
          {
            NSDrawGrayBezel(card, card);
            if (isPressed && pressedSub < 0) { [MPFill() set]; NSRectFill(NSInsetRect(card, 2, 2)); }
          }
        CGFloat cx0 = card.origin.x + 8;
        MPDrawText(it->title, NSMakePoint(cx0, card.origin.y + 6), B(15), MPLabel(), iw - 90);
        MPDrawText(it->subtitle, NSMakePoint(cx0, card.origin.y + 26), F(11), MPSecondary(), iw - 90);
        if ([it->footer length])
          MPDrawText(it->footer, NSMakePoint(cx0, card.origin.y + 42), F(11),
                     it->textColor ? it->textColor : MPLabel(), iw - 20);
        NSRect go = NSMakeRect(NSMaxX(card) - 70, card.origin.y + 8, 62, 22);
        MPDrawButton(go, self, it->detail ? it->detail : @"Steps", nil, NSNoImage,
                     isPressed && pressedSub == 0, NO, YES, F(11));
        it->hit[0] = go; it->nhit = 1;
        break;
      }
    case MPItemStep:
      {
        if (it->selected) { [[NSColor selectedControlColor] set]; NSRectFill(f); }
        else if (isPressed) { [MPFill() set]; NSRectFill(f); }
        [MPGlyphs draw:it->glyph inRect:NSMakeRect(x + 2, f.origin.y + 9, 18, 18) color:MPLabel()];
        CGFloat tx = x + 30;
        if (it->detail) MPDrawText(it->detail, NSMakePoint(tx, f.origin.y + 6), B(12), MPLabel(), iw - 30);
        CGFloat h = MPWrappedHeight(it->title, F(12), iw - 36);
        MPDrawWrapped(it->title, NSMakeRect(tx, f.origin.y + (it->detail ? 22 : 10), iw - 36, h), F(12),
                      it->detail ? MPSecondary() : MPLabel());
        if (next && next->type == MPItemStep) drawLine(f, tx);
        break;
      }
    case MPItemNote:
      {
        CGFloat h = MPWrappedHeight(it->title, F(10), iw);
        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle new] autorelease];
        [ps setAlignment:NSCenterTextAlignment];
        [it->title drawInRect:NSMakeRect(x, f.origin.y + 7, iw, h + 4)
               withAttributes:[NSDictionary dictionaryWithObjectsAndKeys:F(10), NSFontAttributeName,
                                            MPSecondary(), NSForegroundColorAttributeName,
                                            ps, NSParagraphStyleAttributeName, nil]];
        break;
      }
    case MPItemButton:
      {
        NSRect br = NSMakeRect(x, f.origin.y + 4, iw, 24);
        MPDrawButton(br, self, it->title, it->glyph ? MPGlyphImage(it->glyph, 14, nil) : nil, NSImageLeft,
                     isPressed, NO, !it->disabled, F(12));
        break;
      }
    case MPItemSegments:
      {
        NSUInteger n = [it->chips count], i;
        CGFloat sw = iw / MAX(n, 1);
        for (i = 0; i < n && i < 12; i++)
          {
            NSDictionary *c = [it->chips objectAtIndex:i];
            NSRect sr = NSMakeRect(x + i * sw, f.origin.y + 4, sw - (i + 1 < n ? 2 : 0), 24);
            NSString *g = [c objectForKey:@"glyph"];
            MPDrawButton(sr, self, [c objectForKey:@"title"], g ? MPGlyphImage(g, 14, nil) : nil, NSImageLeft,
                         isPressed && pressedSub == (int)i, (int)i == it->selectedIndex, YES, F(11));
            it->hit[i] = sr;
          }
        it->nhit = (int)MIN(n, 12);
        break;
      }
    case MPItemElevation:
      {
        NSRect gr = NSMakeRect(x, f.origin.y + 4, iw, f.size.height - 22);
        NSDrawWhiteBezel(gr, gr);
        const double *v = [it->values bytes];
        NSUInteger n = [it->values length] / sizeof(double), i;
        if (n > 1)
          {
            double mn = v[0], mx = v[0];
            for (i = 1; i < n; i++) { if (v[i] < mn) mn = v[i]; if (v[i] > mx) mx = v[i]; }
            if (mx - mn < 20) { double m = (mx + mn) / 2; mn = m - 10; mx = m + 10; }
            NSRect pr = NSInsetRect(gr, 6, 6);
            NSBezierPath *p = [NSBezierPath bezierPath], *l = [NSBezierPath bezierPath];
            [p moveToPoint:NSMakePoint(pr.origin.x, NSMaxY(pr))];
            for (i = 0; i < n; i++)
              {
                NSPoint q = NSMakePoint(pr.origin.x + pr.size.width * i / (n - 1),
                                        NSMaxY(pr) - (v[i] - mn) / (mx - mn) * pr.size.height);
                [p lineToPoint:q];
                if (i == 0) [l moveToPoint:q]; else [l lineToPoint:q];
              }
            [p lineToPoint:NSMakePoint(NSMaxX(pr), NSMaxY(pr))];
            [p closePath];
            [[NSColor lightGrayColor] set]; [p fill];
            [l setLineWidth:1.5]; [[NSColor darkGrayColor] set]; [l stroke];
          }
        if (it->title)
          MPDrawText(it->title, NSMakePoint(x, NSMaxY(f) - 15), F(10), MPSecondary(), iw);
        break;
      }
    case MPItemSpacer:
      break;
    }
}

- (void)drawRect:(NSRect)r
{
  [[NSColor windowBackgroundColor] set];
  NSRectFill(r);
  NSUInteger i, n = [items count];
  for (i = 0; i < n; i++)
    {
      MPItem *it = [items objectAtIndex:i];
      if (!NSIntersectsRect(it->frame, r)) { if (NSMinY(it->frame) > NSMaxY(r)) break; continue; }
      [self drawItem:it index:i next:(i + 1 < n ? [items objectAtIndex:i + 1] : nil)];
    }
}

/* ---------- events ---------- */

- (MPItem *)itemAt:(NSPoint)q sub:(int *)sub
{
  NSEnumerator *e = [items objectEnumerator];
  MPItem *it;
  while ((it = [e nextObject]))
    if (NSPointInRect(q, it->frame))
      {
        int i;
        *sub = -1;
        for (i = 0; i < it->nhit; i++)
          if (NSPointInRect(q, it->hit[i])) { *sub = i; break; }
        return it;
      }
  return nil;
}

static BOOL clickable(MPItem *it, int sub)
{
  if (!it->target || !it->action || it->disabled) return NO;
  switch (it->type)
    {
    case MPItemChips: case MPItemActions: case MPItemSegments: return sub >= 0;
    case MPItemSection: case MPItemText: return sub >= 0;
    case MPItemTitle: return sub >= 0;
    case MPItemDetail: return it->link;
    case MPItemNote: case MPItemSpacer: case MPItemImage: case MPItemElevation: return NO;
    default: return YES;
    }
}

- (void)mouseDown:(NSEvent *)e
{
  NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
  int sub;
  MPItem *it = [self itemAt:p sub:&sub];
  if (it && clickable(it, sub)) { pressed = it; pressedSub = sub; [self setNeedsDisplay:YES]; }
}

- (void)mouseUp:(NSEvent *)e
{
  NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
  int sub;
  MPItem *it = [self itemAt:p sub:&sub];
  MPItem *was = pressed;
  int wasSub = pressedSub;
  pressed = nil; pressedSub = -1;
  [self setNeedsDisplay:YES];
  if (it && it == was && sub == wasSub && clickable(it, sub))
    {
      it->clicked = sub;
      [[it retain] autorelease];
      [it->target performSelector:it->action withObject:it];
    }
}
@end
