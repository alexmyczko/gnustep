#import "TableSources.h"

static NSInteger rowCount(NSArray *a) { return a ? (NSInteger)[a count] : 0; }

/* ------------------------------------------------------------------ */
@implementation KVSource

- (void) dealloc
{
  [rows release];
  [super dealloc];
}

- (void) setRows: (NSArray *)r
{
  NSMutableArray *m = [[NSMutableArray alloc] initWithArray: r];
  [rows release];
  rows = m;
}

- (NSMutableArray *) rows
{
  return rows;
}

- (NSString *) textForCopy
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [rows objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    {
      NSString *sec = [d objectForKey: @"section"];
      if ([sec length])
        [s appendFormat: @"[%@] ", sec];
      [s appendFormat: @"%@: %@\n", [d objectForKey: @"key"],
         [d objectForKey: @"value"]];
    }
  return s;
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return rowCount(rows);
}

- (id) tableView: (NSTableView *)tv
objectValueForTableColumn: (NSTableColumn *)col
             row: (NSInteger)row
{
  return [[rows objectAtIndex: row] objectForKey: [col identifier]];
}

- (void) tableView: (NSTableView *)tv
    setObjectValue: (id)value
    forTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  NSMutableDictionary *d = [rows objectAtIndex: row];
  NSString *v = [[value description] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceCharacterSet]];
  if (![[col identifier] isEqual: @"edit"]
      || ![[d objectForKey: @"editable"] boolValue])
    return;
  if ([v length] == 0 || [v isEqualToString: [d objectForKey: @"value"]])
    [d removeObjectForKey: @"edit"];
  else
    [d setObject: v forKey: @"edit"];
}

- (BOOL) tableView: (NSTableView *)tv
shouldEditTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  return [[col identifier] isEqual: @"edit"]
    && [[[rows objectAtIndex: row] objectForKey: @"editable"] boolValue];
}

- (void) tableView: (NSTableView *)tv
   willDisplayCell: (id)cell
    forTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  NSDictionary *d = [rows objectAtIndex: row];
  if ([cell respondsToSelector: @selector(setTextColor:)])
    {
      if ([[col identifier] isEqual: @"edit"])
        [cell setTextColor: [d objectForKey: @"edit"]
                ? [NSColor colorWithCalibratedRed: 0.0 green: 0.35
                                             blue: 0.75 alpha: 1.0]
                : [NSColor controlTextColor]];
      else if ([[col identifier] isEqual: @"section"])
        [cell setTextColor: [NSColor darkGrayColor]];
      else
        [cell setTextColor: [NSColor controlTextColor]];
    }
}

@end

/* ------------------------------------------------------------------ */
@implementation FeatureSource

- (void) dealloc
{
  [rows release];
  [super dealloc];
}

- (void) setController: (id)c
{
  controller = c;
}

- (void) setRows: (NSArray *)r
{
  NSMutableArray *m = [[NSMutableArray alloc] initWithArray: r];
  [rows release];
  rows = m;
}

- (NSArray *) rows
{
  return rows;
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return rowCount(rows);
}

- (id) tableView: (NSTableView *)tv
objectValueForTableColumn: (NSTableColumn *)col
             row: (NSInteger)row
{
  NSDictionary *d = [rows objectAtIndex: row];
  NSString *ident = [col identifier];

  if ([ident isEqual: @"on"])
    return [d objectForKey: @"on"];
  if ([ident isEqual: @"name"])
    return [[d objectForKey: @"level"] intValue] > 0
      ? [@"      " stringByAppendingString: [d objectForKey: @"name"]]
      : [d objectForKey: @"name"];
  return [d objectForKey: ident];
}

- (void) tableView: (NSTableView *)tv
    setObjectValue: (id)value
    forTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  NSDictionary *d = [rows objectAtIndex: row];
  if (![[col identifier] isEqual: @"on"]
      || [[d objectForKey: @"fixed"] boolValue])
    return;
  [controller featureSource: self
                 setFeature: [d objectForKey: @"name"]
                         on: [value boolValue]];
}

