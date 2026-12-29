/* PTImage - the pixel model of Painter.app.
 * Pixels are 8-bit RGBA, non-premultiplied, packed into a uint32_t so
 * that the bytes in memory are R,G,B,A (little-endian hosts). */
#import <Foundation/Foundation.h>

typedef uint32_t PTPixel;

#define PTR(p) ((int)((p) & 0xff))
#define PTG(p) ((int)(((p) >> 8) & 0xff))
#define PTB(p) ((int)(((p) >> 16) & 0xff))
#define PTA(p) ((int)(((p) >> 24) & 0xff))

static inline PTPixel PTMakePixel(int r, int g, int b, int a)
{
  return (PTPixel)(r & 0xff) | ((PTPixel)(g & 0xff) << 8)
    | ((PTPixel)(b & 0xff) << 16) | ((PTPixel)(a & 0xff) << 24);
}

static inline int PTClamp255(int v) { return v < 0 ? 0 : (v > 255 ? 255 : v); }

/* src-over of a non-premultiplied colour, src alpha scaled by op/255 */
PTPixel PTBlendOver(PTPixel dst, PTPixel src, int op);
/* reduce alpha of dst by op/255 of the way to transparent */
PTPixel PTErase(PTPixel dst, int op);
/* squared RGBA distance, used by fill tolerance and palette matching */
int PTColorDistance(PTPixel a, PTPixel b);
NSString *PTHexForPixel(PTPixel p);

typedef enum {
  PTBlendNormal = 0, PTBlendMultiply, PTBlendScreen, PTBlendAdd,
  PTBlendDarken, PTBlendLighten, PTBlendDifference, PTBlendOverlay,
  PTBlendCount
} PTBlendMode;
NSString *PTBlendModeName(int mode);

/* integer pixel rectangle; empty when w or h <= 0 */
typedef struct { int x, y, w, h; } PTRect;
static inline PTRect PTMakeRect(int x, int y, int w, int h)
{ PTRect r; r.x = x; r.y = y; r.w = w; r.h = h; return r; }
static inline BOOL PTRectIsEmpty(PTRect r) { return r.w <= 0 || r.h <= 0; }
PTRect PTIntersectRect(PTRect a, PTRect b);
PTRect PTUnionRect(PTRect a, PTRect b);
PTRect PTRectFromPoints(int x0, int y0, int x1, int y1);

@interface PTLayer : NSObject <NSCopying>
{
  NSString *name;
  BOOL visible;
  int opacity;         /* 0..255 */
  int mode;            /* PTBlendMode */
  int width, height;
  NSMutableData *data;
}
- (id) initWithWidth: (int)w height: (int)h;
- (id) initWithWidth: (int)w height: (int)h pixels: (const PTPixel *)px;
- (int) width;
- (int) height;
- (PTPixel *) pixels;
- (NSMutableData *) data;
- (void) setData: (NSData *)d width: (int)w height: (int)h;
- (NSString *) name;
- (void) setName: (NSString *)n;
- (BOOL) visible;
- (void) setVisible: (BOOL)v;
- (int) opacity;
- (void) setOpacity: (int)o;
- (int) mode;
- (void) setMode: (int)m;
- (void) fill: (PTPixel)p rect: (PTRect)r;
/* sub-image copy and paste */
- (PTLayer *) copyRect: (PTRect)r;
- (void) drawLayer: (PTLayer *)src atX: (int)x y: (int)y over: (BOOL)over;
@end

@interface PTImage : NSObject <NSCopying>
{
  int width, height;
  NSMutableArray *layers;  /* index 0 = bottom */
  int active;
}
- (id) initWithWidth: (int)w height: (int)h background: (PTPixel)bg;
- (int) width;
- (int) height;
- (NSMutableArray *) layers;
- (int) layerCount;
- (PTLayer *) layerAtIndex: (int)i;
- (PTLayer *) activeLayer;
- (int) activeIndex;
- (void) setActiveIndex: (int)i;
- (PTRect) bounds;

/* composite the visible layers in rect into out (a width*height buffer) */
- (void) compositeRect: (PTRect)r into: (PTPixel *)dest;
- (PTLayer *) flattened;

/* layer management */
- (PTLayer *) addLayerNamed: (NSString *)n above: (int)idx;
- (void) removeLayerAtIndex: (int)i;
- (void) moveLayerFrom: (int)from to: (int)to;
- (BOOL) mergeDown: (int)i;
- (void) flatten;

/* whole-image geometry (applies to every layer) */
- (void) resizeCanvasTo: (int)w : (int)h offsetX: (int)ox y: (int)oy;
- (void) scaleTo: (int)w : (int)h smooth: (BOOL)smooth;
- (void) flipHorizontal;
- (void) flipVertical;
- (void) rotate: (int)quarterTurnsCW;
- (void) cropTo: (PTRect)r;
@end

/* geometry helpers on single layers, also used by PTImage */
PTLayer *PTScaleLayer(PTLayer *l, int w, int h, BOOL smooth);
PTLayer *PTRotateLayer(PTLayer *l, int quarterTurnsCW);
void PTFlipLayer(PTLayer *l, BOOL horizontal);
