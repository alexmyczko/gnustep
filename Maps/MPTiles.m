#import "MPTiles.h"
#import "MPNet.h"
#import "MPVector.h"

NSString *MPTilesChangedNotification = @"MPTilesChangedNotification";

static NSColor *rgb(int r, int g, int b)
{
  return [NSColor colorWithCalibratedRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:1];
}

@implementation MPMapStyle
+ (MPMapStyle *)ident:(NSString *)i name:(NSString *)n sub:(NSString *)sub url:(NSString *)u
              overlay:(NSString *)ov subs:(NSString *)subs max:(int)mz
                 attr:(NSString *)a attrURL:(NSString *)au bg:(NSColor *)bg dark:(BOOL)d
{
  MPMapStyle *s = [[MPMapStyle new] autorelease];
  s->ident = [i retain]; s->name = [n retain]; s->subtitle = [sub retain];
  s->urlTemplate = [u retain]; s->overlayTemplate = [ov retain];
  s->subdomains = [(subs ? [subs componentsSeparatedByString:@","] : [NSArray array]) retain];
  s->maxZoom = mz; s->attribution = [a retain]; s->attributionURL = [au retain];
  s->background = [bg retain]; s->dark = d;
  return s;
}

+ (NSArray *)allStyles
{
  static NSArray *all = nil;
  if (!all)
    {
      MPMapStyle *explore = [self ident:@"explore" name:@"Explore" sub:@"Clean vector map"
                url:@"" overlay:nil subs:nil max:20
               attr:@"© OpenStreetMap contributors · OpenFreeMap · OpenMapTiles"
            attrURL:@"https://www.openstreetmap.org/copyright" bg:MPVectorBackground(MPPaletteLight) dark:NO];
      explore->vector = YES; explore->palette = MPPaletteLight;
      MPMapStyle *dark = [self ident:@"dark" name:@"Dark" sub:@"Low-light vector map"
                url:@"" overlay:nil subs:nil max:20
               attr:@"© OpenStreetMap contributors · OpenFreeMap · OpenMapTiles"
            attrURL:@"https://www.openstreetmap.org/copyright" bg:MPVectorBackground(MPPaletteDark) dark:YES];
      dark->vector = YES; dark->palette = MPPaletteDark;
      all = [[NSArray alloc] initWithObjects: explore,
        [self ident:@"standard" name:@"Standard" sub:@"OpenStreetMap Carto"
                url:@"https://tile.openstreetmap.org/{z}/{x}/{y}.png" overlay:nil subs:nil max:19
               attr:@"© OpenStreetMap contributors"
            attrURL:@"https://www.openstreetmap.org/copyright" bg:rgb(242, 239, 233) dark:NO],
        [self ident:@"humanitarian" name:@"Humanitarian" sub:@"Soft colours (HOT)"
                url:@"https://tile-{s}.openstreetmap.fr/hot/{z}/{x}/{y}.png" overlay:nil subs:@"a,b,c" max:20
               attr:@"© OpenStreetMap contributors, tiles HOT / OSM France"
            attrURL:@"https://www.openstreetmap.org/copyright" bg:rgb(242, 239, 233) dark:NO],
        [self ident:@"transit" name:@"Transit" sub:@"Public transport lines"
                url:@"https://tileserver.memomaps.de/tilegen/{z}/{x}/{y}.png" overlay:nil subs:nil max:18
               attr:@"© OpenStreetMap contributors, map: memomaps.de CC-BY-SA"
            attrURL:@"https://www.xn--pnvkarte-m4a.de" bg:rgb(240, 240, 240) dark:NO],
        [self ident:@"cycling" name:@"Cycling" sub:@"Bike lanes and routes (CyclOSM)"
                url:@"https://{s}.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png" overlay:nil subs:@"a,b,c" max:20
               attr:@"© OpenStreetMap contributors, CyclOSM"
            attrURL:@"https://www.cyclosm.org" bg:rgb(242, 239, 233) dark:NO],
        [self ident:@"topo" name:@"Terrain" sub:@"Contours and hill shading"
                url:@"https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png" overlay:nil subs:@"a,b,c" max:17
               attr:@"© OpenStreetMap contributors, SRTM · OpenTopoMap (CC-BY-SA)"
            attrURL:@"https://opentopomap.org" bg:rgb(242, 239, 233) dark:NO],
        /* Sentinel-2 cloudless 2016 by EOX, CC BY 4.0 (open data). Native
           resolution is 10 m/px, so tiles past z15 are over-zoomed. */
        [self ident:@"satellite" name:@"Satellite" sub:@"Sentinel-2 cloudless (open)"
                url:@"https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless_3857/default/g/{z}/{y}/{x}.jpg"
            overlay:nil subs:nil max:15
               attr:@"Sentinel-2 cloudless 2016 © EOX, CC BY 4.0 (Copernicus data) · © OpenStreetMap contributors"
            attrURL:@"https://s2maps.eu" bg:rgb(40, 44, 48) dark:YES],
        dark,
        nil];
      {
        MPMapStyle *sat = [all objectAtIndex:6];
        if ([sat->ident isEqual:@"satellite"]) { sat->vectorLabels = YES; sat->palette = MPPaletteDark;
          [sat->name release]; sat->name = [@"Satellite" retain]; }
      }
    }
  return all;
}

