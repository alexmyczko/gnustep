#import "MPVector.h"
#import "MPNet.h"
#import "MPTiles.h"
#import "MPPlace.h"
#import "MPUI.h"
#import "MPGlyphs.h"
#import "MPMapView.h"
#include <cairo/cairo.h>
#include <math.h>
#include <stdint.h>

#define TILE_PX 512           /* rasterised tile size (2x for crisp scaling) */
#define DATA_MAX_Z 14

/* ------------------------------------------------------------------ */
/* layers and class codes                                              */

enum { L_WATER = 1, L_WATERWAY, L_LANDCOVER, L_LANDUSE, L_PARK, L_BUILDING, L_TRANSPORT,
       L_TRANSPORT_NAME, L_PLACE, L_POI, L_WATER_NAME, L_AEROWAY, L_BOUNDARY, L_HOUSENUMBER,
       L_PEAK, L_AERODROME_LABEL };

enum { T_MOTORWAY = 1, T_TRUNK, T_PRIMARY, T_SECONDARY, T_TERTIARY, T_MINOR, T_SERVICE, T_TRACK,
       T_PATH, T_RACEWAY, T_BUSWAY, T_FERRY, T_RAIL, T_TRANSIT, T_CABLE, T_PIER, T_BRIDGE_AREA,
       T_PEDESTRIAN };

typedef struct {
  uint8_t layer, type, code, brunnel;   /* brunnel: 0 none 1 bridge 2 tunnel */
  int8_t level;                         /* OSM layer */
  uint8_t flags;                        /* 1 construction, 2 ramp, 4 intermittent, 8 maritime */
  uint8_t adminLevel;
  int16_t rank;
  int16_t minx, miny, maxx, maxy;
  uint32_t geomOff, nparts, partOff;
  float height;
} VFeature;

static int layerCode(const char *n)
{
  static const char *names[] = { "", "water", "waterway", "landcover", "landuse", "park", "building",
    "transportation", "transportation_name", "place", "poi", "water_name", "aeroway", "boundary",
    "housenumber", "mountain_peak", "aerodrome_label", NULL };
  int i;
  for (i = 1; names[i]; i++) if (!strcmp(names[i], n)) return i;
  return 0;
}

static int transportCode(NSString *c)
{
  static NSDictionary *d;
  if (!d) d = [[NSDictionary alloc] initWithObjectsAndKeys:
    @"1", @"motorway", @"2", @"trunk", @"3", @"primary", @"4", @"secondary", @"5", @"tertiary",
    @"6", @"minor", @"7", @"service", @"8", @"track", @"9", @"path", @"10", @"raceway",
    @"11", @"busway", @"11", @"bus_guideway", @"12", @"ferry", @"13", @"rail", @"14", @"transit",
    @"15", @"cable_car", @"15", @"gondola", @"15", @"chair_lift", @"16", @"pier", @"17", @"bridge",
    @"18", @"pedestrian", nil];
  if ([c hasSuffix:@"_construction"]) c = [c substringToIndex:[c length] - 13];
  return [[d objectForKey:c] intValue];
}

/* ------------------------------------------------------------------ */
/* label candidates                                                    */

typedef enum { LB_PLACE, LB_POI, LB_ROAD, LB_WATER, LB_PEAK, LB_HOUSE, LB_AERO, LB_SHIELD } LBType;

@interface MPVLabel : NSObject
{
@public
  LBType type;
  NSString *text, *cls, *sub;
  double wx, wy;          /* normalised world position */
  double angle;           /* radians (road labels) */
  double run;             /* length of the straight run, world units */
  int rank, code;
  long long osmId;
  int priority;
}
@end
@implementation MPVLabel
- (void)dealloc { [text release]; [cls release]; [sub release]; [super dealloc]; }
@end

/* ------------------------------------------------------------------ */

@interface MPVTile : NSObject
{
@public
  int z, x, y, extent;
  VFeature *f; int nf, capf;
  int16_t *pts; uint32_t npts, cappts;
  uint32_t *parts; uint32_t nparts, capparts;
  NSMutableArray *labels;
  unsigned long used;
}
@end
@implementation MPVTile
- (id)init
{
  if ((self = [super init])) { labels = [NSMutableArray new]; extent = 4096; }
  return self;
}
- (void)dealloc { free(f); free(pts); free(parts); [labels release]; [super dealloc]; }
@end

/* ---------------- protobuf ---------------- */

typedef struct { const uint8_t *p, *end; } PB;

static uint64_t pbVarint(PB *b)
{
  uint64_t r = 0; int s = 0;
  while (b->p < b->end)
    {
      uint8_t c = *b->p++;
      r |= (uint64_t)(c & 0x7f) << s;
      if (!(c & 0x80)) break;
      s += 7;
      if (s > 63) break;
    }
  return r;
}

static BOOL pbNext(PB *b, int *field, int *wt)
{
  if (b->p >= b->end) return NO;
  uint64_t k = pbVarint(b);
  *field = (int)(k >> 3); *wt = (int)(k & 7);
  return YES;
}

static PB pbBytes(PB *b)
{
  uint64_t l = pbVarint(b);
  PB r;
  r.p = b->p;
  if (b->p + l > b->end) l = b->end - b->p;
  r.end = b->p + l;
  b->p += l;
  return r;
}

static void pbSkip(PB *b, int wt)
{
  switch (wt)
    {
    case 0: pbVarint(b); break;
    case 1: b->p += 8; break;
    case 2: pbBytes(b); break;
    case 5: b->p += 4; break;
    default: b->p = b->end;
    }
  if (b->p > b->end) b->p = b->end;
}

static id pbValue(PB v)
{
  int f, wt;
  id r = nil;
  while (pbNext(&v, &f, &wt))
    {
      if (f == 1 && wt == 2)
        {
          PB s = pbBytes(&v);
          r = [[[NSString alloc] initWithBytes:s.p length:s.end - s.p encoding:NSUTF8StringEncoding] autorelease];
        }
      else if (f == 2 && wt == 5) { float x; memcpy(&x, v.p, 4); v.p += 4; r = [NSNumber numberWithFloat:x]; }
      else if (f == 3 && wt == 1) { double x; memcpy(&x, v.p, 8); v.p += 8; r = [NSNumber numberWithDouble:x]; }
      else if ((f == 4 || f == 5) && wt == 0) r = [NSNumber numberWithLongLong:(long long)pbVarint(&v)];
      else if (f == 6 && wt == 0) { uint64_t u = pbVarint(&v); r = [NSNumber numberWithLongLong:(long long)((u >> 1) ^ -(u & 1))]; }
      else if (f == 7 && wt == 0) r = [NSNumber numberWithBool:pbVarint(&v) != 0];
      else pbSkip(&v, wt);
    }
  return r;
}

static void addPoint(MPVTile *t, int x, int y)
{
  if (t->npts + 1 > t->cappts)
    {
      t->cappts = t->cappts ? t->cappts * 2 : 4096;
      t->pts = realloc(t->pts, t->cappts * 2 * sizeof(int16_t));
    }
  if (x < -32000) x = -32000; if (x > 32000) x = 32000;
  if (y < -32000) y = -32000; if (y > 32000) y = 32000;
  t->pts[t->npts * 2] = (int16_t)x;
  t->pts[t->npts * 2 + 1] = (int16_t)y;
  t->npts++;
}

static void addPart(MPVTile *t, uint32_t n)
{
  if (t->nparts + 1 > t->capparts)
    {
      t->capparts = t->capparts ? t->capparts * 2 : 1024;
      t->parts = realloc(t->parts, t->capparts * sizeof(uint32_t));
    }
  t->parts[t->nparts++] = n;
}

static NSString *pickName(NSDictionary *tags, NSString *langKey)
{
  NSString *n = langKey ? [tags objectForKey:langKey] : nil;
  if (![n isKindOfClass:[NSString class]]) n = [tags objectForKey:@"name"];
  if (![n isKindOfClass:[NSString class]]) n = [tags objectForKey:@"name:latin"];
  return [n isKindOfClass:[NSString class]] && [n length] ? n : nil;
}

/* longest nearly-straight run of a line, for road labels */
static void bestRun(const int16_t *p, uint32_t n, double *mx, double *my, double *ang, double *len)
{
  uint32_t i, start = 0;
  double best = 0;
  *len = 0;
  while (start + 1 < n)
    {
      double a0 = atan2(p[(start + 1) * 2 + 1] - p[start * 2 + 1], p[(start + 1) * 2] - p[start * 2]);
      double L = 0;
      uint32_t j = start;
      for (i = start; i + 1 < n; i++)
        {
          double dx = p[(i + 1) * 2] - p[i * 2], dy = p[(i + 1) * 2 + 1] - p[i * 2 + 1];
          double a = atan2(dy, dx), d = fabs(remainder(a - a0, 2 * M_PI));
          if (d > 0.35) break;
          L += hypot(dx, dy);
          j = i + 1;
        }
      if (L > best)
        {
          best = L;
          *mx = (p[start * 2] + p[j * 2]) / 2.0;
          *my = (p[start * 2 + 1] + p[j * 2 + 1]) / 2.0;
          *ang = atan2(p[j * 2 + 1] - p[start * 2 + 1], p[j * 2] - p[start * 2]);
          *len = L;
        }
      start = (j > start) ? j : start + 1;
    }
}

