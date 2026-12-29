/* PTCanvasView - zoomable, editable view of a PTDocument's image */
#import <AppKit/AppKit.h>
#import "PTPaint.h"

@class PTDocument;

@interface PTCanvasView : NSView
{
  PTDocument *doc;          /* not retained */
  float zoom;
  BOOL isMagnifier;
  /* current drag */
  BOOL tracking;
  int dragTool, button;
  int sx, sy, lx, ly;       /* start / last image point */
  int lastPaintX, lastPaintY;
  NSMutableData *base;      /* active layer at stroke start */
  NSMutableData *mask;
  PTRect shapeDirty;        /* area touched by the last shape preview */
  NSTimer *sprayTimer;
  NSPoint panStart, panOrigin;
  BOOL spaceDown;
  int hoverX, hoverY;
  BOOL hoverIn;
}
- (id) initWithFrame: (NSRect)f document: (PTDocument *)d magnifier: (BOOL)mag;
- (void) detach;
- (float) zoom;
- (void) setZoom: (float)z;
- (void) setZoom: (float)z aroundImagePoint: (NSPoint)ip;
- (void) zoomIn: (id)sender;
- (void) zoomOut: (id)sender;
- (void) zoomFit: (id)sender;
- (void) updateFrameSize;
- (void) centerOnImagePoint: (NSPoint)ip;
- (NSRect) viewRectForImageRect: (PTRect)r;
- (NSPoint) imagePointForViewPoint: (NSPoint)p;   /* fractional */
- (PTRect) visibleImageRect;
- (void) invalidateImageRect: (PTRect)r;
- (BOOL) hoverPoint: (int *)x : (int *)y;
- (void) setHoverFromWindowPoint: (NSPoint)wp;
- (void) cancelStroke;
- (void) resetHover;
+ (NSArray *) zoomLevels;
@end