+ (MPMapStyle *)styleWithIdent:(NSString *)i
{
  NSEnumerator *e = [[self allStyles] objectEnumerator];
  MPMapStyle *s;
  while ((s = [e nextObject]))
    if ([s->ident isEqualToString:i]) return s;
  return [[self allStyles] objectAtIndex:0];
}

- (NSString *)ident { return ident; }
- (NSString *)name { return name; }

- (NSString *)urlForZ:(int)z x:(int)x y:(int)y overlay:(BOOL)ov
{
  NSMutableString *u = [[(ov ? overlayTemplate : urlTemplate) mutableCopy] autorelease];
  [u replaceOccurrencesOfString:@"{z}" withString:[NSString stringWithFormat:@"%d", z]
                        options:0 range:NSMakeRange(0, [u length])];
  [u replaceOccurrencesOfString:@"{x}" withString:[NSString stringWithFormat:@"%d", x]
                        options:0 range:NSMakeRange(0, [u length])];
  [u replaceOccurrencesOfString:@"{y}" withString:[NSString stringWithFormat:@"%d", y]
                        options:0 range:NSMakeRange(0, [u length])];
  NSString *sd = [subdomains count] ? [subdomains objectAtIndex:(x + y) % [subdomains count]] : @"a";
  [u replaceOccurrencesOfString:@"{s}" withString:sd options:0 range:NSMakeRange(0, [u length])];
  [u replaceOccurrencesOfString:@"{r}" withString:(retina ? @"@2x" : @"")
                        options:0 range:NSMakeRange(0, [u length])];
  return u;
}
@end

@interface MPTileEntry : NSObject
{
@public
  NSImage *image;
  double loadedAt;
  unsigned long lastUsed;
  unsigned long wantedFrame;
}
@end
@implementation MPTileEntry
- (void)dealloc { [image release]; [super dealloc]; }
@end

static int cmpDesc(const void *a, const void *b)
{ unsigned long x = *(unsigned long *)a, y = *(unsigned long *)b; return x < y ? 1 : x > y ? -1 : 0; }

@implementation MPTileCache
+ (MPTileCache *)shared
{
  static MPTileCache *c = nil;
  if (!c) c = [MPTileCache new];
  return c;
}

- (id)init
{
  if ((self = [super init]))
    {
      tiles = [NSMutableDictionary new];
      pending = [NSMutableDictionary new];
      failed = [NSMutableDictionary new];
      NSArray *p = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
      NSString *base = [p count] ? [p objectAtIndex:0]
        : [NSHomeDirectory() stringByAppendingPathComponent:@"GNUstep/Library/Caches"];
      cacheRoot = [[base stringByAppendingPathComponent:@"Maps/tiles"] retain];
    }
  return self;
}

- (NSString *)cacheRoot { return cacheRoot; }

static NSString *keyFor(MPMapStyle *s, BOOL ov, int z, int x, int y)
{
  return [NSString stringWithFormat:@"%@%s%s/%d/%d/%d", s->ident, ov ? "-labels" : "",
                   s->retina ? "@2x" : "", z, x, y];
}

- (void)beginFrame { frame++; [[MPVector shared] beginFrame]; }