static MPVTile *decodeTile(NSData *d, int z, int x, int y, NSString *langKey)
{
  MPVTile *t = [[MPVTile new] autorelease];
  t->z = z; t->x = x; t->y = y;
  PB tile = { [d bytes], (const uint8_t *)[d bytes] + [d length] };
  int f, wt;
  double scale = 1.0 / (1 << z);
  while (pbNext(&tile, &f, &wt))
    {
      if (f != 3 || wt != 2) { pbSkip(&tile, wt); continue; }
      PB layer = pbBytes(&tile);
      /* first pass: name, keys, values, extent */
      NSMutableArray *keys = [NSMutableArray array], *vals = [NSMutableArray array];
      int lcode = 0; uint32_t extent = 4096;
      PB l = layer;
      while (pbNext(&l, &f, &wt))
        {
          if (f == 1 && wt == 2)
            {
              PB s = pbBytes(&l);
              char buf[64]; size_t n = MIN((size_t)(s.end - s.p), sizeof buf - 1);
              memcpy(buf, s.p, n); buf[n] = 0;
              lcode = layerCode(buf);
            }
          else if (f == 3 && wt == 2)
            {
              PB s = pbBytes(&l);
              [keys addObject:[[[NSString alloc] initWithBytes:s.p length:s.end - s.p encoding:NSUTF8StringEncoding] autorelease]];
            }
          else if (f == 4 && wt == 2) { id v = pbValue(pbBytes(&l)); [vals addObject:v ? v : (id)[NSNull null]]; }
          else if (f == 5 && wt == 0) extent = (uint32_t)pbVarint(&l);
          else pbSkip(&l, wt);
        }
      if (!lcode) continue;
      t->extent = extent;
      double es = scale / extent;
      /* second pass: features */
      l = layer;
      while (pbNext(&l, &f, &wt))
        {
          if (f != 2 || wt != 2) { pbSkip(&l, wt); continue; }
          NSAutoreleasePool *ap = [NSAutoreleasePool new];
          PB fe = pbBytes(&l);
          uint64_t fid = 0; int type = 0;
          PB tags = { NULL, NULL }, geom = { NULL, NULL };
          int f2, wt2;
          while (pbNext(&fe, &f2, &wt2))
            {
              if (f2 == 1 && wt2 == 0) fid = pbVarint(&fe);
              else if (f2 == 2 && wt2 == 2) tags = pbBytes(&fe);
              else if (f2 == 3 && wt2 == 0) type = (int)pbVarint(&fe);
              else if (f2 == 4 && wt2 == 2) geom = pbBytes(&fe);
              else pbSkip(&fe, wt2);
            }
          NSMutableDictionary *td = [NSMutableDictionary dictionary];
          while (tags.p && tags.p < tags.end)
            {
              uint64_t k = pbVarint(&tags), v = pbVarint(&tags);
              if (k < [keys count] && v < [vals count])
                {
                  NSString *key = [keys objectAtIndex:k];
                  /* skip the many name:xx keys except the one we want */
                  if ([key hasPrefix:@"name:"] && !(langKey && [key isEqualToString:langKey]) && ![key isEqualToString:@"name:latin"])
                    continue;
                  [td setObject:[vals objectAtIndex:v] forKey:key];
                }
            }
          NSString *cls = [td objectForKey:@"class"];
          if (![cls isKindOfClass:[NSString class]]) cls = @"";
          /* geometry */
          uint32_t first = t->npts, partFirst = t->nparts;
          int cx = 0, cy = 0;
          uint32_t partStart = t->npts;
          while (geom.p && geom.p < geom.end)
            {
              uint32_t cmd = (uint32_t)pbVarint(&geom);
              uint32_t id = cmd & 7, cnt = cmd >> 3, i;
              if (id == 1 || id == 2)
                {
                  for (i = 0; i < cnt && geom.p < geom.end; i++)
                    {
                      uint32_t dx = (uint32_t)pbVarint(&geom), dy = (uint32_t)pbVarint(&geom);
                      cx += (int)((dx >> 1) ^ -(dx & 1));
                      cy += (int)((dy >> 1) ^ -(dy & 1));
                      if (id == 1 && type != 1)
                        {
                          if (t->npts > partStart) addPart(t, t->npts - partStart);
                          partStart = t->npts;
                        }
                      addPoint(t, cx, cy);
                      if (type == 1) { addPart(t, 1); partStart = t->npts; }
                    }
                }
              else if (id == 7) { /* close path: implicit */ }
              else break;
            }
          if (type != 1 && t->npts > partStart) addPart(t, t->npts - partStart);
          uint32_t np = t->npts - first;
          if (!np) { [ap release]; continue; }

          /* labels */
          NSString *name = pickName(td, langKey);
          long long osm = (long long)fid;
          if (lcode == L_PLACE && name && type == 1)
            {
              MPVLabel *lb = [[MPVLabel new] autorelease];
              lb->type = LB_PLACE; lb->text = [name copy]; lb->cls = [cls copy];
              lb->rank = [[td objectForKey:@"rank"] intValue];
              int cap = [[td objectForKey:@"capital"] intValue];
              int base = [cls isEqual:@"country"] ? 0 : [cls isEqual:@"state"] ? 10 : [cls isEqual:@"city"] ? (cap == 2 ? 5 : 20)
                : [cls isEqual:@"town"] ? 40 : [cls isEqual:@"village"] ? 60 : [cls isEqual:@"suburb"] ? 70
                : [cls isEqual:@"borough"] ? 65 : 90;
              lb->priority = base + lb->rank;
              lb->wx = (x + t->pts[first * 2] / (double)extent) * scale;
              lb->wy = (y + t->pts[first * 2 + 1] / (double)extent) * scale;
              [t->labels addObject:lb];
            }
          else if (lcode == L_POI && name && type == 1)
            {
              MPVLabel *lb = [[MPVLabel new] autorelease];
              lb->type = LB_POI; lb->text = [name copy]; lb->cls = [cls copy];
              id sub = [td objectForKey:@"subclass"];
              lb->sub = [[sub isKindOfClass:[NSString class]] ? sub : @"" copy];
              lb->rank = [[td objectForKey:@"rank"] intValue];
              lb->priority = 200 + lb->rank;
              lb->osmId = osm;
              lb->wx = (x + t->pts[first * 2] / (double)extent) * scale;
              lb->wy = (y + t->pts[first * 2 + 1] / (double)extent) * scale;
              [t->labels addObject:lb];
            }
          else if ((lcode == L_WATER_NAME || lcode == L_PEAK || lcode == L_AERODROME_LABEL) && name)
            {
              MPVLabel *lb = [[MPVLabel new] autorelease];
              lb->type = lcode == L_WATER_NAME ? LB_WATER : lcode == L_PEAK ? LB_PEAK : LB_AERO;
              lb->text = [name copy]; lb->cls = [cls copy];
              lb->rank = [[td objectForKey:@"rank"] intValue];
              lb->priority = lcode == L_WATER_NAME ? ([cls isEqual:@"ocean"] ? 8 : [cls isEqual:@"sea"] ? 15 : 150) : 160;
              if (lcode == L_PEAK)
                {
                  id ele = [td objectForKey:@"ele"];
                  if (ele && ele != [NSNull null]) { [lb->text release]; lb->text = [[NSString stringWithFormat:@"%@\n%d m", name, [ele intValue]] retain]; }
                }
              if (type == 2)
                {
                  double mx = 0, my = 0, ang = 0, len = 0;
                  bestRun(t->pts + first * 2, np, &mx, &my, &ang, &len);
                  lb->wx = (x + mx / extent) * scale; lb->wy = (y + my / extent) * scale;
                  lb->angle = ang; lb->run = len * es;
                }
              else
                {
                  lb->wx = (x + t->pts[first * 2] / (double)extent) * scale;
                  lb->wy = (y + t->pts[first * 2 + 1] / (double)extent) * scale;
                }
              [t->labels addObject:lb];
            }
          else if (lcode == L_TRANSPORT_NAME && type == 2)
            {
              id ref = [td objectForKey:@"ref"];
              if ([ref isKindOfClass:[NSString class]])
                ref = [[ref componentsSeparatedByString:@";"] objectAtIndex:0];
              int code = transportCode(cls);
              if (name || [ref isKindOfClass:[NSString class]])
                {
                  double mx = 0, my = 0, ang = 0, len = 0;
                  bestRun(t->pts + first * 2, np, &mx, &my, &ang, &len);
                  if (len > 0)
                    {
                      MPVLabel *lb = [[MPVLabel new] autorelease];
                      BOOL shield = (code <= T_PRIMARY && [ref isKindOfClass:[NSString class]] && [ref length] <= 8);
                      lb->type = shield ? LB_SHIELD : LB_ROAD;
                      lb->text = [(shield ? ref : (name ? name : ref)) copy];
                      lb->cls = [cls copy]; lb->code = code;
                      lb->priority = 100 + code * 5;
                      lb->wx = (x + mx / extent) * scale; lb->wy = (y + my / extent) * scale;
                      lb->angle = ang; lb->run = len * es;
                      [t->labels addObject:lb];
                      if (shield && name)
                        {
                          MPVLabel *l2 = [[MPVLabel new] autorelease];
                          l2->type = LB_ROAD; l2->text = [name copy]; l2->cls = [cls copy]; l2->code = code;
                          l2->priority = 101 + code * 5;
                          l2->wx = lb->wx; l2->wy = lb->wy; l2->angle = ang; l2->run = len * es;
                          [t->labels addObject:l2];
                        }
                    }
                }
            }
          else if (lcode == L_HOUSENUMBER && type == 1)
            {
              id hn = [td objectForKey:@"housenumber"];
              if ([hn isKindOfClass:[NSString class]])
                {
                  MPVLabel *lb = [[MPVLabel new] autorelease];
                  lb->type = LB_HOUSE; lb->text = [hn copy]; lb->priority = 400;
                  lb->wx = (x + t->pts[first * 2] / (double)extent) * scale;
                  lb->wy = (y + t->pts[first * 2 + 1] / (double)extent) * scale;
                  [t->labels addObject:lb];
                }
            }

          /* geometry features for rasterising */
          BOOL keep = (lcode == L_WATER || lcode == L_WATERWAY || lcode == L_LANDCOVER || lcode == L_LANDUSE
                       || lcode == L_PARK || lcode == L_BUILDING || lcode == L_TRANSPORT || lcode == L_AEROWAY
                       || lcode == L_BOUNDARY) && type != 1;
          if (!keep)
            {
              /* drop the geometry again */
              t->npts = first; t->nparts = partFirst;
              [ap release];
              continue;
            }
          if (t->nf + 1 > t->capf)
            {
              t->capf = t->capf ? t->capf * 2 : 512;
              t->f = realloc(t->f, t->capf * sizeof(VFeature));
            }
          VFeature *v = &t->f[t->nf++];
          memset(v, 0, sizeof *v);
          v->layer = lcode; v->type = type;
          v->geomOff = first; v->partOff = partFirst; v->nparts = t->nparts - partFirst;
          int16_t mnx = 32767, mny = 32767, mxx = -32767, mxy = -32767;
          uint32_t i;
          for (i = first; i < t->npts; i++)
            {
              int16_t px = t->pts[i * 2], py = t->pts[i * 2 + 1];
              if (px < mnx) mnx = px; if (px > mxx) mxx = px;
              if (py < mny) mny = py; if (py > mxy) mxy = py;
            }
          v->minx = mnx; v->miny = mny; v->maxx = mxx; v->maxy = mxy;
          NSString *br = [td objectForKey:@"brunnel"];
          if ([br isKindOfClass:[NSString class]])
            v->brunnel = [br isEqual:@"bridge"] ? 1 : [br isEqual:@"tunnel"] ? 2 : 0;
          v->level = (int8_t)[[td objectForKey:@"layer"] intValue];
          if ([cls hasSuffix:@"_construction"]) v->flags |= 1;
          if ([[td objectForKey:@"ramp"] intValue]) v->flags |= 2;
          if ([[td objectForKey:@"intermittent"] intValue]) v->flags |= 4;
          if ([[td objectForKey:@"maritime"] intValue]) v->flags |= 8;
          v->adminLevel = (uint8_t)[[td objectForKey:@"admin_level"] intValue];
          v->rank = (int16_t)[[td objectForKey:@"rank"] intValue];
          id h = [td objectForKey:@"render_height"];
          v->height = (h && h != [NSNull null]) ? [h floatValue] : 0;
          switch (lcode)
            {
            case L_TRANSPORT: v->code = transportCode(cls);
              if ([[td objectForKey:@"subclass"] isKindOfClass:[NSString class]]
                  && [[td objectForKey:@"subclass"] isEqual:@"pedestrian"] && type == 3) v->code = T_PEDESTRIAN;
              break;
            case L_LANDCOVER:
              {
                static const char *lc[] = { "", "farmland", "ice", "wood", "rock", "grass", "wetland", "sand", NULL };
                int k; for (k = 1; lc[k]; k++) if ([cls isEqualToString:[NSString stringWithUTF8String:lc[k]]]) v->code = k;
                NSString *sub = [td objectForKey:@"subclass"];
                if ([sub isKindOfClass:[NSString class]] && ([sub isEqual:@"park"] || [sub isEqual:@"garden"])) v->code = 20;
                break;
              }
            case L_LANDUSE:
              {
                static const char *lu[] = { "", "residential", "commercial", "industrial", "retail", "railway",
                  "cemetery", "military", "hospital", "school", "university", "college", "kindergarten", "stadium",
                  "pitch", "playground", "track", "theme_park", "zoo", "quarry", "garages", "dam", NULL };
                int k; for (k = 1; lu[k]; k++) if ([cls isEqualToString:[NSString stringWithUTF8String:lu[k]]]) v->code = k;
                break;
              }
            case L_WATERWAY:
              v->code = [cls isEqual:@"river"] ? 1 : [cls isEqual:@"canal"] ? 2 : [cls isEqual:@"stream"] ? 3 : 4;
              break;
            case L_AEROWAY:
              v->code = [cls isEqual:@"runway"] ? 1 : [cls isEqual:@"taxiway"] ? 2 : [cls isEqual:@"apron"] ? 3 : 4;
              break;
            default: break;
            }
          [ap release];
        }
    }
  return t;
}

