/* SSSane - Objective-C wrapper over the SANE C API.
 *
 * Options are read dynamically from the backend's descriptors, so any
 * scanner's options (including backend specific ones) can be shown and
 * edited.  Option get/set happens on the main thread; a scan runs on a
 * worker thread and reports back on the main thread.
 */
#import <Foundation/Foundation.h>
#include <sane/sane.h>

@class NSBitmapImageRep;

extern NSString *SSScannerOptionsChangedNotification;  /* object: scanner */

@interface SSScanOption : NSObject
{
@public
  int index;
  NSString *name, *title, *desc;
  SANE_Value_Type type;
  SANE_Unit unit;
  int size;               /* bytes */
  int cap;
  SANE_Constraint_Type constraintType;
  double min, max, quant;
  NSArray *words;         /* NSNumber */
  NSArray *strings;       /* NSString */
  NSString *group;
}
- (NSString *) name;
- (NSString *) title;
- (NSString *) desc;
- (NSString *) group;
- (SANE_Value_Type) type;
- (SANE_Unit) unit;
- (int) count;            /* number of values (arrays have > 1) */
- (BOOL) isActive;
- (BOOL) isSettable;
- (BOOL) isAdvanced;
- (BOOL) canAuto;
- (SANE_Constraint_Type) constraintType;
- (double) min;
- (double) max;
- (double) quant;
- (NSArray *) words;
- (NSArray *) strings;
- (NSString *) unitString;
@end

@class SSScanner;

@protocol SSScannerDelegate
/* fraction 0..1, or -1 when the length is unknown (hand scanner) */
- (void) scanner: (SSScanner *)s progress: (double)fraction;
- (void) scanner: (SSScanner *)s didScanImage: (NSBitmapImageRep *)rep
             dpi: (int)dpi;
/* nil error = normal end */
- (void) scanner: (SSScanner *)s didFinishWithError: (NSString *)err;
@end

@interface SSScanner : NSObject
{
  SANE_Handle handle;
  NSString *deviceName;
  NSMutableArray *options;
  id delegate;
  volatile BOOL scanning, cancelled;
  BOOL batch;
  int scanDPI;
}
/* sane_init once; returns array of dictionaries name/vendor/model/type */
+ (NSArray *) devices;
+ (NSString *) statusString: (SANE_Status)st;

- (id) initWithDevice: (NSString *)name error: (NSString **)err;
- (NSString *) deviceName;
- (void) close;

- (NSArray *) options;           /* SSScanOption, without groups */
- (NSArray *) groups;            /* group titles in order */
- (SSScanOption *) optionNamed: (NSString *)n;
- (void) reloadOptions;

/* NSNumber (bool/int/fixed as double), NSString, or NSArray for arrays */
- (id) valueOfOption: (SSScanOption *)o;
- (id) valueNamed: (NSString *)n;
/* returns nil on success, or an error message.  Posts the options
   notification when the backend asks for a reload. */
- (NSString *) setValue: (id)v forOption: (SSScanOption *)o;
- (NSString *) setValue: (id)v named: (NSString *)n;
- (NSString *) setAutoOption: (SSScanOption *)o;
- (NSString *) pressButton: (SSScanOption *)o;

/* convenience: all settable values, for saving in the defaults */
- (NSDictionary *) settings;
- (void) applySettings: (NSDictionary *)d;

/* scanning; batch = keep scanning until the feeder is empty */
- (BOOL) isScanning;
- (void) scanWithDelegate: (id)d batch: (BOOL)b;
- (void) cancel;
@end