- (BOOL) tableView: (NSTableView *)tv
shouldEditTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  return [[col identifier] isEqual: @"on"]
    && ![[[rows objectAtIndex: row] objectForKey: @"fixed"] boolValue];
}

- (void) tableView: (NSTableView *)tv
   willDisplayCell: (id)cell
    forTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  BOOL fixed = [[[rows objectAtIndex: row] objectForKey: @"fixed"] boolValue];
  if ([[col identifier] isEqual: @"on"])
    [cell setEnabled: !fixed];
  else if ([cell respondsToSelector: @selector(setTextColor:)])
    [cell setTextColor: fixed ? [NSColor disabledControlTextColor]
                              : [NSColor controlTextColor]];
}

@end

/* ------------------------------------------------------------------ */
@implementation StatsSource

- (id) init
{
  if ((self = [super init]) != nil)
    {
      all = [NSMutableArray new];
      shown = [NSMutableArray new];
      previous = [NSMutableDictionary new];
    }
  return self;
}

- (void) dealloc
{
  [all release];
  [shown release];
  [previous release];
  [previousDate release];
  [filter release];
  [super dealloc];
}

- (void) refilter
{
  NSEnumerator *e = [all objectEnumerator];
  NSDictionary *d;
  [shown removeAllObjects];
  while ((d = [e nextObject]) != nil)
    {
      if (hideZero && [[d objectForKey: @"value"] isEqualToString: @"0"])
        continue;
      if ([filter length]
          && [[d objectForKey: @"key"] rangeOfString: filter
                options: NSCaseInsensitiveSearch].location == NSNotFound)
        continue;
      [shown addObject: d];
    }
}

- (void) reset
{
  [all removeAllObjects];
  [previous removeAllObjects];
  [previousDate release];
  previousDate = nil;
  [self refilter];
}

- (void) update: (NSArray *)parsedRows
{
  NSDate *now = [NSDate date];
  NSTimeInterval dt = previousDate
    ? [now timeIntervalSinceDate: previousDate] : 0.0;
  NSMutableDictionary *current = [NSMutableDictionary dictionary];
  NSEnumerator *e = [parsedRows objectEnumerator];
  NSDictionary *r;

  [all removeAllObjects];
  while ((r = [e nextObject]) != nil)
    {
      NSString *key = [r objectForKey: @"key"];
      NSString *val = [r objectForKey: @"value"];
      NSString *old = [previous objectForKey: key];
      NSString *rate = @"";

      if (old != nil && dt > 0.05)
        {
          long long delta = [val longLongValue] - [old longLongValue];
          if (delta != 0)
            rate = [NSString stringWithFormat: @"%.1f", delta / dt];
        }
      [current setObject: val forKey: key];
      [all addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        key, @"key", val, @"value", rate, @"rate", nil]];
    }
  [previous setDictionary: current];
  [previousDate release];
  previousDate = [now retain];
  [self refilter];
}

- (void) setFilter: (NSString *)f
{
  ASSIGN(filter, f);
  [self refilter];
}

- (void) setHideZero: (BOOL)flag
{
  hideZero = flag;
  [self refilter];
}

- (NSUInteger) totalCount
{
  return [all count];
}

- (NSString *) textForCopy
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [shown objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    [s appendFormat: @"%@: %@\n", [d objectForKey: @"key"],
       [d objectForKey: @"value"]];
  return s;
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return rowCount(shown);
}

- (id) tableView: (NSTableView *)tv
objectValueForTableColumn: (NSTableColumn *)col
             row: (NSInteger)row
{
  return [[shown objectAtIndex: row] objectForKey: [col identifier]];
}

- (BOOL) tableView: (NSTableView *)tv
shouldEditTableColumn: (NSTableColumn *)col
               row: (NSInteger)row
{
  return NO;
}

@end
