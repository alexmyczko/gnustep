/* SSPageViews - thumbnail strip and zoomable page view of a document */
#import <AppKit/AppKit.h>

@class SSPageStrip;

@interface NSObject (SSPageStripDelegate)
- (void) pageStrip: (SSPageStrip *)s didSelect: (int)index;
- (void) pageStrip: (SSPageStrip *)s movePage: (int)from to: (int)to;
@end

@interface SSPageStrip : NSView
{
  NSArray *pages;        /* SSPage */
  int selected;
  int dragFrom;
  id delegate;
}
- (void) setDelegate: (id)d;
- (void) setPages: (NSArray *)p;
- (void) setSelected: (int)i;
- (int) selected;
- (int) indexAtPoint: (NSPoint)p;
- (NSRect) rectForIndex: (int)i;
@end

@interface SSPageView : NSView
{
  NSBitmapImageRep *rep;
  NSImage *image;
  float zoom;            /* 0 = fit width */
  NSString *badge;       /* e.g. "PREVIEW" drawn in a corner */
}
- (void) setImageRep: (NSBitmapImageRep *)r;
- (NSBitmapImageRep *) imageRep;
- (void) setZoom: (float)z;
- (float) zoom;
- (float) effectiveZoom;
- (void) setBadge: (NSString *)b;
- (void) updateSize;
@end
