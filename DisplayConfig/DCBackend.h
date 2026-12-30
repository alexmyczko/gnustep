/* DCBackend - talks to the display server.
 *   DCWlrBackend    Wayland (wlroots output management) through wlr-randr
 *   DCXrandrBackend X11 through xrandr
 */
#import <Foundation/Foundation.h>

@interface DCBackend : NSObject
/* kind: @"auto", @"wayland" or @"x11" */
+ (DCBackend *) backendForKind: (NSString *)kind;
+ (BOOL) waylandSession;
- (NSString *) kind;
- (NSString *) title;            /* for the status line */
- (NSString *) programName;      /* wlr-randr / xrandr */
- (NSString *) programPath;      /* nil if not installed */
- (NSString *) installHint;      /* "sudo apt install wlr-randr" */

- (NSArray *) queryOutputs: (NSString **)error;
- (NSArray *) parse: (NSString *)text;
- (NSArray *) argumentsForOutputs: (NSArray *)outputs;
- (BOOL) applyOutputs: (NSArray *)outputs error: (NSString **)error;
/* nil if fine, else a message */
- (NSString *) validateOutputs: (NSArray *)outputs;

/* capabilities */
- (BOOL) usesScale;
- (BOOL) supportsPrimary;
- (BOOL) supportsMirror;
- (BOOL) supportsFlipY;
- (BOOL) supportsAdaptiveSync;
@end

@interface DCWlrBackend : DCBackend
+ (NSString *) compositorName;
- (NSArray *) argumentsForOutputs: (NSArray *)outputs listedIn: (NSArray *)fresh;
@end

@interface DCXrandrBackend : DCBackend
{
  BOOL xwayland;   /* last query came from Xwayland (RANDR Emulation) */
}
- (BOOL) isXwayland;
/* monitor name from an EDID hex dump (descriptor 0xFC), or nil */
+ (NSString *) edidMonitorName: (NSString *)hex;
+ (NSString *) edidManufacturer: (NSString *)hex;
@end
