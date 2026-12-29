/* PTPaint - raster drawing primitives used by the tools.
 *
 * A stroke works against a "base" copy of the layer taken at mouse-down
 * plus a coverage mask, so each pixel is painted at most once per stroke:
 * a 50% brush dragged over itself stays at 50%, and shape tools can redraw
 * their preview from the base on every mouse move. */
#import "PTImage.h"

typedef enum { PTShapeRound = 0, PTShapeSquare, PTShapeCustom } PTBrushShape;

typedef struct {
  PTPixel *px;            /* layer being painted */
  const PTPixel *base;    /* layer contents at stroke start */
  unsigned char *mask;    /* per-pixel coverage for this stroke (or NULL) */
  int w, h;
  PTRect clip;            /* selection or whole layer */
  PTPixel color;
  int opacity;            /* 0..255 */
  BOOL erase;
  int mirror;             /* bit 0: mirror X, bit 1: mirror Y */
  int size;               /* brush diameter */
  int shape;              /* PTBrushShape */
  int fade;               /* 0 hard .. 100 fully soft edge (round brush) */
  PTLayer *custom;        /* custom brush (PTShapeCustom) */
  BOOL customUseColor;    /* paint the custom brush's alpha with color */
  PTRect dirty;           /* grows as pixels are touched */
} PTPaintCtx;

void PTPaintPlot(PTPaintCtx *c, int x, int y);          /* one pixel, mirrored */
void PTPaintStamp(PTPaintCtx *c, int x, int y);         /* brush, mirrored */
void PTPaintLine(PTPaintCtx *c, int x0, int y0, int x1, int y1);
void PTPaintRect(PTPaintCtx *c, int x0, int y0, int x1, int y1, BOOL filled);
void PTPaintEllipse(PTPaintCtx *c, int x0, int y0, int x1, int y1, BOOL filled);
void PTPaintSpray(PTPaintCtx *c, int x, int y, int radius, int dots);
/* flood fill; sample is the buffer that decides the region (layer or merged) */
void PTPaintFill(PTPaintCtx *c, const PTPixel *sample, int x, int y,
                 int tolerance, BOOL contiguous);
/* gradient fg->bg along p0->p1; dithered uses an 8x8 Bayer matrix;
 * radial makes it circular around p0 */
void PTPaintGradient(PTPaintCtx *c, PTPixel a, PTPixel b,
                     int x0, int y0, int x1, int y1,
                     BOOL dithered, BOOL radial);