/* ------------------------------------------------------------------ */
/* palettes                                                            */

typedef struct {
  unsigned land, water, grass, park, wood, farmland, sand, ice, wetland, rock,
    residential, commercial, industrial, hospital, school, cemetery, military, pitch, airport, runway,
    building, buildingTop, buildingEdge,
    minor, minorCase, major, majorCase, primary, primaryCase, trunk, trunkCase, motorway, motorwayCase,
    path, rail, boundary, pedestrian, protectedArea;
} Palette;

static const Palette palettes[2] = {
  { /* light — original "slate" palette: grey land, white roads, muted greens */
    0xE6E6E2, 0xA3C2D6, 0xCCDAC0, 0xC1D6B3, 0xB6CEA6, 0xE0DFD6, 0xE6DDC5, 0xF2F3F4, 0xC6D8CB, 0xD6D4D0,
    0xE2E2DE, 0xE5E1DB, 0xDDDCD9, 0xE9D7D5, 0xE4DECF, 0xCCD9C3, 0xDCDAD6, 0xC2DAB6, 0xDAD9E0, 0xC6C5CE,
    0xD5D3CF, 0xDDDBD7, 0xC3C0BB,
    0xFBFBFA, 0xC9C7C2, 0xFFFFFF, 0xC1BEB8, 0xF5EDD0, 0xD1C397, 0xEFD79A, 0xCFAC64, 0xEABF74, 0xC99A4C,
    0xBFBAB1, 0xA4A19C, 0xA49AB6, 0xDEDDD9, 0xD3E0C9 },
  { /* dark */
    0x1F2124, 0x1F3B55, 0x24352A, 0x22372A, 0x213428, 0x232527, 0x2E2C26, 0x2D3035, 0x223330, 0x2A2B2D,
    0x232528, 0x26272A, 0x252629, 0x3A2929, 0x2C2A26, 0x243128, 0x26272A, 0x233A2A, 0x2A2A31, 0x3A3A44,
    0x2E3034, 0x34363B, 0x3C3F45,
    0x3F4248, 0x2A2C30, 0x4A4D54, 0x2A2C30, 0x5A5446, 0x3A362C, 0x6C5C3A, 0x4A3F28, 0x8A6A30, 0x5A4520,
    0x4A4A4A, 0x55575C, 0x6C6680, 0x2B2D31, 0x243328 }
};

NSColor *MPVectorBackground(MPPalette p) { return MPHex(palettes[p == MPPaletteDark ? 1 : 0].land); }

static void setRGB(cairo_t *cr, unsigned c, double a)
{
  cairo_set_source_rgba(cr, ((c >> 16) & 255) / 255.0, ((c >> 8) & 255) / 255.0, (c & 255) / 255.0, a);
}

/* road width in px at 256-scale for code at integer zoom z */
static double interpW(double z, const double *zs, const double *ws, int n)
{
  int i;
  if (z <= zs[0]) return ws[0] * pow(2, (z - zs[0]) * 0.8);
  for (i = 1; i < n; i++)
    if (z <= zs[i])
      {
        double t = (z - zs[i - 1]) / (zs[i] - zs[i - 1]);
        return ws[i - 1] * pow(ws[i] / ws[i - 1], t);
      }
  return ws[n - 1] * pow(2, z - zs[n - 1]);
}

static double roadWidth(int code, double z)
{
  static const double zs[] = { 5, 8, 10, 12, 14, 16, 18 };
  static const double mw[] = { 0.5, 1.0, 1.6, 3.0, 6.0, 12, 26 };
  static const double tw[] = { 0.3, 0.8, 1.4, 2.6, 5.4, 11, 24 };
  static const double pw[] = { 0.1, 0.5, 1.1, 2.2, 5.0, 10, 22 };
  static const double sw[] = { 0.05, 0.2, 0.6, 1.6, 4.0, 8.5, 18 };
  static const double nw[] = { 0.02, 0.05, 0.2, 0.7, 2.4, 6.0, 14 };
  switch (code)
    {
    case T_MOTORWAY: return interpW(z, zs, mw, 7);
    case T_TRUNK: return interpW(z, zs, tw, 7);
    case T_PRIMARY: return interpW(z, zs, pw, 7);
    case T_SECONDARY: case T_TERTIARY: return interpW(z, zs, sw, 7) * (code == T_TERTIARY ? 0.9 : 1);
    case T_MINOR: case T_BUSWAY: case T_RACEWAY: return interpW(z, zs, nw, 7);
    case T_SERVICE: return interpW(z, zs, nw, 7) * 0.6;
    case T_TRACK: case T_PATH: return z < 13 ? 0 : (z < 15 ? 0.7 : z < 17 ? 1.2 : 2.0);
    case T_PIER: return interpW(z, zs, nw, 7);
    default: return 0;
    }
}

static int minZoomFor(int code)
{
  switch (code)
    {
    case T_MOTORWAY: case T_TRUNK: return 5;
    case T_PRIMARY: return 7;
    case T_SECONDARY: return 9;
    case T_TERTIARY: return 10;
    case T_MINOR: case T_BUSWAY: return 12;
    case T_SERVICE: case T_RACEWAY: return 13;
    case T_PATH: case T_TRACK: case T_PIER: return 14;
    case T_RAIL: case T_TRANSIT: return 10;
    case T_FERRY: return 9;
    default: return 13;
    }
}

typedef struct { double f, ox, oy; } Xf;

static void buildPath(cairo_t *cr, MPVTile *t, VFeature *v, Xf *x, BOOL close)
{
  uint32_t i, k, off = v->geomOff;
  for (k = 0; k < v->nparts; k++)
    {
      uint32_t n = t->parts[v->partOff + k];
      double lx = 0, ly = 0;
      for (i = 0; i < n; i++)
        {
          double px = (t->pts[(off + i) * 2] - x->ox) * x->f, py = (t->pts[(off + i) * 2 + 1] - x->oy) * x->f;
          if (i == 0) cairo_move_to(cr, px, py);
          else if (i == n - 1 || fabs(px - lx) + fabs(py - ly) > 0.6) cairo_line_to(cr, px, py);
          else continue;
          lx = px; ly = py;
        }
      if (close && n > 2) cairo_close_path(cr);
      off += n;
    }
}

static BOOL visible(VFeature *v, Xf *x, double size)
{
  double margin = 40 / x->f;
  double minx = x->ox - margin, miny = x->oy - margin, maxx = x->ox + size / x->f + margin, maxy = x->oy + size / x->f + margin;
  return !(v->maxx < minx || v->minx > maxx || v->maxy < miny || v->miny > maxy);
}

static unsigned landuseColor(const Palette *P, int code, int *ok)
{
  *ok = 1;
  switch (code)
    {
    case 1: return P->residential;
    case 2: case 4: return P->commercial;
    case 3: case 5: case 20: case 19: return P->industrial;
    case 6: return P->cemetery;
    case 7: return P->military;
    case 8: return P->hospital;
    case 9: case 10: case 11: case 12: return P->school;
    case 13: case 14: case 16: return P->pitch;
    case 15: case 17: case 18: return P->park;
    }
  *ok = 0;
  return 0;
}

