/* MPUI — colours, fonts and drawing helpers */
#import <AppKit/AppKit.h>

typedef enum { MPWeightRegular = 400, MPWeightMedium = 500, MPWeightSemibold = 600,
               MPWeightBold = 700 } MPWeight;

NSFont *MPFont(CGFloat size, MPWeight w);
NSColor *MPHex(unsigned int rgb);
NSColor *MPHexA(unsigned int rgb, CGFloat a);

NSColor *MPAccent(void);        /* cobalt accent #3366CC, used on the map (routes, location) */
/* UI colours: thin wrappers around the AppKit system colours so the
   sidebar and controls follow the active GNUstep theme */
NSColor *MPLabel(void);         /* controlTextColor */
NSColor *MPSecondary(void);     /* darkGrayColor */
NSColor *MPTertiary(void);      /* grayColor */
NSColor *MPSeparator(void);     /* controlShadowColor */
NSColor *MPFill(void);          /* controlHighlightColor (pressed rows) */
NSColor *MPCard(void);          /* windowBackgroundColor */

/* system UI font (Helvetica on a stock NeXT/GNUstep setup) */
NSFont *MPUIFont(CGFloat size, BOOL bold);
/* glyph from MPGlyphs rendered into an image, for NSButton / NSButtonCell */
NSImage *MPGlyphImage(NSString *glyph, CGFloat size, NSColor *c);
/* draws a standard AppKit button (NSButtonCell) into r of view v */
void MPDrawButton(NSRect r, NSView *v, NSString *title, NSImage *img, NSCellImagePosition pos,
                  BOOL pressed, BOOL on, BOOL enabled, NSFont *f);

NSBezierPath *MPRoundPath(NSRect r, CGFloat radius);
void MPFillRound(NSRect r, CGFloat radius, NSColor *c);
void MPStrokeRound(NSRect r, CGFloat radius, NSColor *c, CGFloat w);
void MPDrawSoftShadow(NSRect r, CGFloat radius, CGFloat strength);
void MPDrawCard(NSRect r, CGFloat radius);   /* shadow + white rounded card */

NSDictionary *MPAttrs(NSFont *f, NSColor *c);
CGFloat MPTextWidth(NSString *s, NSFont *f);
NSString *MPTruncate(NSString *s, NSFont *f, CGFloat width);
/* draws single-line text, baseline-independent: p is the top-left in a flipped view */
CGFloat MPDrawText(NSString *s, NSPoint p, NSFont *f, NSColor *c, CGFloat maxWidth);
void MPDrawTextCentered(NSString *s, NSRect r, NSFont *f, NSColor *c);
CGFloat MPWrappedHeight(NSString *s, NSFont *f, CGFloat width);
void MPDrawWrapped(NSString *s, NSRect r, NSFont *f, NSColor *c);

void MPDrawImageFill(NSImage *img, NSRect r, CGFloat radius); /* aspect-fill, clipped */
