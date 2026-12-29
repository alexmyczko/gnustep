/* PTFormats - reading and writing image files.
 * PNG/TIFF/JPEG go through NSBitmapImageRep; BMP, GIF and PCX have their
 * own codecs (GNUstep 0.32 can't write them); .painter is the native
 * layered format (a property list holding one PNG per layer). */
#import <Foundation/Foundation.h>
#import "PTImage.h"

/* returns nil and sets *err on failure */
PTImage *PTReadImageData(NSData *data, NSString *ext, NSString **err);
/* flattened formats write the composite; palette is used when an indexed
 * format needs more than 256 colours mapped down */
NSData *PTWriteImageData(PTImage *img, NSString *ext, NSString **err);

NSData *PTPNGDataForLayer(PTLayer *l);
PTLayer *PTLayerFromBitmapData(NSData *d);
BOOL PTFormatIsLayered(NSString *ext);
NSArray *PTWritableExtensions(void);
NSArray *PTReadableExtensions(void);