static unsigned landcoverColor(const Palette *P, int code, int *ok)
{
  *ok = 1;
  switch (code)
    {
    case 1: return P->farmland;
    case 2: return P->ice;
    case 3: return P->wood;
    case 4: return P->rock;
    case 5: return P->grass;
    case 6: return P->wetland;
    case 7: return P->sand;
    case 20: return P->park;
    }
  *ok = 0;
  return 0;
}

static void strokeRoads(cairo_t *cr, MPVTile *t, Xf *x, const Palette *P, double z, double s, int brunnel, BOOL casing)
{
  /* order: minor first, motorway last */
  static const int order[] = { T_PIER, T_SERVICE, T_MINOR, T_BUSWAY, T_RACEWAY, T_TERTIARY, T_SECONDARY,
                               T_PRIMARY, T_TRUNK, T_MOTORWAY, 0 };
  int oi, i;
  for (oi = 0; order[oi]; oi++)
    {
      int code = order[oi];
      if (z < minZoomFor(code)) continue;
      double w = roadWidth(code, z) * s;
      if (w <= 0) continue;
      unsigned fill = P->minor, cas = P->minorCase;
      if (code == T_MOTORWAY) { fill = P->motorway; cas = P->motorwayCase; }
      else if (code == T_TRUNK) { fill = P->trunk; cas = P->trunkCase; }
      else if (code == T_PRIMARY) { fill = P->primary; cas = P->primaryCase; }
      else if (code == T_SECONDARY || code == T_TERTIARY) { fill = P->major; cas = P->majorCase; }
      double cw = w + (z >= 12 ? MAX(1.2 * s, w * 0.22) : 0.8 * s);
      BOOL any = NO;
      cairo_new_path(cr);
      for (i = 0; i < t->nf; i++)
        {
          VFeature *v = &t->f[i];
          if (v->layer != L_TRANSPORT || v->type != 2 || v->code != code) continue;
          if ((brunnel == 2) != (v->brunnel == 2) || (brunnel == 1) != (v->brunnel == 1)) continue;
          if (!visible(v, x, TILE_PX)) continue;
          buildPath(cr, t, v, x, NO);
          any = YES;
        }
      if (!any) continue;
      cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
      cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
      if (casing)
        {
          if (z < 11 && code > T_PRIMARY) { cairo_new_path(cr); continue; }
          if (brunnel == 2) { double d[2] = {3 * s, 2 * s}; cairo_set_dash(cr, d, 2, 0); }
          setRGB(cr, cas, brunnel == 2 ? 0.6 : 1);
          cairo_set_line_width(cr, brunnel == 1 ? cw + 1.2 * s : cw);
          cairo_stroke(cr);
          cairo_set_dash(cr, NULL, 0, 0);
        }
      else
        {
          setRGB(cr, fill, brunnel == 2 ? 0.55 : 1);
          cairo_set_line_width(cr, w);
          cairo_stroke(cr);
        }
    }
}

static void renderTile(cairo_t *cr, MPVTile *t, int rz, int rx, int ry, MPPalette pal)
{
  const Palette *P = &palettes[pal == MPPaletteDark ? 1 : 0];
  double S = TILE_PX, s = S / 256.0;         /* px per 256-px unit */
  int k = rz - t->z;
  Xf x;
  x.f = S * (1 << k) / (double)t->extent;
  x.ox = (rx - (t->x << k)) * (double)t->extent / (1 << k);
  x.oy = (ry - (t->y << k)) * (double)t->extent / (1 << k);
  double z = rz;
  int i;
  setRGB(cr, P->land, 1);
  cairo_paint(cr);
  cairo_set_fill_rule(cr, CAIRO_FILL_RULE_EVEN_ODD);
  cairo_set_antialias(cr, CAIRO_ANTIALIAS_GOOD);

  /* landcover, landuse, park */
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->type != 3 || !visible(v, &x, S)) continue;
      int ok = 0; unsigned c = 0;
      if (v->layer == L_LANDCOVER) c = landcoverColor(P, v->code, &ok);
      else if (v->layer == L_LANDUSE) { c = landuseColor(P, v->code, &ok); if (v->code == 1 && z < 12) ok = 0; }
      else continue;
      if (!ok) continue;
      cairo_new_path(cr);
      buildPath(cr, t, v, &x, YES);
      setRGB(cr, c, v->layer == L_LANDCOVER && v->code == 1 ? 0.6 : 1);
      cairo_fill(cr);
    }
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer != L_PARK || v->type != 3 || !visible(v, &x, S)) continue;
      cairo_new_path(cr);
      buildPath(cr, t, v, &x, YES);
      setRGB(cr, P->protectedArea, 0.55);
      cairo_fill_preserve(cr);
      if (z >= 9) { setRGB(cr, P->park, 1); cairo_set_line_width(cr, 1.0 * s); cairo_stroke(cr); }
      cairo_new_path(cr);
    }
  /* aeroway areas */
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer != L_AEROWAY || !visible(v, &x, S)) continue;
      cairo_new_path(cr);
      if (v->type == 3)
        {
          buildPath(cr, t, v, &x, YES);
          setRGB(cr, v->code == 1 || v->code == 2 ? P->runway : P->airport, 1);
          cairo_fill(cr);
        }
      else if (z >= 11)
        {
          buildPath(cr, t, v, &x, NO);
          setRGB(cr, P->runway, 1);
          cairo_set_line_width(cr, (v->code == 1 ? interpW(z, (double[]){11, 14, 17}, (double[]){1, 5, 25}, 3)
                                                  : interpW(z, (double[]){12, 14, 17}, (double[]){0.5, 2, 9}, 3)) * s);
          cairo_stroke(cr);
        }
    }
  /* water */
  cairo_new_path(cr);
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer != L_WATER || v->type != 3 || !visible(v, &x, S)) continue;
      buildPath(cr, t, v, &x, YES);
    }
  setRGB(cr, P->water, 1);
  cairo_fill(cr);
  cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
  cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer != L_WATERWAY || v->type != 2 || !visible(v, &x, S)) continue;
      double w = v->code == 1 ? interpW(z, (double[]){8, 12, 14, 17}, (double[]){0.6, 1.6, 4, 14}, 4)
        : v->code == 2 ? interpW(z, (double[]){11, 14, 17}, (double[]){0.5, 2.5, 10}, 3)
        : (z < 13 ? 0 : interpW(z, (double[]){13, 15, 18}, (double[]){0.5, 1.2, 3}, 3));
      if (w <= 0) continue;
      if (v->brunnel == 2) continue;
      cairo_new_path(cr);
      buildPath(cr, t, v, &x, NO);
      setRGB(cr, P->water, 1);
      cairo_set_line_width(cr, w * s);
      cairo_stroke(cr);
    }

  /* pedestrian areas and bridges (polygons) */
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer != L_TRANSPORT || v->type != 3 || !visible(v, &x, S)) continue;
      cairo_new_path(cr);
      buildPath(cr, t, v, &x, YES);
      setRGB(cr, v->code == T_BRIDGE_AREA ? P->minor : P->pedestrian, 1);
      cairo_fill_preserve(cr);
      if (z >= 15) { setRGB(cr, P->minorCase, 1); cairo_set_line_width(cr, 0.6 * s); cairo_stroke(cr); }
      cairo_new_path(cr);
    }

  /* buildings (with a little fake extrusion when zoomed in) */
  if (z >= 13)
    {
      double lift = z >= 16 ? (z - 15) * 1.1 * s : 0;
      if (lift > 0)
        {
          cairo_new_path(cr);
          for (i = 0; i < t->nf; i++)
            {
              VFeature *v = &t->f[i];
              if (v->layer != L_BUILDING || v->type != 3 || !visible(v, &x, S)) continue;
              buildPath(cr, t, v, &x, YES);
            }
          setRGB(cr, P->buildingEdge, 1);
          cairo_fill(cr);
        }
      cairo_save(cr);
      cairo_translate(cr, 0, -lift);
      cairo_new_path(cr);
      for (i = 0; i < t->nf; i++)
        {
          VFeature *v = &t->f[i];
          if (v->layer != L_BUILDING || v->type != 3 || !visible(v, &x, S)) continue;
          buildPath(cr, t, v, &x, YES);
        }
      setRGB(cr, lift > 0 ? P->buildingTop : P->building, z < 14 ? 0.7 : 1);
      cairo_fill_preserve(cr);
      if (z >= 15) { setRGB(cr, P->buildingEdge, 1); cairo_set_line_width(cr, 0.5 * s); cairo_stroke(cr); }
      cairo_new_path(cr);
      cairo_restore(cr);
    }

  /* boundaries */
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer != L_BOUNDARY || v->type != 2 || !visible(v, &x, S)) continue;
      if (v->flags & 8) continue;
      if (v->adminLevel > 4) continue;
      cairo_new_path(cr);
      buildPath(cr, t, v, &x, NO);
      if (v->adminLevel <= 2)
        {
          setRGB(cr, P->boundary, 0.35); cairo_set_line_width(cr, 4.0 * s); cairo_stroke_preserve(cr);
          setRGB(cr, P->boundary, 0.9); cairo_set_line_width(cr, 1.0 * s); cairo_stroke(cr);
        }
      else if (z >= 5)
        {
          double d[2] = {4 * s, 2.5 * s};
          cairo_set_dash(cr, d, 2, 0);
          setRGB(cr, P->boundary, 0.7); cairo_set_line_width(cr, 0.8 * s); cairo_stroke(cr);
          cairo_set_dash(cr, NULL, 0, 0);
        }
      cairo_new_path(cr);
    }

  /* paths and tracks */
  if (z >= 14)
    {
      cairo_new_path(cr);
      for (i = 0; i < t->nf; i++)
        {
          VFeature *v = &t->f[i];
          if (v->layer != L_TRANSPORT || v->type != 2 || (v->code != T_PATH && v->code != T_TRACK)) continue;
          if (v->brunnel == 2 || !visible(v, &x, S)) continue;
          buildPath(cr, t, v, &x, NO);
        }
      double d[2] = {2.2 * s, 1.6 * s};
      cairo_set_dash(cr, d, 2, 0);
      setRGB(cr, P->path, 1);
      cairo_set_line_width(cr, roadWidth(T_PATH, z) * s);
      cairo_stroke(cr);
      cairo_set_dash(cr, NULL, 0, 0);
    }

  /* roads: tunnels, ground, bridges */
  int b;
  for (b = 2; b >= 0; b = (b == 2 ? 0 : (b == 0 ? 1 : -1)))
    {
      strokeRoads(cr, t, &x, P, z, s, b, YES);
      strokeRoads(cr, t, &x, P, z, s, b, NO);
      /* railways on this level */
      if (z >= 10)
        {
          cairo_new_path(cr);
          BOOL any = NO;
          for (i = 0; i < t->nf; i++)
            {
              VFeature *v = &t->f[i];
              if (v->layer != L_TRANSPORT || v->type != 2 || (v->code != T_RAIL && v->code != T_TRANSIT)) continue;
              if ((b == 2) != (v->brunnel == 2) || (b == 1) != (v->brunnel == 1) || !visible(v, &x, S)) continue;
              buildPath(cr, t, v, &x, NO);
              any = YES;
            }
          if (any)
            {
              double w = z < 13 ? 0.8 : z < 15 ? 1.4 : 2.2;
              setRGB(cr, P->rail, b == 2 ? 0.35 : 1);
              cairo_set_line_width(cr, w * s);
              cairo_stroke_preserve(cr);
              if (z >= 14 && b != 2)
                {
                  double d[2] = {3 * s, 3 * s};
                  cairo_set_dash(cr, d, 2, 0);
                  setRGB(cr, P->land, 0.9);
                  cairo_set_line_width(cr, w * 0.45 * s);
                  cairo_stroke(cr);
                  cairo_set_dash(cr, NULL, 0, 0);
                }
              cairo_new_path(cr);
            }
        }
    }
  /* ferries */
  cairo_new_path(cr);
  for (i = 0; i < t->nf; i++)
    {
      VFeature *v = &t->f[i];
      if (v->layer == L_TRANSPORT && v->type == 2 && v->code == T_FERRY && visible(v, &x, S))
        buildPath(cr, t, v, &x, NO);
    }
  {
    double d[2] = {4 * s, 3 * s};
    cairo_set_dash(cr, d, 2, 0);
    setRGB(cr, 0x5F89B8, 0.8);
    cairo_set_line_width(cr, 1.0 * s);
    cairo_stroke(cr);
    cairo_set_dash(cr, NULL, 0, 0);
  }
}

