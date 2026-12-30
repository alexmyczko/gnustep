/* DCOutput - model of one monitor (output) and its modes.
 * Geometry follows the compositor/X server convention: x,y are the
 * top-left corner in logical pixels, y grows downwards.
 */
#import <Foundation/Foundation.h>

@interface DCMode : NSObject <NSCopying>
{
@public
  int width, height;
  double refresh;           /* Hz, 0 = unknown */
  BOOL preferred, current;
  BOOL remembered;          /* from an earlier query, not listed now */
  NSString *xid;            /* X11 mode id "0x46" */
  NSString *name;           /* X11 mode name "1920x1080" */
}
+ (DCMode *) width: (int)w height: (int)h refresh: (double)r;
- (NSString *) sizeString;       /* "1920 × 1080" */
- (NSString *) refreshString;    /* "59.95 Hz" */
- (BOOL) sameSizeAs: (DCMode *)m;
- (BOOL) isEqualToMode: (DCMode *)m;
@end

@interface DCOutput : NSObject <NSCopying>
{
@public
  NSString *name, *desc, *make, *model, *serial;
  int mmWidth, mmHeight;
  BOOL connected, enabled;
  NSMutableArray *modes;      /* DCMode */
  DCMode *mode;               /* selected (pending) mode, may be nil */
  int x, y;
  int rotation;               /* 0, 90, 180, 270 (counter-clockwise) */
  BOOL flipX, flipY;          /* flipY: X11 only */
  double scale;               /* Wayland */
  BOOL adaptiveSync, hasAdaptiveSync;
  BOOL primary;               /* X11 */
  NSString *mirrorOf;         /* X11 --same-as, nil = none */
  /* X11 extras for software gamma */
  double xBrightness;
  double xGamma[3];
}
- (NSString *) displayName;   /* "HDMI-A-1 – HannStar HC281UPB" */
/* pixel size of the current mode after rotation (no scaling) */
- (NSSize) pixelSize;
/* logical size: pixelSize / scale (useScale NO: X11) */
- (NSSize) logicalSizeWithScale: (BOOL)useScale;
- (NSArray *) sizes;          /* unique DCModes by size, best rate each */
- (NSArray *) modesWithSize: (DCMode *)m;  /* sorted by refresh desc */
- (DCMode *) preferredMode;
- (BOOL) isInternal;          /* eDP / LVDS / DSI */
/* wl transform string: normal, 90, flipped-270 ... */
- (NSString *) wlTransform;
- (void) setWlTransform: (NSString *)t;
/* profiles */
- (NSDictionary *) settingsDictionary;
- (void) applySettingsDictionary: (NSDictionary *)d;
/* returns YES if layout-relevant settings differ */
- (BOOL) differsFrom: (DCOutput *)o;
@end

/* helpers on arrays of outputs */
NSArray *DCDeepCopy(NSArray *outputs);
DCOutput *DCFindOutput(NSArray *outputs, NSString *name);
/* move all enabled, non-mirrored outputs so the top-left is 0,0 */
void DCNormalizePositions(NSArray *outputs, BOOL useScale);
/* place output o to the right of the rightmost enabled one */
void DCPlaceRightmost(NSArray *outputs, DCOutput *o, BOOL useScale);
