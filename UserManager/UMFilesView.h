/* UMFilesView - the "Special Files" tab: a list of the files on the left
 * and an editor for the selected one on the right. */
#import <AppKit/AppKit.h>
#import "UMModel.h"
#import "UMFiles.h"
#import "UMUI.h"

@interface UMFilesView : NSObject
{
  NSView *view;
  UMDatabase *db;
  NSTableView *fileTable;
  UMFlippedView *editor;
  NSTextField *titleLabel, *pathLabel, *summaryLabel, *statusLabel;
  NSButton *saveButton, *revertButton;
  UMSpecialFile *current;
  NSString *original;       /* text on disk, nil = absent */
  BOOL denied;

  /* editors */
  NSTextView *textView, *previewView;
  NSButton *existsSwitch, *systemSwitch;
  NSTableView *listTable;
  NSMutableArray *listRows;     /* NSMutableDictionary: name, listed, note */
  NSTextField *addField, *searchField;
  NSArray *motdScripts;
  NSMutableDictionary *motdChanges;
  NSMutableArray *defsRows;     /* NSMutableArray [key, value, origValue] */
  NSMutableArray *services;     /* UMParseServices items */
  NSArray *serviceRows;         /* filtered UMService */
}
- (id) initWithFrame: (NSRect)r database: (UMDatabase *)db;
- (NSView *) view;
- (void) reload;
- (void) selectPath: (NSString *)path;
- (UMSpecialFile *) current;
/* edited contents (nil = the file is to be removed) */
- (NSString *) editedText;
- (BOOL) isDirty;
- (BOOL) save;
/* self-test hooks */
- (NSTextView *) textView;
- (void) setListed: (BOOL)flag name: (NSString *)n;
- (void) setExists: (BOOL)flag;
- (void) setLoginDef: (NSString *)key value: (NSString *)v;
- (void) addService: (NSString *)name port: (NSString *)port proto: (NSString *)proto
            aliases: (NSString *)aliases comment: (NSString *)c;
- (void) removeServiceNamed: (NSString *)name proto: (NSString *)proto;
- (void) setMotdScript: (NSString *)name enabled: (BOOL)flag;
- (NSString *) preview;
/* ask to save unsaved changes; NO = the user cancelled */
- (BOOL) confirmLeave;
@end