/* ------------------------------------------------------------------ */

@interface MPVImage : NSObject
{
@public
  NSImage *image;
  double loadedAt;
  unsigned long lastUsed;
}
@end
@implementation MPVImage
- (void)dealloc { [image release]; [super dealloc]; }
@end

@interface MPVJob : NSObject
{
@public
  MPVTile *tile;
  int z, x, y;
  MPPalette pal;
  NSString *key;
  unsigned long frame;
  unsigned char *pixels;
}
@end
@implementation MPVJob
- (void)dealloc { [tile release]; [key release]; free(pixels); [super dealloc]; }
@end

@interface MPVDecodeJob : NSObject
{
@public
  NSData *data; int z, x, y; NSString *key, *lang;
  MPVTile *result;
}
@end
@implementation MPVDecodeJob
- (void)dealloc { [data release]; [key release]; [lang release]; [result release]; [super dealloc]; }
@end

@interface MPVPoiHit : NSObject
{
@public
  NSRect rect;
  MPVLabel *label;
}
@end
@implementation MPVPoiHit
- (void)dealloc { [label release]; [super dealloc]; }
@end

@interface MPVector (Private)
- (void)renderWorker:(id)arg;
- (void)decodeWorker:(id)arg;
- (void)fetchTileJSON;
- (void)scheduleNotify;
@end

@implementation MPVector

+ (MPVector *)shared
{
  static MPVector *v;
  if (!v) v = [MPVector new];
  return v;
}

- (id)init
{
  if ((self = [super init]))
    {
      data = [NSMutableDictionary new];
      dataPending = [NSMutableDictionary new];
      dataFailed = [NSMutableDictionary new];
      images = [NSMutableDictionary new];
      renderPending = [NSMutableSet new];
      renderQueue = [NSMutableArray new];
      renderCond = [NSCondition new];
      decodeQueue = [NSMutableArray new];
      decodeCond = [NSCondition new];
      poiHits = [NSMutableArray new];
      labelCache = [NSMutableDictionary new];
      cacheRoot = [[[[MPTileCache shared] cacheRoot] stringByAppendingPathComponent:@"vector"] retain];
      tileURL = [[[NSUserDefaults standardUserDefaults] stringForKey:@"MPVectorTileURL"] retain];
      [self fetchTileJSON];
      int i;
      for (i = 0; i < 3; i++)
        [NSThread detachNewThreadSelector:@selector(renderWorker:) toTarget:self withObject:nil];
      for (i = 0; i < 2; i++)
        [NSThread detachNewThreadSelector:@selector(decodeWorker:) toTarget:self withObject:nil];
    }
  return self;
}

- (void)fetchTileJSON
{
  if (fetchingTileJSON) return;
  fetchingTileJSON = YES;
  [[MPNet shared] get:@"https://tiles.openfreemap.org/planet" target:self action:@selector(gotTileJSON:) userInfo:nil];
}

- (void)gotTileJSON:(MPRequest *)r
{
  fetchingTileJSON = NO;
  NSArray *tiles = [[r JSON] objectForKey:@"tiles"];
  if ([tiles count])
    {
      NSString *u = [tiles objectAtIndex:0];
      if (![u isEqual:tileURL])
        {
          [tileURL release]; tileURL = [u copy];
          [[NSUserDefaults standardUserDefaults] setObject:u forKey:@"MPVectorTileURL"];
          [dataFailed removeAllObjects];
        }
      [self scheduleNotify];
    }
  else if (!tileURL)
    [self performSelector:@selector(fetchTileJSON) withObject:nil afterDelay:10];
}

- (void)scheduleNotify
{
  if (notifyScheduled) return;
  notifyScheduled = YES;
  [self performSelector:@selector(notify) withObject:nil afterDelay:0.0];
}

- (void)notify
{
  notifyScheduled = NO;
  [[NSNotificationCenter defaultCenter] postNotificationName:MPTilesChangedNotification object:self];
}

- (void)beginFrame { frame++; }

- (void)endFrame
{
  /* safety net: keep redrawing while work is outstanding */
  if ([renderPending count] || [dataPending count])
    [self performSelector:@selector(scheduleNotify) withObject:nil afterDelay:0.5];
  /* drop stale render jobs */
  [renderCond lock];
  NSUInteger i = 0;
  while (i < [renderQueue count])
    {
      MPVJob *j = [renderQueue objectAtIndex:i];
      if (j->frame + 3 < frame) { [renderPending removeObject:j->key]; [renderQueue removeObjectAtIndex:i]; }
      else i++;
    }
  [renderCond unlock];
  /* cancel unwanted downloads */
  NSEnumerator *e = [[dataPending allKeys] objectEnumerator];
  NSString *k;
  while ((k = [e nextObject]))
    {
      id r = [dataPending objectForKey:k];
      if ([r isKindOfClass:[MPRequest class]])
        {
          MPRequest *rq = r;
          if ([[(NSArray *)rq->userInfo objectAtIndex:1] unsignedLongValue] + 3 < frame)
            { [rq cancel]; [dataPending removeObjectForKey:k]; }
        }
    }
  /* LRU eviction */
  if ([images count] > 260)
    {
      NSArray *keys = [images keysSortedByValueUsingSelector:@selector(compareUse:)];
      NSUInteger n = [keys count] - 180, j;
      for (j = 0; j < n; j++) [images removeObjectForKey:[keys objectAtIndex:j]];
    }
  if ([data count] > 90)
    {
      NSArray *keys = [data allKeys];
      NSUInteger j;
      for (j = 0; j < [keys count] && [data count] > 70; j++)
        {
          MPVTile *t = [data objectForKey:[keys objectAtIndex:j]];
          if (t->used + 5 < frame) [data removeObjectForKey:[keys objectAtIndex:j]];
        }
    }
}

/* ---------------- data tiles ---------------- */

- (MPVTile *)dataTileZ:(int)z x:(int)x y:(int)y load:(BOOL)load
{
  NSString *k = [NSString stringWithFormat:@"%d/%d/%d", z, x, y];
  MPVTile *t = [data objectForKey:k];
  if (t) { t->used = frame; return t; }
  if (!load || !tileURL) return nil;
  id pend = [dataPending objectForKey:k];
  if (pend)
    {
      if ([pend isKindOfClass:[MPRequest class]])
        {
          MPRequest *r = pend;
          [r->userInfo release];
          r->userInfo = [[NSArray alloc] initWithObjects:k, [NSNumber numberWithUnsignedLong:frame], nil];
        }
      return nil;
    }
  NSDate *f = [dataFailed objectForKey:k];
  if (f && -[f timeIntervalSinceNow] < 30) return nil;
  NSMutableString *u = [[tileURL mutableCopy] autorelease];
  [u replaceOccurrencesOfString:@"{z}" withString:[NSString stringWithFormat:@"%d", z] options:0 range:NSMakeRange(0, [u length])];
  [u replaceOccurrencesOfString:@"{x}" withString:[NSString stringWithFormat:@"%d", x] options:0 range:NSMakeRange(0, [u length])];
  [u replaceOccurrencesOfString:@"{y}" withString:[NSString stringWithFormat:@"%d", y] options:0 range:NSMakeRange(0, [u length])];
  NSArray *parts = [tileURL pathComponents];
  NSString *ver = [parts count] > 5 ? [parts objectAtIndex:[parts count] - 4] : @"current";
  NSString *path = [cacheRoot stringByAppendingPathComponent:[NSString stringWithFormat:@"%@/%@.pbf", ver, k]];
  MPRequest *r = [[MPNet shared] tile:u cachePath:path target:self action:@selector(dataLoaded:)
                             userInfo:[NSArray arrayWithObjects:k, [NSNumber numberWithUnsignedLong:frame], nil]];
  r->maxAge = 60 * 86400;
  [dataPending setObject:r forKey:k];
  return nil;
}