- (void)endFrame
{
  [[MPVector shared] endFrame];
  NSEnumerator *e = [[pending allKeys] objectEnumerator];
  NSString *k;
  while ((k = [e nextObject]))
    {
      MPRequest *r = [pending objectForKey:k];
      NSNumber *f = r->userInfo ? [(NSArray *)r->userInfo objectAtIndex:1] : nil;
      if ([f unsignedLongValue] + 2 < frame)
        {
          [r cancel];
          [pending removeObjectForKey:k];
        }
    }
  /* evict least recently used tiles */
  if ([tiles count] > 900)
    {
      NSArray *keys = [tiles allKeys];
      NSUInteger n = [keys count], i;
      unsigned long *uses = malloc(n * sizeof *uses);
      for (i = 0; i < n; i++)
        uses[i] = ((MPTileEntry *)[tiles objectForKey:[keys objectAtIndex:i]])->lastUsed;
      /* threshold: keep the 600 most recent */
      unsigned long *sorted = malloc(n * sizeof *sorted);
      memcpy(sorted, uses, n * sizeof *sorted);
      qsort(sorted, n, sizeof *sorted, cmpDesc);
      unsigned long th = sorted[600];
      for (i = 0; i < n; i++)
        if (uses[i] <= th)
          [tiles removeObjectForKey:[keys objectAtIndex:i]];
      free(uses); free(sorted);
    }
}

- (BOOL)isLoading { return [pending count] > 0; }

- (void)postChanged
{
  notifyScheduled = NO;
  [[NSNotificationCenter defaultCenter] postNotificationName:MPTilesChangedNotification object:self];
}

- (void)tileLoaded:(MPRequest *)r
{
  NSString *k = [(NSArray *)r->userInfo objectAtIndex:0];
  if ([pending objectForKey:k] == r)
    [pending removeObjectForKey:k];
  NSImage *img = nil;
  if ([r ok])
    {
      img = [[[NSImage alloc] initWithData:[r data]] autorelease];
      if (img && [[img representations] count] == 0) img = nil;
    }
  if (!img)
    {
      [failed setObject:[NSDate date] forKey:k];
      if (r->fromCache && r->cachePath)
        [[NSFileManager defaultManager] removeFileAtPath:r->cachePath handler:nil];
      return;
    }
  [img setScalesWhenResized:YES];
  MPTileEntry *e = [[MPTileEntry new] autorelease];
  e->image = [img retain];
  e->loadedAt = r->fromCache ? 0 : [NSDate timeIntervalSinceReferenceDate];
  e->lastUsed = ++useCounter;
  [tiles setObject:e forKey:k];
  if (!notifyScheduled)
    {
      notifyScheduled = YES;
      [self performSelector:@selector(postChanged) withObject:nil afterDelay:0.0];
    }
}

- (NSImage *)tileForStyle:(MPMapStyle *)s overlay:(BOOL)ov z:(int)z x:(int)x y:(int)y
                     load:(BOOL)load loadedAt:(double *)t
{
  int n = 1 << z;
  if (y < 0 || y >= n || z < 0) return nil;
  x = ((x % n) + n) % n;
  if (s->vector)
    return ov ? nil : [[MPVector shared] imageForPalette:s->palette z:z x:x y:y load:load loadedAt:t];
  NSString *k = keyFor(s, ov, z, x, y);
  MPTileEntry *e = [tiles objectForKey:k];
  if (e)
    {
      e->lastUsed = ++useCounter;
      if (t) *t = e->loadedAt;
      return e->image;
    }
  if (!load) return nil;
  MPRequest *r = [pending objectForKey:k];
  if (r)
    {
      [r->userInfo release];
      r->userInfo = [[NSArray alloc] initWithObjects:k, [NSNumber numberWithUnsignedLong:frame], nil];
      return nil;
    }
  NSDate *f = [failed objectForKey:k];
  if (f && -[f timeIntervalSinceNow] < 30) return nil;
  NSString *path = [cacheRoot stringByAppendingPathComponent:k];
  r = [[MPNet shared] tile:[s urlForZ:z x:x y:y overlay:ov] cachePath:path target:self
                    action:@selector(tileLoaded:)
                  userInfo:[NSArray arrayWithObjects:k, [NSNumber numberWithUnsignedLong:frame], nil]];
  [pending setObject:r forKey:k];
  return nil;
}

- (unsigned long long)diskUsage
{
  NSDirectoryEnumerator *e = [[NSFileManager defaultManager] enumeratorAtPath:cacheRoot];
  unsigned long long total = 0;
  while ([e nextObject])
    total += [[e fileAttributes] fileSize];
  return total;
}

- (void)clearDiskCache
{
  [[NSFileManager defaultManager] removeFileAtPath:cacheRoot handler:nil];
}
@end
