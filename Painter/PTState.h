/* PTState - the shared painting state: current tool, colours, brush,
 * tool options and the palette.  Panels and canvases observe
 * PTStateChangedNotification. */
#import <AppKit/AppKit.h>
#import "PTImage.h"

typedef enum {
  PTToolPencil = 0, PTToolBrush, PTToolEraser, PTToolSpray,
  PTToolLine, PTToolRect, PTToolEllipse, PTToolFill,
  PTToolGradient, PTToolPicker, PTToolSelect, PTToolMove,
  PTToolHand, PTToolZoom, PTToolCount
} PTTool;

extern NSString *PTStateChangedNotification;
extern NSString *PTPaletteChangedNotification;

NSString *PTToolName(int tool);
NSString *PTToolKey(int tool);   /* single-letter shortcut */

NSColor *PTColorFromPixel(PTPixel p);
PTPixel PTPixelFromColor(NSColor *c);
PTPixel PTPixelFromHex(NSString *s);   /* #rrggbb or #rrggbbaa */

@interface PTState : NSObject
{
@public
  int tool;
  PTPixel fg, bg;
  int size;            /* brush diameter 1..64 */
  int shape;           /* PTBrushShape */
  int opacity;         /* percent 1..100 */
  int fade;            /* soft brush edge, percent 0..100 */
  BOOL filled;         /* rect / ellipse */
  int tolerance;       /* fill, 0..255 */
  BOOL contiguous;
  BOOL sampleMerged;   /* fill and picker look at all layers */
  int mirror;          /* bit0 X, bit1 Y */
  int sprayDensity;    /* dots per tick */
  BOOL gradientDithered, gradientRadial;
  BOOL customUseColor;
  PTLayer *customBrush;
  PTPixel palette[256];
  int paletteCount;
  int paletteMark;     /* palette index last picked, -1 none */
}
+ (PTState *) shared;
- (void) changed;            /* post notification + save */
- (void) paletteChanged;
- (void) setTool: (int)t;
- (void) setFG: (PTPixel)p;
- (void) setBG: (PTPixel)p;
- (void) swapColors;
- (void) setCustomBrush: (PTLayer *)l;
- (int) nearestPaletteIndex: (PTPixel)p;
- (void) setPalette: (const PTPixel *)p count: (int)n;
- (NSArray *) presetNames;
- (void) loadPreset: (NSString *)name;
- (NSString *) gplString: (NSString *)name;
- (BOOL) loadGPLString: (NSString *)s;
- (void) save;
@end
