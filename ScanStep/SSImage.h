/* SSImage - bitmap helpers.  ScanStep keeps every page as an 8-bit,
 * meshed, alpha-free NSBitmapImageRep with either 1 (gray) or 3 (RGB)
 * samples per pixel; these functions convert to and from that form.
 */
#import <AppKit/AppKit.h>

NSBitmapImageRep *SSNewRep(int w, int h, BOOL color);     /* autoreleased */
BOOL SSRepIsColor(NSBitmapImageRep *r);
/* any rep -> gray8 / rgb8, alpha composited on white.  Returns r itself
   when it is already in normal form. */
NSBitmapImageRep *SSNormalizeRep(NSBitmapImageRep *r);
NSBitmapImageRep *SSRepToGray(NSBitmapImageRep *r);
void SSRepSetDPI(NSBitmapImageRep *r, int dpi);
int SSRepDPI(NSBitmapImageRep *r);                 /* from size, 0 = unknown */
NSBitmapImageRep *SSRotateRep(NSBitmapImageRep *r, int quarterTurnsCW);
NSBitmapImageRep *SSCopyRep(NSBitmapImageRep *r);
NSImage *SSThumbnail(NSBitmapImageRep *r, float maxSide);

/* PNM (for unpaper) */
NSData *SSPNMData(NSBitmapImageRep *r);            /* P5 or P6 */
NSBitmapImageRep *SSRepFromPNM(NSData *d);         /* P1-P6, 8/16 bit */

/* encoders / decoders */
NSData *SSPNGData(NSBitmapImageRep *r);
NSData *SSJPEGData(NSBitmapImageRep *r, float quality);
NSData *SSWebPData(NSBitmapImageRep *r, float quality, BOOL lossless);
NSBitmapImageRep *SSRepFromWebP(NSData *d);
/* PNM, WebP or anything NSBitmapImageRep reads; normalised; nil on error */
NSBitmapImageRep *SSRepFromData(NSData *d);
