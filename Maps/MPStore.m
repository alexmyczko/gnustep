#import "MPStore.h"
#import "MPPlace.h"

NSString *MPStoreChangedNotification = @"MPStoreChangedNotification";

static NSMutableArray *placesFrom(NSArray *a)
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [a objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]))
    if ([d isKindOfClass:[NSDictionary class]]) [r addObject:[MPPlace fromPlist:d]];
  return r;
}
static NSArray *plistFrom(NSArray *a)
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [a objectEnumerator];
  MPPlace *p;
  while ((p = [e nextObject])) [r addObject:[p plist]];
  return r;
}

@implementation MPStore
+ (MPStore *)shared
{
  static MPStore *s;
  if (!s) s = [MPStore new];
  return s;
}

- (id)init
{
  if ((self = [super init]))
    {
      NSArray *p = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES);
      NSString *dir = [[p count] ? [p objectAtIndex:0]
                       : [NSHomeDirectory() stringByAppendingPathComponent:@"GNUstep/Library"]
                       stringByAppendingPathComponent:@"Maps"];
      NSString *over = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLibraryDir"];
      if (over) dir = over;
      [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES
                                                 attributes:nil error:NULL];
      path = [[dir stringByAppendingPathComponent:@"Library.plist"] retain];
      NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:path];
      /* keep keys written by older versions (favourites, guides, home, work) untouched */
      legacy = [(d ? d : [NSDictionary dictionary]) mutableCopy];
      [legacy removeObjectsForKeys:[NSArray arrayWithObject:@"recents"]];
      recents = [placesFrom([d objectForKey:@"recents"]) retain];
    }
  return self;
}

- (void)save
{
  NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:legacy];
  [d setObject:plistFrom(recents) forKey:@"recents"];
  [d writeToFile:path atomically:YES];
  [[NSNotificationCenter defaultCenter] postNotificationName:MPStoreChangedNotification object:self];
}

- (NSArray *)recents { return recents; }

- (NSUInteger)indexIn:(NSArray *)a of:(MPPlace *)p
{
  NSUInteger i;
  for (i = 0; i < [a count]; i++)
    if ([[a objectAtIndex:i] isSameAs:p]) return i;
  return NSNotFound;
}

- (void)addRecent:(MPPlace *)p
{
  if (!p) return;
  NSUInteger i = [self indexIn:recents of:p];
  if (i != NSNotFound) [recents removeObjectAtIndex:i];
  [recents insertObject:p atIndex:0];
  while ([recents count] > 30) [recents removeLastObject];
  [self save];
}

- (void)addRecentSearch:(NSString *)q
{
  NSUInteger i;
  for (i = 0; i < [recents count]; i++)
    {
      MPPlace *r = [recents objectAtIndex:i];
      if (r->kind == MPPlaceSearch && [r->query isEqualToString:q]) { [recents removeObjectAtIndex:i]; break; }
    }
  MPPlace *p = [[MPPlace new] autorelease];
  p->kind = MPPlaceSearch;
  p->query = [q copy];
  p->name = [q copy];
  [p->glyph release]; p->glyph = [@"search" retain];
  [recents insertObject:p atIndex:0];
  while ([recents count] > 30) [recents removeLastObject];
  [self save];
}

- (void)clearRecents { [recents removeAllObjects]; [self save]; }

@end
