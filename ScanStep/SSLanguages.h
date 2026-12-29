/* SSLanguages - Tesseract languages: what is installed (traineddata
 * files) and everything Debian packages (apt-cache search), so missing
 * ones can be offered with an "apt install" hint.  Nothing is installed
 * by the app itself.
 */
#import <Foundation/Foundation.h>

extern NSString *SSLanguagesChangedNotification;

@interface SSLanguage : NSObject
{
@public
  NSString *code;      /* "deu", "chi_sim", "script/Latin" */
  NSString *name;      /* "German" */
  NSString *package;   /* "tesseract-ocr-deu", nil for local files */
  BOOL installed;
}
- (NSString *) code;
- (NSString *) name;
- (NSString *) package;
- (BOOL) isInstalled;
- (BOOL) isScript;
@end

@interface SSLanguages : NSObject
+ (NSString *) tessdataDir;
+ (NSArray *) installedCodes;
/* all known languages; first call starts a background apt-cache query
   and posts SSLanguagesChangedNotification when it is done */
+ (NSArray *) all;
+ (void) refresh;
+ (SSLanguage *) languageForCode: (NSString *)c;
+ (NSString *) aptCommandForCodes: (NSArray *)codes;
@end
