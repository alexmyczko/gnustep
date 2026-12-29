/* Data sources for the NSTableViews used by EthTool. */
#import <AppKit/AppKit.h>

/* Key/value rows ("section", "key", "value", optional "edit",
   "editable", "param"). Column identifiers map to row keys. */
@interface KVSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
  NSMutableArray *rows;
}
- (void) setRows: (NSArray *)r;
- (NSMutableArray *) rows;
- (NSString *) textForCopy;
@end

/* Offload feature rows; toggling calls the delegate. */
@interface FeatureSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
  NSMutableArray *rows;
  id controller;          /* not retained */
}
- (void) setController: (id)c;
- (void) setRows: (NSArray *)r;
- (NSArray *) rows;
@end

@interface NSObject (FeatureSourceController)
- (void) featureSource: (FeatureSource *)src
            setFeature: (NSString *)name
                    on: (BOOL)on;
@end

/* NIC statistics with per-second rate and filtering. */
@interface StatsSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
  NSMutableArray *all;        /* "key", "value" (NSString), "rate" */
  NSMutableArray *shown;
  NSMutableDictionary *previous;
  NSDate *previousDate;
  NSString *filter;
  BOOL hideZero;
}
- (void) update: (NSArray *)parsedRows;
- (void) reset;
- (void) setFilter: (NSString *)f;
- (void) setHideZero: (BOOL)flag;
- (NSUInteger) totalCount;
- (NSString *) textForCopy;
@end
