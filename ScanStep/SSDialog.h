/* SSDialog - small modal forms built from field descriptions */
#import <AppKit/AppKit.h>

NSDictionary *SSIntField(NSString *key, NSString *label, int value, int min, int max);
NSDictionary *SSBoolField(NSString *key, NSString *label, BOOL value);
NSDictionary *SSPopupField(NSString *key, NSString *label, NSArray *items, int sel);
NSDictionary *SSTextField(NSString *key, NSString *label, NSString *value);

@interface SSDialog : NSObject
{
  NSPanel *panel;
  NSMutableDictionary *controls;
  NSArray *fields;
}
/* returns key -> NSNumber (int/bool/popup index) or NSString, nil on cancel */
+ (NSDictionary *) runTitle: (NSString *)title message: (NSString *)msg
                     fields: (NSArray *)fields;
@end
