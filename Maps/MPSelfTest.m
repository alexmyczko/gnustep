/* MPSelfTest — offline checks of the model code (build with `make selftest=yes`,
   run with `./Maps.app/Maps -MPSelfTest YES`). Prints results and exits. */
#import <AppKit/AppKit.h>
#import "MPGeo.h"
#import "MPPlace.h"
#import "MPAppController.h"

static int pass, fail;
static void check(BOOL ok, NSString *what)
{
  if (ok) pass++; else fail++;
  fprintf(stderr, "%s %s\n", ok ? "ok  " : "FAIL", [what UTF8String]);
}

static NSDate *localDate(int y, int mo, int d, int h, int mi)
{
  return [NSCalendarDate dateWithYear:y month:mo day:d hour:h minute:mi second:0
                             timeZone:[NSTimeZone localTimeZone]];
}

void MPRunSelfTest(MPAppController *app)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];

  /* projection round trip */
  double lat = 52.5163, lon = 13.3777;
  check(fabs(MPYToLat(MPLatToY(lat)) - lat) < 1e-9 && fabs(MPXToLon(MPLonToX(lon)) - lon) < 1e-9,
        @"mercator round trip");
  check(fabs(MPLonToX(0) - 0.5) < 1e-12 && fabs(MPLatToY(0) - 0.5) < 1e-12, @"mercator origin");

  /* distance / bearing: Brandenburg Gate -> Alexanderplatz is about 2.6 km east */
  MPCoord a = MPCoordMake(52.5163, 13.3777), b = MPCoordMake(52.5219, 13.4132);
  double d = MPDistance(a, b);
  check(d > 2300 && d < 2700, [NSString stringWithFormat:@"distance %.0f m", d]);
  double br = MPBearing(a, b);
  check(br > 60 && br < 80, [NSString stringWithFormat:@"bearing %.1f°", br]);

  /* polyline (Google's documented example, precision 5) */
  NSData *pl = MPDecodePolyline(@"_p~iF~ps|U_ulLnnqC_mqNvxq`@", 5);
  const MPCoord *pt = [pl bytes];
  check([pl length] == 3 * sizeof(MPCoord) && fabs(pt[0].lat - 38.5) < 1e-6
        && fabs(pt[0].lon + 120.2) < 1e-6 && fabs(pt[2].lat - 43.252) < 1e-6
        && fabs(pt[2].lon + 126.453) < 1e-6, @"polyline decode");

  MPCoord mn, mx;
  MPCoordBounds(pt, 3, &mn, &mx);
  check(fabs(mn.lat - 38.5) < 1e-6 && fabs(mx.lon + 120.2) < 1e-6, @"coord bounds");

  check([MPURLEncode(@"a b&c=ü") isEqual:@"a%20b%26c%3D%C3%BC"],
        [NSString stringWithFormat:@"url encode (%@)", MPURLEncode(@"a b&c=ü")]);
  check([MPFormatDuration(3780) rangeOfString:@"1 hr"].location != NSNotFound,
        [NSString stringWithFormat:@"duration (%@)", MPFormatDuration(3780)]);

  /* categories */
  NSString *l = nil, *g = nil; NSColor *c = nil;
  BOOL ok = [MPPlace categoryForKey:@"amenity" value:@"cafe" label:&l glyph:&g color:&c];
  check(ok && [l length] && [g length] && c, [NSString stringWithFormat:@"category cafe (%@, %@)", l, g]);

  /* place plist round trip */
  MPPlace *p = [MPPlace placeWithName:@"Test" coord:a];
  MPPlace *q = [MPPlace fromPlist:[p plist]];
  check([[q name] isEqual:@"Test"] && fabs([q coord].lat - a.lat) < 1e-9, @"place plist round trip");

  /* opening hours; 2026-12-28 is a Monday */
  MPOpeningHours *h = [MPOpeningHours parse:@"Mo-Fr 09:00-18:00; Sa 10:00-14:00; Su off"];
  check([h parsed], @"hours parse");
  check([h isOpenAt:localDate(2026, 12, 28, 10, 0)], @"hours open Mon 10:00");
  check(![h isOpenAt:localDate(2026, 12, 28, 19, 0)], @"hours closed Mon 19:00");
  check([h isOpenAt:localDate(2027, 1, 2, 13, 59)], @"hours open Sat 13:59");
  check(![h isOpenAt:localDate(2027, 1, 3, 12, 0)], @"hours closed Sun");
  MPOpeningHours *night = [MPOpeningHours parse:@"Mo-Su 18:00-02:00"];
  check([night isOpenAt:localDate(2026, 12, 29, 1, 0)], @"hours past midnight");
  check([[MPOpeningHours parse:@"24/7"] isOpenAt:localDate(2026, 12, 30, 4, 0)], @"hours 24/7");

  fprintf(stderr, "self-test: %d passed, %d failed\n", pass, fail);
  [pool release];
  exit(fail ? 1 : 0);
}
