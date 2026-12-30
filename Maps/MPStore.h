/* MPStore — recents; persisted as a property list */
#import <Foundation/Foundation.h>
@class MPPlace;

extern NSString *MPStoreChangedNotification;

@interface MPStore : NSObject
{
  NSMutableArray *recents;
  NSMutableDictionary *legacy;   /* unknown keys from older versions, written back as-is */
  NSString *path;
}
+ (MPStore *)shared;
- (NSArray *)recents;
- (void)addRecent:(MPPlace *)p;
- (void)addRecentSearch:(NSString *)q;
- (void)clearRecents;
- (void)save;
@end