- (void)dataLoaded:(MPRequest *)r
{
  NSString *k = [(NSArray *)r->userInfo objectAtIndex:0];
  if (![r ok])
    {
      [dataPending removeObjectForKey:k];
      [dataFailed setObject:[NSDate date] forKey:k];
      return;
    }
  NSArray *c = [k componentsSeparatedByString:@"/"];
  MPVDecodeJob *j = [[MPVDecodeJob new] autorelease];
  j->data = [[r data] retain];
  j->z = [[c objectAtIndex:0] intValue]; j->x = [[c objectAtIndex:1] intValue]; j->y = [[c objectAtIndex:2] intValue];
  j->key = [k copy];
  NSString *lang = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLanguage"];
  j->lang = lang ? [[@"name:" stringByAppendingString:lang] retain] : nil;
  [dataPending setObject:[NSNull null] forKey:k];
  [decodeCond lock];
  [decodeQueue addObject:j];
  [decodeCond signal];
  [decodeCond unlock];
}

- (void)decodeWorker:(id)arg
{
  for (;;)
    {
      NSAutoreleasePool *ap = [NSAutoreleasePool new];
      MPVDecodeJob *j;
      [decodeCond lock];
      while (![decodeQueue count]) [decodeCond wait];
      j = [[decodeQueue lastObject] retain];
      [decodeQueue removeLastObject];
      [decodeCond unlock];
      j->result = [decodeTile(j->data, j->z, j->x, j->y, j->lang) retain];
      [self performSelectorOnMainThread:@selector(decoded:) withObject:j waitUntilDone:NO];
      [j release];
      [ap release];
    }
}

- (void)decoded:(MPVDecodeJob *)j
{
  [dataPending removeObjectForKey:j->key];
  if (j->result) [data setObject:j->result forKey:j->key];
  [self scheduleNotify];
}

/* ---------------- raster tiles ---------------- */

- (NSImage *)imageForPalette:(MPPalette)p z:(int)z x:(int)x y:(int)y load:(BOOL)load loadedAt:(double *)t
{
  int n = 1 << z;
  if (y < 0 || y >= n || z < 0) return nil;
  x = ((x % n) + n) % n;
  NSString *k = [NSString stringWithFormat:@"%d/%d/%d/%d", p, z, x, y];
  MPVImage *e = [images objectForKey:k];
  if (e) { e->lastUsed = ++useCounter; if (t) *t = e->loadedAt; return e->image; }
  if (!load) return nil;
  if ([renderPending containsObject:k])
    {
      /* refresh the job's frame */
      [renderCond lock];
      NSEnumerator *en = [renderQueue objectEnumerator];
      MPVJob *j;
      while ((j = [en nextObject])) if ([j->key isEqual:k]) { j->frame = frame; break; }
      [renderCond unlock];
      return nil;
    }
  int dz = MIN(z, DATA_MAX_Z), sh = z - dz;
  MPVTile *dt = [self dataTileZ:dz x:x >> sh y:y >> sh load:YES];
  if (!dt) return nil;
  MPVJob *j = [[MPVJob new] autorelease];
  j->tile = [dt retain]; j->z = z; j->x = x; j->y = y; j->pal = p; j->key = [k copy]; j->frame = frame;
  [renderPending addObject:k];
  [renderCond lock];
  [renderQueue addObject:j];
  [renderCond signal];
  [renderCond unlock];
  return nil;
}

- (void)renderWorker:(id)arg
{
  for (;;)
    {
      NSAutoreleasePool *ap = [NSAutoreleasePool new];
      MPVJob *j;
      [renderCond lock];
      while (![renderQueue count]) [renderCond wait];
      j = [[renderQueue lastObject] retain];
      [renderQueue removeLastObject];
      [renderCond unlock];
      cairo_surface_t *sf = cairo_image_surface_create(CAIRO_FORMAT_RGB24, TILE_PX, TILE_PX);
      cairo_t *cr = cairo_create(sf);
      renderTile(cr, j->tile, j->z, j->x, j->y, j->pal);
      cairo_destroy(cr);
      cairo_surface_flush(sf);
      {
        const char *dd = getenv("MP_DUMP_DIR");
        if (dd)
          {
            char fn[512];
            snprintf(fn, sizeof fn, "%s/%d_%d_%d.png", dd, j->z, j->x, j->y);
            cairo_surface_write_to_png(sf, fn);
          }
      }
      unsigned char *src = cairo_image_surface_get_data(sf);
      int stride = cairo_image_surface_get_stride(sf), yy, xx;
      unsigned char *dst = malloc(TILE_PX * TILE_PX * 3);
      for (yy = 0; yy < TILE_PX; yy++)
        {
          uint32_t *row = (uint32_t *)(src + yy * stride);
          unsigned char *o = dst + yy * TILE_PX * 3;
          for (xx = 0; xx < TILE_PX; xx++)
            {
              uint32_t v = row[xx];
              o[xx * 3] = (v >> 16) & 255; o[xx * 3 + 1] = (v >> 8) & 255; o[xx * 3 + 2] = v & 255;
            }
        }
      cairo_surface_destroy(sf);
      j->pixels = dst;
      [self performSelectorOnMainThread:@selector(rendered:) withObject:j waitUntilDone:NO];
      [j release];
      [ap release];
    }
}

- (void)rendered:(MPVJob *)j
{
  [renderPending removeObject:j->key];
  NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:TILE_PX
                              pixelsHigh:TILE_PX bitsPerSample:8 samplesPerPixel:3 hasAlpha:NO isPlanar:NO
                              colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:TILE_PX * 3 bitsPerPixel:24] autorelease];
  memcpy([rep bitmapData], j->pixels, TILE_PX * TILE_PX * 3);
  NSImage *img = [[[NSImage alloc] initWithSize:NSMakeSize(TILE_PX, TILE_PX)] autorelease];
  [img addRepresentation:rep];
  MPVImage *e = [[MPVImage new] autorelease];
  e->image = [img retain];
  e->loadedAt = [NSDate timeIntervalSinceReferenceDate];
  e->lastUsed = ++useCounter;
  [images setObject:e forKey:j->key];
  [self scheduleNotify];
}

/* ---------------- labels ---------------- */

typedef struct { NSFont *font; unsigned color, halo; double haloA; BOOL caps; double tracking; } LStyle;

- (NSImage *)labelImage:(NSString *)text style:(LStyle)st
{
  NSString *key = [NSString stringWithFormat:@"%@|%@|%g|%06X|%06X|%g|%d", text, [st.font fontName], [st.font pointSize],
                            st.color, st.halo, st.haloA, st.caps];
  NSImage *img = [labelCache objectForKey:key];
  if (img) return img;
  NSString *s = st.caps ? [text uppercaseString] : text;
  NSMutableDictionary *at = [NSMutableDictionary dictionaryWithObjectsAndKeys:st.font, NSFontAttributeName,
                                                 MPHex(st.color), NSForegroundColorAttributeName, nil];
  if (st.tracking > 0) [at setObject:[NSNumber numberWithDouble:st.tracking] forKey:NSKernAttributeName];
  NSArray *lines = [s componentsSeparatedByString:@"\n"];
  CGFloat w = 0, lh = [st.font pointSize] * 1.25;
  NSEnumerator *e = [lines objectEnumerator];
  NSString *ln;
  while ((ln = [e nextObject])) w = MAX(w, [ln sizeWithAttributes:at].width);
  NSSize sz = NSMakeSize(ceil(w) + 6, ceil(lh * [lines count]) + 4);
  img = [[[NSImage alloc] initWithSize:sz] autorelease];
  [img lockFocus];
  NSMutableDictionary *ha = [[at mutableCopy] autorelease];
  [ha setObject:MPHexA(st.halo, st.haloA) forKey:NSForegroundColorAttributeName];
  NSUInteger i;
  for (i = 0; i < [lines count]; i++)
    {
      NSString *l = [lines objectAtIndex:i];
      CGFloat lw = [l sizeWithAttributes:at].width;
      NSPoint p = NSMakePoint(round((sz.width - lw) / 2), sz.height - 2 - lh * (i + 1) + [st.font pointSize] * 0.1);
      if (st.haloA > 0)
        {
          int dx, dy;
          for (dx = -1; dx <= 1; dx++)
            for (dy = -1; dy <= 1; dy++)
              if (dx || dy) [l drawAtPoint:NSMakePoint(p.x + dx * 1.3, p.y + dy * 1.3) withAttributes:ha];
        }
      [l drawAtPoint:p withAttributes:at];
    }
  [img unlockFocus];
  if ([labelCache count] > 3000) [labelCache removeAllObjects];
  [labelCache setObject:img forKey:key];
  return img;
}

- (NSImage *)badgeImage:(NSString *)glyph color:(unsigned)c size:(CGFloat)d
{
  NSString *key = [NSString stringWithFormat:@"badge|%@|%06X|%g", glyph, c, d];
  NSImage *img = [labelCache objectForKey:key];
  if (img) return img;
  img = [[[NSImage alloc] initWithSize:NSMakeSize(d + 4, d + 4)] autorelease];
  [img lockFocus];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:0 yBy:d + 4]; [t scaleXBy:1 yBy:-1]; [t concat];
  [[NSColor colorWithCalibratedWhite:1 alpha:0.95] set];
  [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(0.5, 0.5, d + 3, d + 3)] fill];
  [MPGlyphs drawBadge:glyph inRect:NSMakeRect(2, 2, d, d) color:MPHex(c)];
  [img unlockFocus];
  [labelCache setObject:img forKey:key];
  return img;
}

