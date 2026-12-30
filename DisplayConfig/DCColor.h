/* DCColor - brightness and colour.
 *
 * Hardware (changes the monitor itself):
 *   DDC/CI through ddcutil (external monitors: brightness VCP 0x10,
 *   contrast VCP 0x12) and the kernel backlight (laptop panels; set
 *   through logind, so no root is needed).
 * Software (changes the picture sent to the monitor):
 *   brightness, contrast, gamma and colour temperature.  X11: CRTC gamma
 *   ramps.  Wayland: the dc-gamma helper (wlr-gamma-control, or the
 *   Hyprland colour matrix: brightness and temperature only).
 *
 * Slow calls run on one worker thread; requests for the same control are
 * coalesced, so dragging a slider only sends the latest value.
 */
#import <Foundation/Foundation.h>

@class DCOutput;

typedef enum { DCHWNone = 0, DCHWBacklight, DCHWDDC } DCHWKind;

@interface DCHardware : NSObject
{
@public
  NSString *output;          /* output name */
  DCHWKind kind;
  NSString *device;          /* backlight name / i2c bus number */
  NSString *monitor;         /* ddcutil "MFG:MODEL:SERIAL" */
  int brightness, maxBrightness;
  int contrast, maxContrast; /* maxContrast 0 = unsupported */
  NSString *error;
}
- (NSString *) sourceDescription;
@end

/* software colour settings of one output */
typedef struct {
  double brightness;    /* 0.1 .. 1 */
  double contrast;      /* 0.5 .. 1.5 */
  double gamma;         /* 0.5 .. 2.5 */
  int kelvin;           /* 1500 .. 6500 (6500 = neutral) */
} DCSoftColor;

DCSoftColor DCSoftColorNeutral(void);
BOOL DCSoftColorIsNeutral(DCSoftColor c);
/* channel gains for a colour temperature, 6500 K = 1,1,1 */
void DCKelvinToGains(int kelvin, double gains[3]);

@interface DCColor : NSObject
{
  NSThread *worker;
  NSLock *lock;
  NSMutableDictionary *pending;     /* key -> request */
  BOOL scheduled;
  NSMutableDictionary *soft;        /* output -> NSDictionary */
  NSString *helperPath;
}
+ (DCColor *) sharedColor;

/* ---- hardware: probe runs on the worker; results arrive through
 * [target performSelector: action withObject: NSDictionary name->DCHardware]
 * on the main thread. */
- (void) probeOutputs: (NSArray *)outputs target: (id)t action: (SEL)a;
/* value 0..max; done: [target action: DCHardware] on main thread (error set
 * on failure) */
- (void) setHardware: (DCHardware *)hw brightness: (int)v target: (id)t action: (SEL)a;
- (void) setHardware: (DCHardware *)hw contrast: (int)v target: (id)t action: (SEL)a;
+ (BOOL) haveDDCUtil;
+ (NSString *) ddcInstallHint;

/* ---- software */
- (DCSoftColor) softColorFor: (NSString *)output;
/* stores, then applies on the worker; result string ("" ok, else message)
 * goes to [target action: NSDictionary{output,message,method}] */
- (void) setSoftColor: (DCSoftColor)c for: (NSString *)output
              backend: (NSString *)kind target: (id)t action: (SEL)a;
/* re-apply all stored settings (at launch / after a layout change) */
- (void) reapplyAllForBackend: (NSString *)kind outputs: (NSArray *)outputs;
/* what the software path can do on this backend */
- (BOOL) softSupportsContrastAndGammaForBackend: (NSString *)kind;
- (NSString *) softMethodDescriptionForBackend: (NSString *)kind;
- (NSString *) helperPath;

/* ---- parsers (public for the self-test) */
+ (NSArray *) parseDDCDetect: (NSString *)text;  /* NSDictionaries: bus, connector, monitor */
+ (BOOL) parseVCP: (NSString *)text value: (int *)v max: (int *)m;
+ (NSDictionary *) matchDDC: (NSArray *)displays toOutputs: (NSArray *)outputs;
@end
