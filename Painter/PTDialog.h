/* PTDialog - small modal forms built from field descriptions */
#import <AppKit/AppKit.h>

NSDictionary *PTIntField(NSString *key, NSString *label, int value, int min, int max);
NSDictionary *PTBoolField(NSString *key, NSString *label, BOOL value);
NSDictionary *PTPopupField(NSString *key, NSString *label, NSArray *items, int sel);
NSDictionary *PTTextField(NSString *key, NSString *label, NSString *value);

@interface PTDialog : NSObject
{
  NSPanel *panel;
  NSMutableDictionary *controls;
  NSArray *fields;
}
/* returns key -> NSNumber (int/bool/popup index) or NSString, nil on cancel */
+ (NSDictionary *) runTitle: (NSString *)title message: (NSString *)msg
                     fields: (NSArray *)fields;
@end