static void poiStyle(MPVLabel *l, NSString **glyph, unsigned *color)
{
  NSString *c = l->cls, *s = l->sub;
  NSString *g = @"poi"; unsigned col = 0x7F868E;
  if ([c isEqual:@"restaurant"] || [c isEqual:@"fast_food"]) { g = @"cutlery"; col = 0xD9873A; }
  else if ([c isEqual:@"cafe"]) { g = @"cup"; col = 0xB0773F; }
  else if ([c isEqual:@"bar"] || [c isEqual:@"beer"]) { g = @"wineglass"; col = 0xD9873A; }
  else if ([c isEqual:@"ice_cream"]) { g = @"cup"; col = 0xD96F92; }
  else if ([c isEqual:@"grocery"] || [s isEqual:@"supermarket"]) { g = @"cart"; col = 0xCC9A2A; }
  else if ([c isEqual:@"bakery"]) { g = @"basket"; col = 0xCC9A2A; }
  else if ([c isEqual:@"shop"] || [c isEqual:@"clothing_store"] || [c isEqual:@"jewelry"] || [c isEqual:@"gift"]
           || [c isEqual:@"furniture"] || [c isEqual:@"mobile_phone"] || [c isEqual:@"books"])
    { g = [c isEqual:@"clothing_store"] ? @"tshirt" : [c isEqual:@"books"] ? @"book" : @"bag"; col = 0xCC9A2A; }
  else if ([c isEqual:@"lodging"]) { g = @"bed"; col = 0x8F63BF; }
  else if ([c isEqual:@"hospital"]) { g = @"cross"; col = 0xCF4B40; }
  else if ([c isEqual:@"pharmacy"]) { g = @"pill"; col = 0xCF4B40; }
  else if ([c isEqual:@"doctors"] || [c isEqual:@"dentist"] || [c isEqual:@"veterinary"]) { g = @"medkit"; col = 0xCF4B40; }
  else if ([c isEqual:@"school"] || [c isEqual:@"college"] || [c isEqual:@"kindergarten"]) { g = @"graduationcap"; col = 0x8C7254; }
  else if ([c isEqual:@"library"]) { g = @"book"; col = 0x8C7254; }
  else if ([c isEqual:@"town_hall"]) { g = @"building"; col = 0x7F868E; }
  else if ([c isEqual:@"post"]) { g = @"envelope"; col = 0x7F868E; }
  else if ([c isEqual:@"police"]) { g = @"shield"; col = 0x3D6CC8; }
  else if ([c isEqual:@"fire_station"]) { g = @"shield"; col = 0xCF4B40; }
  else if ([c isEqual:@"bank"] || [s isEqual:@"atm"]) { g = @"banknote"; col = 0x7F868E; }
  else if ([c isEqual:@"attraction"]) { g = @"star-solid"; col = 0xC94A6B; }
  else if ([c isEqual:@"museum"] || [c isEqual:@"art_gallery"]) { g = @"museum"; col = 0xC94A6B; }
  else if ([c isEqual:@"theatre"] || [c isEqual:@"cinema"]) { g = @"ticket"; col = 0xC94A6B; }
  else if ([c isEqual:@"music"]) { g = @"music"; col = 0xC94A6B; }
  else if ([c isEqual:@"castle"] || [c isEqual:@"monument"]) { g = @"museum"; col = 0x8C7254; }
  else if ([c isEqual:@"park"] || [c isEqual:@"garden"] || [c isEqual:@"playground"] || [c isEqual:@"campsite"]) { g = @"tree"; col = 0x4A9A5E; }
  else if ([c isEqual:@"zoo"]) { g = @"paw"; col = 0x4A9A5E; }
  else if ([c isEqual:@"place_of_worship"]) { g = @"church"; col = 0x7F868E; }
  else if ([c isEqual:@"bus"]) { g = @"bus"; col = 0x3D6CC8; }
  else if ([c isEqual:@"railway"]) { g = [s isEqual:@"tram_stop"] ? @"tram" : @"train"; col = 0x3D6CC8; }
  else if ([c isEqual:@"aerialway"]) { g = @"tram"; col = 0x3D6CC8; }
  else if ([c isEqual:@"airport"]) { g = @"airplane"; col = 0x3D6CC8; }
  else if ([c isEqual:@"harbor"] || [s isEqual:@"ferry_terminal"]) { g = @"ship"; col = 0x3D6CC8; }
  else if ([c isEqual:@"parking"]) { g = @"parking"; col = 0x3D6CC8; }
  else if ([c isEqual:@"fuel"]) { g = @"fuel"; col = 0x3D6CC8; }
  else if ([s isEqual:@"charging_station"]) { g = @"charger"; col = 0x3AA266; }
  else if ([c isEqual:@"car"]) { g = @"car"; col = 0x3D6CC8; }
  else if ([c isEqual:@"bicycle"] || [c isEqual:@"bicycle_rental"]) { g = @"bike"; col = 0x3D6CC8; }
  else if ([c isEqual:@"stadium"] || [c isEqual:@"sports"] || [c isEqual:@"fitness"] || [c isEqual:@"swimming"]
           || [c isEqual:@"golf"]) { g = [c isEqual:@"swimming"] ? @"drop" : [c isEqual:@"golf"] ? @"flag" : @"dumbbell"; col = 0x3794A8; }
  else if ([c isEqual:@"information"]) { g = @"info"; col = 0x3D6CC8; }
  else if ([c isEqual:@"toilets"]) { g = @"toilet"; col = 0x7F868E; }
  else if ([c isEqual:@"drinking_water"]) { g = @"drop"; col = 0x3D6CC8; }
  else if ([c isEqual:@"hairdresser"] || [c isEqual:@"beauty"]) { g = @"scissors"; col = 0xC94A6B; }
  else if ([c isEqual:@"laundry"]) { g = @"drop"; col = 0x7F868E; }
  *glyph = g; *color = col;
}

static int poiMaxRank(double z)
{
  if (z < 14) return 0;
  if (z < 15) return 3;
  if (z < 16) return 8;
  if (z < 17) return 18;
  return 999;
}

typedef struct { MPVLabel *l; NSPoint p; int pri; } LCand;
static int cmpCand(const void *a, const void *b)
{
  return ((const LCand *)a)->pri - ((const LCand *)b)->pri;
}

static BOOL collides(NSRect r, NSRect *boxes, int n)
{
  int i;
  for (i = 0; i < n; i++) if (NSIntersectsRect(r, boxes[i])) return YES;
  return NO;
}

- (void)setSuppressedPoints:(NSArray *)pts
{
  [suppressed autorelease];
  suppressed = [pts retain];
}

