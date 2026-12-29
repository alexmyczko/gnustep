/* PTDocument - one image window */
#import <AppKit/AppKit.h>
#import "PTImage.h"

@class PTCanvasView;

extern NSString *PTDocumentChangedNotification;  /* layers / size changed */
extern NSString *PTDocumentWillChangeNotification; /* about to modify pixels */

@interface PTDocument : NSDocument
{
  PTImage *image;
  NSMutableData *composite;
  NSWindow *window;
  NSSplitView *split;
  NSScrollView *scroll, *magScroll;
  PTCanvasView *canvas, *magCanvas;
  NSTextField *status, *info;
  NSPopUpButton *zoomPopup;
  PTRect selection;
  /* floating selection (paste / move) */
  PTLayer *floatPix;
  int floatX, floatY;
  NSData *floatBase;
  BOOL showGrid, showTileGrid;
  int tileW, tileH;
  NSTimer *antsTimer;
  int antsPhase;
}
+ (PTDocument *) currentDocument;
- (PTImage *) image;
- (PTPixel *) compositePixels;
- (NSWindow *) window;
- (PTCanvasView *) canvas;
- (void) becameActive;
- (PTCanvasView *) magnifier;
- (NSArray *) canvases;

- (void) imageChanged: (PTRect)dirty;   /* pixels changed */
- (void) structureChanged;              /* size / layers changed */
- (void) layersChanged;                 /* layer properties changed */
- (void) pushUndo: (NSString *)actionName;
- (void) setStatus: (NSString *)s;
- (void) updateStatus;
- (void) updateZoomPopup;

- (PTRect) selection;
- (void) setSelection: (PTRect)r;
- (PTRect) paintClip;
- (int) antsPhase;

- (BOOL) hasFloat;
- (PTRect) floatRect;
- (void) liftSelection;                 /* selection (or layer) -> float */
- (void) moveFloatBy: (int)dx : (int)dy;
- (void) anchorFloat;
- (void) floatLayer: (PTLayer *)l atX: (int)x y: (int)y;

- (BOOL) showGrid;
- (BOOL) showTileGrid;
- (int) tileWidth;
- (int) tileHeight;

/* layer operations used by the Layers panel */
- (void) selectLayer: (int)i;
- (void) setLayer: (int)i visible: (BOOL)v;
- (void) setLayer: (int)i name: (NSString *)n;
- (void) setLayer: (int)i opacity: (int)o;
- (void) setLayer: (int)i mode: (int)m;

/* actions (menus) */
- (void) newLayer: (id)sender;
- (void) duplicateLayer: (id)sender;
- (void) deleteLayer: (id)sender;
- (void) raiseLayer: (id)sender;
- (void) lowerLayer: (id)sender;
- (void) mergeDown: (id)sender;
- (void) flattenImage: (id)sender;
@end
