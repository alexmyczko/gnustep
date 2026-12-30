#import "MPGeo.h"
#include <math.h>

#define DEG (M_PI / 180.0)

double MPLonToX(double lon) { return (lon + 180.0) / 360.0; }

double MPLatToY(double lat)
{
  if (lat > 85.05112878) lat = 85.05112878;
  if (lat < -85.05112878) lat = -85.05112878;
  double s = sin(lat * DEG);
  return 0.5 - log((1 + s) / (1 - s)) / (4 * M_PI);
}

double MPXToLon(double x) { return x * 360.0 - 180.0; }

double MPYToLat(double y)
{
  double n = M_PI - 2.0 * M_PI * y;
  return 180.0 / M_PI * atan(0.5 * (exp(n) - exp(-n)));
}

double MPDistance(MPCoord a, MPCoord b)
{
  double R = 6371008.8;
  double dlat = (b.lat - a.lat) * DEG, dlon = (b.lon - a.lon) * DEG;
  double h = sin(dlat / 2) * sin(dlat / 2)
    + cos(a.lat * DEG) * cos(b.lat * DEG) * sin(dlon / 2) * sin(dlon / 2);
  return 2 * R * asin(MIN(1.0, sqrt(h)));
}

double MPBearing(MPCoord a, MPCoord b)
{
  double y = sin((b.lon - a.lon) * DEG) * cos(b.lat * DEG);
  double x = cos(a.lat * DEG) * sin(b.lat * DEG)
    - sin(a.lat * DEG) * cos(b.lat * DEG) * cos((b.lon - a.lon) * DEG);
  double br = atan2(y, x) / DEG;
  return fmod(br + 360.0, 360.0);
}

NSString *MPCompassName(double b)
{
  static NSString *n[] = { @"north", @"northeast", @"east", @"southeast",
    @"south", @"southwest", @"west", @"northwest" };
  int i = (int)floor(fmod(b + 22.5 + 360.0, 360.0) / 45.0) % 8;
  return n[i];
}

BOOL MPUseMetric(void)
{
  NSString *u = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPUnits"];
  if ([u isEqualToString:@"imperial"]) return NO;
  if ([u isEqualToString:@"metric"]) return YES;
  NSString *lang = [[[NSProcessInfo processInfo] environment] objectForKey:@"LANG"];
  if ([lang hasPrefix:@"en_US"] || [lang hasPrefix:@"en_GB"] || [lang hasPrefix:@"my_MM"]
      || [lang hasPrefix:@"en_LR"])
    return NO;
  return YES;
}

NSString *MPFormatDistance(double m)
{
  if (MPUseMetric())
    {
      if (m < 50) return [NSString stringWithFormat:@"%.0f m", m];
      if (m < 1000) return [NSString stringWithFormat:@"%.0f m", round(m / 10) * 10];
      if (m < 10000) return [NSString stringWithFormat:@"%.1f km", m / 1000.0];
      return [NSString stringWithFormat:@"%.0f km", m / 1000.0];
    }
  double ft = m / 0.3048, mi = m / 1609.344;
  if (mi < 0.1) return [NSString stringWithFormat:@"%.0f ft", round(ft / 10) * 10];
  if (mi < 10) return [NSString stringWithFormat:@"%.1f mi", mi];
  return [NSString stringWithFormat:@"%.0f mi", mi];
}

NSString *MPFormatDuration(double s)
{
  long min = lround(s / 60.0);
  if (min < 1) return @"1 min";
  if (min < 60) return [NSString stringWithFormat:@"%ld min", min];
  long h = min / 60; min %= 60;
  if (h >= 24)
    {
      long d = h / 24; h %= 24;
      return [NSString stringWithFormat:@"%ld d %ld hr", d, h];
    }
  if (min == 0) return [NSString stringWithFormat:@"%ld hr", h];
  return [NSString stringWithFormat:@"%ld hr %ld min", h, min];
}

NSString *MPFormatClock(NSDate *d)
{
  NSCalendarDate *c = [d dateWithCalendarFormat:nil timeZone:nil];
  if (!MPUseMetric())
    {
      int h = [c hourOfDay] % 12; if (h == 0) h = 12;
      return [NSString stringWithFormat:@"%d:%02d %s", h, [c minuteOfHour],
                       [c hourOfDay] < 12 ? "AM" : "PM"];
    }
  return [NSString stringWithFormat:@"%02d:%02d", [c hourOfDay], [c minuteOfHour]];
}

NSString *MPFormatCoord(MPCoord c)
{
  return [NSString stringWithFormat:@"%.5f° %@, %.5f° %@",
                   fabs(c.lat), c.lat >= 0 ? @"N" : @"S",
                   fabs(c.lon), c.lon >= 0 ? @"E" : @"W"];
}

NSData *MPDecodePolyline(NSString *s, int precision)
{
  const char *p = [s UTF8String];
  size_t len = strlen(p), i = 0;
  double f = pow(10, precision);
  long lat = 0, lon = 0;
  NSMutableData *d = [NSMutableData dataWithCapacity:len * 4];
  while (i < len)
    {
      long v[2];
      int k;
      for (k = 0; k < 2; k++)
        {
          long result = 0; int shift = 0, b;
          do {
            if (i >= len) return d;
            b = p[i++] - 63;
            result |= (long)(b & 0x1f) << shift;
            shift += 5;
          } while (b >= 0x20);
          v[k] = (result & 1) ? ~(result >> 1) : (result >> 1);
        }
      lat += v[0]; lon += v[1];
      MPCoord c = MPCoordMake(lat / f, lon / f);
      [d appendBytes:&c length:sizeof c];
    }
  return d;
}

void MPCoordBounds(const MPCoord *pts, NSUInteger n, MPCoord *mn, MPCoord *mx)
{
  NSUInteger i;
  *mn = MPCoordMake(90, 180); *mx = MPCoordMake(-90, -180);
  for (i = 0; i < n; i++)
    {
      if (pts[i].lat < mn->lat) mn->lat = pts[i].lat;
      if (pts[i].lon < mn->lon) mn->lon = pts[i].lon;
      if (pts[i].lat > mx->lat) mx->lat = pts[i].lat;
      if (pts[i].lon > mx->lon) mx->lon = pts[i].lon;
    }
}

NSString *MPURLEncode(NSString *s)
{
  const unsigned char *p = (const unsigned char *)[s UTF8String];
  NSMutableString *r = [NSMutableString string];
  for (; *p; p++)
    {
      unsigned char c = *p;
      if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
          || c == '-' || c == '_' || c == '.' || c == '~')
        [r appendFormat:@"%c", c];
      else
        [r appendFormat:@"%%%02X", c];
    }
  return r;
}