- (void)drawLabelsInView:(NSView *)v palette:(MPPalette)pal labelsOnImagery:(BOOL)imagery
{
  double zoom = [(MPMapView *)v zoom];
  NSRect b = [v bounds];
  int dz = (int)floor(zoom + 0.35);
  if (dz > DATA_MAX_Z) dz = DATA_MAX_Z;
  if (dz < 0) dz = 0;
  [poiHits removeAllObjects];
  /* visible data tiles */
  MPCoord tl = [(MPMapView *)v coordForPoint:NSMakePoint(0, 0)], br = [(MPMapView *)v coordForPoint:NSMakePoint(b.size.width, b.size.height)];
  int n = 1 << dz;
  int x0 = (int)floor(MPLonToX(tl.lon) * n), x1 = (int)floor(MPLonToX(br.lon) * n);
  int y0 = (int)floor(MPLatToY(tl.lat) * n), y1 = (int)floor(MPLatToY(br.lat) * n);
  if (x1 < x0) x1 += n;
  if (x1 - x0 > 12 || y1 - y0 > 12) return;
  NSMutableArray *cands = [NSMutableArray array];
  int tx, ty;
  for (ty = MAX(0, y0); ty <= MIN(n - 1, y1); ty++)
    for (tx = x0; tx <= x1; tx++)
      {
        int wx = ((tx % n) + n) % n;
        MPVTile *t = [self dataTileZ:dz x:wx y:ty load:YES];
        int pz = dz;
        while (!t && pz > 0)
          {
            pz--;
            t = [self dataTileZ:pz x:wx >> (dz - pz) y:ty >> (dz - pz) load:NO];
          }
        if (t && ![cands containsObject:t]) [cands addObject:t];
      }
  /* collect on-screen candidates, then sort by priority */
  NSUInteger cap = 1024, cnt = 0, i;
  LCand *arr = malloc(sizeof(LCand) * cap);
  NSEnumerator *e = [cands objectEnumerator];
  MPVTile *t;
  int maxRank = poiMaxRank(zoom);
  if ([suppressed count] >= 5) maxRank = MIN(maxRank, zoom < 17 ? 1 : 4);   /* results on the map: calmer base map */
  MPMapView *mv = (MPMapView *)v;
  while ((t = [e nextObject]))
    {
      NSEnumerator *le = [t->labels objectEnumerator];
      MPVLabel *l;
      while ((l = [le nextObject]))
        {
          switch (l->type)
            {
            case LB_POI: if (l->rank > maxRank || (imagery && zoom < 16)) continue; break;
            case LB_HOUSE: if (zoom < 17.3 || imagery) continue; break;
            case LB_ROAD: if (zoom < 12 || (l->code > T_TERTIARY && zoom < 14.5) || (l->code >= T_PATH && zoom < 16)) continue; break;
            case LB_SHIELD: if (zoom < 7) continue; break;
            case LB_PLACE:
              if ([l->cls isEqual:@"country"] && zoom > 7) continue;
              if ([l->cls isEqual:@"state"] && (zoom < 4 || zoom > 9)) continue;
              if (([l->cls isEqual:@"city"]) && zoom > 16) continue;
              if (([l->cls isEqual:@"village"] || [l->cls isEqual:@"hamlet"]) && zoom < 11) continue;
              if (([l->cls isEqual:@"suburb"] || [l->cls isEqual:@"borough"]) && (zoom < 11 || zoom > 16)) continue;
              if (([l->cls isEqual:@"quarter"] || [l->cls isEqual:@"neighbourhood"]) && (zoom < 13.5 || zoom > 17.5)) continue;
              if ([l->cls isEqual:@"town"] && zoom < 8) continue;
              if ([l->cls isEqual:@"isolated_dwelling"] || [l->cls isEqual:@"locality"]) { if (zoom < 15) continue; }
              break;
            case LB_WATER: if (zoom < 6 && ![l->cls isEqual:@"ocean"] && ![l->cls isEqual:@"sea"]) continue; break;
            case LB_PEAK: if (zoom < 11) continue; break;
            case LB_AERO: if (zoom < 10) continue; break;
            }
          NSPoint p = [mv pointForWorldX:l->wx y:l->wy];
          if (p.x < -100 || p.y < -60 || p.x > b.size.width + 100 || p.y > b.size.height + 60) continue;
          if (cnt == cap) { cap *= 2; arr = realloc(arr, sizeof(LCand) * cap); }
          arr[cnt].l = l; arr[cnt].p = p; arr[cnt].pri = l->priority; cnt++;
        }
    }
  qsort(arr, cnt, sizeof(LCand), cmpCand);
  int nb = 0, capb = 512;
  NSRect *boxes = malloc(sizeof(NSRect) * capb);
  NSMutableDictionary *placedText = [NSMutableDictionary dictionary];
  BOOL dark = (pal == MPPaletteDark) || imagery;
  unsigned halo = dark ? 0x1A1A1A : 0xFFFFFF;
  double haloA = dark ? 0.75 : 0.92;
  double worldPx = 256.0 * pow(2.0, zoom);
  int drawn = 0;
  for (i = 0; i < cnt && drawn < 260; i++)
    {
      MPVLabel *l = arr[i].l;
      NSPoint p = arr[i].p;
      LStyle st;
      st.halo = halo; st.haloA = haloA; st.caps = NO; st.tracking = 0;
      NSString *glyph = nil; unsigned gcol = 0;
      switch (l->type)
        {
        case LB_PLACE:
          if ([l->cls isEqual:@"country"]) { st.font = MPFont(zoom < 4 ? 12 : 14, MPWeightBold); st.color = dark ? 0xDADDE0 : 0x4A4652; st.caps = YES; st.tracking = 1.2; }
          else if ([l->cls isEqual:@"state"]) { st.font = MPFont(11.5, MPWeightSemibold); st.color = dark ? 0x9C9EA4 : 0x857F8C; st.caps = YES; st.tracking = 1.0; }
          else if ([l->cls isEqual:@"city"]) { st.font = MPFont(zoom < 8 ? 13 : zoom < 11 ? 15.5 : 17.5, MPWeightBold); st.color = dark ? 0xE7E9EB : 0x2B2F34; }
          else if ([l->cls isEqual:@"town"]) { st.font = MPFont(zoom < 11 ? 12.5 : 14.5, MPWeightSemibold); st.color = dark ? 0xDADDE0 : 0x3C4148; }
          else if ([l->cls isEqual:@"village"] || [l->cls isEqual:@"hamlet"]) { st.font = MPFont(12.5, MPWeightSemibold); st.color = dark ? 0xC7CBD0 : 0x4B5057; }
          else { st.font = MPFont(zoom < 14 ? 11 : 11.5, MPWeightSemibold); st.color = dark ? 0xA4A9AF : 0x837E88; st.caps = YES; st.tracking = 0.8; }
          break;
        case LB_POI:
          poiStyle(l, &glyph, &gcol);
          st.font = MPFont(11.5, MPWeightSemibold); st.color = gcol;
          if (dark) { st.color = gcol; }
          break;
        case LB_ROAD:
          st.font = MPFont(l->code <= T_SECONDARY ? 11.5 : 10.5, MPWeightMedium); st.color = dark ? 0xBEC2C7 : 0x595D62;
          break;
        case LB_SHIELD:
          st.font = MPFont(10, MPWeightBold); st.color = 0xFFFFFF; st.haloA = 0;
          break;
        case LB_WATER:
          st.font = [[NSFontManager sharedFontManager] convertFont:MPFont(12, MPWeightMedium) toHaveTrait:NSItalicFontMask];
          if (!st.font) st.font = MPFont(12, MPWeightMedium);
          st.color = dark ? 0x84A9D3 : 0x4F7FB3; st.haloA = dark ? 0.5 : 0.6; st.halo = dark ? 0x1F3B55 : 0xC4D6E4;
          break;
        case LB_PEAK: st.font = MPFont(10.5, MPWeightMedium); st.color = dark ? 0xC9B48F : 0x7A6447; break;
        case LB_AERO: st.font = MPFont(11.5, MPWeightSemibold); st.color = 0x3D6CC8; glyph = @"airplane"; gcol = 0x3D6CC8; break;
        case LB_HOUSE: st.font = MPFont(9.5, MPWeightRegular); st.color = dark ? 0x7F868E : 0x9A958E; st.haloA = 0.6; break;
        }
      /* repeated names (roads across tiles) */
      NSValue *prev = [placedText objectForKey:l->text];
      if (prev)
        {
          NSPoint q = [prev pointValue];
          double minD = (l->type == LB_ROAD || l->type == LB_SHIELD) ? 260 : 120;
          if (hypot(q.x - p.x, q.y - p.y) < minD) continue;
        }
      if (l->type == LB_POI && [suppressed count])
        {
          NSEnumerator *se = [suppressed objectEnumerator];
          NSValue *sv; BOOL skip = NO;
          while ((sv = [se nextObject]))
            {
              NSPoint q = [sv pointValue];
              if (fabs(q.x - p.x) < 16 && fabs(q.y - p.y) < 16) { skip = YES; break; }
            }
          if (skip) continue;
        }
      if (l->type == LB_SHIELD)
        {
          NSString *txt = l->text;
          CGFloat w = MPTextWidth(txt, st.font) + 10, h = 15;
          NSRect r = NSMakeRect(round(p.x - w / 2), round(p.y - h / 2), w, h);
          if (collides(NSInsetRect(r, -4, -4), boxes, nb)) continue;
          unsigned bg = l->code == T_MOTORWAY ? 0x3560B8 : l->code == T_TRUNK ? 0x3A7F5A : 0xD29A45;
          MPFillRound(r, 3, [NSColor whiteColor]);
          MPFillRound(NSInsetRect(r, 1, 1), 2.5, MPHex(bg));
          MPDrawTextCentered(txt, NSOffsetRect(r, 0, 0.5), st.font, [NSColor whiteColor]);
          boxes[nb++] = NSInsetRect(r, -4, -4);
        }
      else
        {
          NSImage *img = [self labelImage:l->text style:st];
          NSSize sz = [img size];
          NSRect r;
          if (l->type == LB_ROAD || (l->type == LB_WATER && l->run > 0))
            {
              double runPx = l->run * worldPx;
              if (runPx < sz.width + 8) continue;
              double a = l->angle;
              if (a > M_PI / 2) a -= M_PI;
              if (a < -M_PI / 2) a += M_PI;
              double ca = fabs(cos(a)), sa = fabs(sin(a));
              double bw = sz.width * ca + sz.height * sa, bh = sz.width * sa + sz.height * ca;
              r = NSMakeRect(p.x - bw / 2, p.y - bh / 2, bw, bh);
              if (collides(NSInsetRect(r, -2, -2), boxes, nb)) continue;
              [NSGraphicsContext saveGraphicsState];
              NSAffineTransform *tr = [NSAffineTransform transform];
              [tr translateXBy:p.x yBy:p.y];
              [tr rotateByRadians:a];
              [tr concat];
              [img drawInRect:NSMakeRect(-sz.width / 2, -sz.height / 2, sz.width, sz.height) fromRect:NSZeroRect
                    operation:NSCompositeSourceOver fraction:1 respectFlipped:YES hints:nil];
              [NSGraphicsContext restoreGraphicsState];
            }
          else if (glyph)
            {
              CGFloat d = l->type == LB_POI ? 17 : 18;
              NSImage *bi = [self badgeImage:glyph color:gcol size:d];
              NSSize bs = [bi size];
              NSRect ir = NSMakeRect(round(p.x - bs.width / 2), round(p.y - bs.height / 2), bs.width, bs.height);
              NSRect tr = NSMakeRect(round(p.x - sz.width / 2), NSMaxY(ir) - 1, sz.width, sz.height);
              BOOL showText = YES;
              if (collides(NSInsetRect(ir, -1, -1), boxes, nb)) continue;
              if (collides(tr, boxes, nb)) showText = NO;
              if (!showText && l->type == LB_POI && zoom < 17) continue;
              [bi drawInRect:ir fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1 respectFlipped:YES hints:nil];
              if (showText)
                [img drawInRect:tr fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1 respectFlipped:YES hints:nil];
              r = showText ? NSUnionRect(ir, tr) : ir;
              if (l->type == LB_POI)
                {
                  MPVPoiHit *h = [[MPVPoiHit new] autorelease];
                  h->rect = NSInsetRect(r, -3, -3);
                  h->label = [l retain];
                  [poiHits addObject:h];
                }
            }
          else
            {
              r = NSMakeRect(round(p.x - sz.width / 2), round(p.y - sz.height / 2), sz.width, sz.height);
              if (collides(NSInsetRect(r, -3, -2), boxes, nb)) continue;
              [img drawInRect:r fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1 respectFlipped:YES hints:nil];
            }
          if (nb + 1 >= capb) { capb *= 2; boxes = realloc(boxes, sizeof(NSRect) * capb); }
          boxes[nb++] = NSInsetRect(r, -3, -2);
        }
      [placedText setObject:[NSValue valueWithPoint:p] forKey:l->text];
      drawn++;
    }
  free(boxes);
  free(arr);
}

- (MPPlace *)poiAtPoint:(NSPoint)p
{
  NSEnumerator *e = [poiHits reverseObjectEnumerator];
  MPVPoiHit *h;
  while ((h = [e nextObject]))
    if (NSPointInRect(p, h->rect))
      {
        MPVLabel *l = h->label;
        MPPlace *pl = [MPPlace placeWithName:l->text coord:MPCoordMake(MPYToLat(l->wy), MPXToLon(l->wx))];
        long long id = l->osmId / 10;
        int ty = (int)(l->osmId % 10);
        pl->osmType = [(ty == 1 ? @"N" : ty == 2 ? @"W" : @"R") retain];
        pl->osmId = id;
        NSString *keys[] = { @"amenity", @"shop", @"tourism", @"leisure", @"railway", @"historic" };
        int i;
        NSString *v = [l->sub length] ? l->sub : l->cls;
        for (i = 0; i < 6; i++)
          if ([MPPlace categoryForKey:keys[i] value:v label:NULL glyph:NULL color:NULL])
            { [pl applyCategoryFromKey:keys[i] value:v]; break; }
        return pl;
      }
  return nil;
}
@end

@implementation MPVImage (Sort)
- (NSComparisonResult)compareUse:(MPVImage *)o
{
  return lastUsed < o->lastUsed ? NSOrderedAscending : lastUsed > o->lastUsed ? NSOrderedDescending : NSOrderedSame;
}
@end
