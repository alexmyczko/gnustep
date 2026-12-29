/* GPPlotView - shows the rendered preview image and provides gnuplot-like
 * mouse interaction: coordinate readout, rubber-band zoom, wheel zoom,
 * right-click unzoom, drag-rotate for 3D plots, double-click to place a
 * label.
 */
#import <AppKit/AppKit.h>

@interface NSObject (GPPlotViewDelegate)
- (void) plotView: (id)v readout: (NSString *)text;
- (void) plotView: (id)v zoomX: (double)x1 : (double)x2 y: (double)y1 : (double)y2;
- (void) plotViewUnzoom: (id)v;
- (void) plotView: (id)v rotateBy: (NSSize)delta finished: (BOOL)done;
- (void) plotView: (id)v addLabelAtX: (double)x y: (double)y;
- (void) plotViewDidResize: (id)v;
@end

@interface GPPlotView : NSView
{
  NSImage *image;
  NSDictionary *geometry;
  id delegate;
  BOOL is3D;
  double xlog, ylog;     /* log base, 0 = linear */
  BOOL dragging;
  NSPoint dragStart, dragNow, lastRot;
  NSString *message;
  BOOL busy;
}
- (void) setDelegate: (id)d;
- (void) setImage: (NSImage *)img geometry: (NSDictionary *)g;
- (NSImage *) image;
- (void) setIs3D: (BOOL)flag;
- (void) setLogX: (double)xb logY: (double)yb;
- (void) setMessage: (NSString *)msg;
- (void) setBusy: (BOOL)flag;
- (BOOL) dataPointForViewPoint: (NSPoint)p x: (double *)x y: (double *)y
                             x2: (double *)x2 y2: (double *)y2;
- (NSDictionary *) geometry;
@end
