/* DCLayoutView - the arrangement canvas: monitors as rectangles scaled to
 * their logical size; drag to move (edges snap, a dropped monitor is
 * glued to its nearest neighbour), click to select.  Disabled monitors
 * sit in a tray along the bottom; double-click one to turn it on. */
#import <AppKit/AppKit.h>

@class DCOutput, DCLayoutView;

@protocol DCLayoutViewDelegate
- (void) layoutView: (DCLayoutView *)v didSelect: (DCOutput *)o;
- (void) layoutViewDidMove: (DCLayoutView *)v;
- (void) layoutView: (DCLayoutView *)v enable: (DCOutput *)o;
@end

@interface DCLayoutView : NSView
{
  NSArray *outputs;
  DCOutput *selected, *dragging;
  BOOL useScale;
  id delegate;
  NSString *message;
  /* drag state: transform fixed during a drag */
  double factor;
  NSPoint origin;            /* view point of logical 0,0 */
  NSPoint grabOffset;        /* logical */
  NSPoint downPoint;
  BOOL moved;
  NSString *flash;           /* identify highlight */
}
- (void) setOutputs: (NSArray *)o;
- (void) setSelected: (DCOutput *)o;
- (DCOutput *) selected;
- (void) setUseScale: (BOOL)s;
- (void) setDelegate: (id)d;
- (void) setMessage: (NSString *)m;    /* shown instead of the layout */
- (void) setFlash: (NSString *)name;
/* exposed for the self-test */
- (NSRect) viewRectFor: (DCOutput *)o;
- (DCOutput *) outputAtPoint: (NSPoint)p;
/* glue o to its nearest neighbour if it touches nothing */
+ (void) glue: (DCOutput *)o among: (NSArray *)outputs useScale: (BOOL)s;
@end
