/* PTFilters - colour and filter operations on a layer region */
#import "PTImage.h"

void PTFilterInvert(PTLayer *l, PTRect r);
void PTFilterDesaturate(PTLayer *l, PTRect r);
void PTFilterBrightnessContrast(PTLayer *l, PTRect r, int brightness, int contrast);
void PTFilterHueSaturation(PTLayer *l, PTRect r, int hue, int sat, int light);
void PTFilterPosterize(PTLayer *l, PTRect r, int levels);
void PTFilterThreshold(PTLayer *l, PTRect r, int level, PTPixel dark, PTPixel light);
void PTFilterBlur(PTLayer *l, PTRect r, int radius);
void PTFilterSharpen(PTLayer *l, PTRect r, int amount);
void PTFilterPixelate(PTLayer *l, PTRect r, int size);
void PTFilterOutline(PTLayer *l, PTRect r, PTPixel color, BOOL diagonal);
void PTFilterNoise(PTLayer *l, PTRect r, int amount, BOOL mono);
void PTFilterReplaceColor(PTLayer *l, PTRect r, PTPixel from, PTPixel to, int tol);
/* dither: 0 none, 1 Floyd-Steinberg, 2 ordered (Bayer 8x8) */
void PTFilterReduceToPalette(PTLayer *l, PTRect r, const PTPixel *pal, int n,
                             int dither);

/* median cut over the opaque pixels; returns number of colours written */
int PTMedianCut(const PTPixel *px, int n, int maxColors, PTPixel *out);
/* nearest-colour mapping into idx (values offset by base); with
 * skipTransparent, pixels with alpha < 128 map to index 0 */
void PTMapToPalette(const PTPixel *px, int n, const PTPixel *pal, int npal,
                    unsigned char *idx, int base, BOOL skipTransparent);
int PTCountColors(const PTPixel *px, int n);
