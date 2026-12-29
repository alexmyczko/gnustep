/* GVGraphView - interactive view of a GVGraph (vector) or a bitmap
   rendering of it, with zoom, selection, panning, tooltips, URLs,
   node dragging (pinning) and edge creation by dragging. */

#import <AppKit/AppKit.h>
#import "GVGraph.h"

@class GVGraphView;

@protocol GVGraphViewDelegate
- (void) graphView: (GVGraphView *)v selectionChanged: (GVObject *)o;
@optional
- (void) graphView: (GVGraphView *)v doubleClicked: (GVObject *)o at: (NSPoint)gp;
- (void) graphView: (GVGraphView *)v connect: (GVObject *)tail to: (GVObject *)head;
- (BOOL) graphViewCanMoveNodes: (GVGraphView *)v;
- (void) graphView: (GVGraphView *)v moveNode: (GVObject *)n to: (NSPoint)gp;
- (void) graphViewDeleteSelection: (GVGraphView *)v;
- (NSMenu *) graphView: (GVGraphView *)v menuForObject: (GVObject *)o at: (NSPoint)gp;
- (void) graphView: (GVGraphView *)v zoomBy: (float)factor;
@end

typedef enum { GVRenderVector = 0, GVRenderBitmap = 1 } GVRenderMode;

@interface GVGraphView : NSView
{
  GVGraph *graph;
  NSImage *bitmap;
  float bitmapDPI;
  GVRenderMode mode;
  float scale;
  GVObject *selection;
  id delegate;
  NSString *message;   /* shown when there is no graph */
  /* interaction */
  int dragMode;        /* 0 none, 1 pan, 2 connect, 3 move */
  NSPoint dragStart, dragCur;
  GVObject *dragObject;
  BOOL showGrid;
}
- (void) setGraph: (GVGraph *)g;
- (GVGraph *) graph;
- (void) setBitmap: (NSImage *)img dpi: (float)dpi;
- (void) setRenderMode: (GVRenderMode)m;
- (GVRenderMode) renderMode;
- (void) setScale: (float)s;
- (float) scale;
- (void) setSelection: (GVObject *)o;
- (GVObject *) selection;
- (void) setDelegate: (id)d;
- (void) setMessage: (NSString *)m;
- (void) setShowGrid: (BOOL)f;
- (BOOL) showGrid;
- (NSPoint) graphPointForViewPoint: (NSPoint)p;
- (NSPoint) viewPointForGraphPoint: (NSPoint)p;
- (NSRect) viewRectForGraphRect: (NSRect)r;
- (NSSize) graphSize;           /* in points, including margins */
- (void) scrollToObject: (GVObject *)o;
- (float) fitScaleForSize: (NSSize)s;
@end
