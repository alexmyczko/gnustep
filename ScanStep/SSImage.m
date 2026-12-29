#import "SSImage.h"
#include <webp/encode.h>
#include <webp/decode.h>
#include <string.h>
#include <math.h>

NSBitmapImageRep *SSNewRep(int w, int h, BOOL color)
{
  int spp = color ? 3 : 1;
  NSBitmapImageRep *r = [[NSBitmapImageRep alloc]
    initWithBitmapDataPlanes: NULL
                  pixelsWide: w
                  pixelsHigh: h
               bitsPerSample: 8
             samplesPerPixel: spp
                    hasAlpha: NO
                    isPlanar: NO
              colorSpaceName: color ? NSDeviceRGBColorSpace
                                    : NSDeviceWhiteColorSpace
                 bytesPerRow: w * spp
                bitsPerPixel: 8 * spp];
  return [r autorelease];
}

BOOL SSRepIsColor(NSBitmapImageRep *r)
{
  return [r samplesPerPixel] - ([r hasAlpha] ? 1 : 0) >= 3;
}

static BOOL isNormal(NSBitmapImageRep *r)
{
  int spp = [r samplesPerPixel];
  return [r bitsPerSample] == 8 && ![r hasAlpha] && ![r isPlanar]
    && (spp == 1 || spp == 3)
    && [r bitsPerPixel] == 8 * spp
    && ![[r colorSpaceName] isEqual: NSDeviceBlackColorSpace]
    && ![[r colorSpaceName] isEqual: NSCalibratedBlackColorSpace];
}

NSBitmapImageRep *SSNormalizeRep(NSBitmapImageRep *r)
{
  int w, h, spp, bps, x, y, c, ch, maxv, alphaIdx;
  BOOL color, black, alphaFirst;
  NSBitmapImageRep *o;
  unsigned char *dst;
  NSSize sz;

  if (r == nil)
    return nil;
  if (isNormal(r))
    return r;
  w = [r pixelsWide];
  h = [r pixelsHigh];
  spp = [r samplesPerPixel];
  bps = [r bitsPerSample];
  color = SSRepIsColor(r);
  ch = color ? 3 : 1;
  black = [[r colorSpaceName] isEqual: NSDeviceBlackColorSpace]
    || [[r colorSpaceName] isEqual: NSCalibratedBlackColorSpace];
  alphaFirst = ([r bitmapFormat] & NSAlphaFirstBitmapFormat) != 0;
  alphaIdx = [r hasAlpha] ? (alphaFirst ? 0 : spp - 1) : -1;
  maxv = (1 << bps) - 1;
  o = SSNewRep(w, h, color);
  dst = [o bitmapData];

  /* fast path: 8 bit meshed with alpha */
  if (bps == 8 && ![r isPlanar] && [r bitsPerPixel] == 8 * spp && !black)
    {
      unsigned char *src = [r bitmapData];
      int bpr = [r bytesPerRow];
      for (y = 0; y < h; y++)
        {
          unsigned char *s = src + y * bpr;
          unsigned char *d = dst + y * w * ch;
          for (x = 0; x < w; x++, s += spp, d += ch)
            {
              int a = alphaIdx >= 0 ? s[alphaIdx] : 255;
              int off = alphaFirst && alphaIdx >= 0 ? 1 : 0;
              for (c = 0; c < ch; c++)
                {
                  int v = s[off + c];
                  /* composite (non-premultiplied) on white */
                  d[c] = (unsigned char)((v * a + 255 * (255 - a)) / 255);
                }
            }
        }
    }
  else
    {
      NSUInteger px[8];
      for (y = 0; y < h; y++)
        for (x = 0; x < w; x++)
          {
            unsigned char *d = dst + (y * w + x) * ch;
            int a = 255, off;
            [r getPixel: px atX: x y: y];
            if (alphaIdx >= 0)
              a = (int)(px[alphaIdx] * 255 / maxv);
            off = alphaFirst && alphaIdx >= 0 ? 1 : 0;
            for (c = 0; c < ch; c++)
              {
                int v = (int)(px[off + c] * 255 / maxv);
                if (black)
                  v = 255 - v;
                d[c] = (unsigned char)((v * a + 255 * (255 - a)) / 255);
              }
          }
    }
  sz = [r size];
  if (sz.width > 0 && sz.height > 0)
    [o setSize: sz];
  return o;
}

NSBitmapImageRep *SSRepToGray(NSBitmapImageRep *r)
{
  int w, h, i;
  NSBitmapImageRep *o;
  unsigned char *s, *d;
  r = SSNormalizeRep(r);
  if (!SSRepIsColor(r))
    return r;
  w = [r pixelsWide];
  h = [r pixelsHigh];
  o = SSNewRep(w, h, NO);
  s = [r bitmapData];
  d = [o bitmapData];
  for (i = 0; i < w * h; i++, s += 3)
    d[i] = (unsigned char)((s[0] * 299 + s[1] * 587 + s[2] * 114) / 1000);
  [o setSize: [r size]];
  return o;
}

void SSRepSetDPI(NSBitmapImageRep *r, int dpi)
{
  if (dpi <= 0)
    dpi = 72;
  [r setSize: NSMakeSize([r pixelsWide] * 72.0 / dpi,
                         [r pixelsHigh] * 72.0 / dpi)];
}

int SSRepDPI(NSBitmapImageRep *r)
{
  NSSize s = [r size];
  if (s.width <= 0)
    return 0;
  return (int)lrint([r pixelsWide] * 72.0 / s.width);
}

NSBitmapImageRep *SSCopyRep(NSBitmapImageRep *r)
{
  NSBitmapImageRep *o;
  r = SSNormalizeRep(r);
  o = SSNewRep([r pixelsWide], [r pixelsHigh], SSRepIsColor(r));
  memcpy([o bitmapData], [r bitmapData],
         [r pixelsWide] * [r pixelsHigh] * [r samplesPerPixel]);
  [o setSize: [r size]];
  return o;
}

NSBitmapImageRep *SSRotateRep(NSBitmapImageRep *r, int q)
{
  int w, h, ch, x, y, c, nw, nh;
  NSBitmapImageRep *o;
  unsigned char *s, *d;
  NSSize sz;

  r = SSNormalizeRep(r);
  q = ((q % 4) + 4) % 4;
  if (q == 0)
    return SSCopyRep(r);
  w = [r pixelsWide];
  h = [r pixelsHigh];
  ch = [r samplesPerPixel];
  nw = (q == 2) ? w : h;
  nh = (q == 2) ? h : w;
  o = SSNewRep(nw, nh, ch == 3);
  s = [r bitmapData];
  d = [o bitmapData];
  for (y = 0; y < h; y++)
    for (x = 0; x < w; x++)
      {
        int nx, ny;
        if (q == 1)      { nx = h - 1 - y; ny = x; }
        else if (q == 2) { nx = w - 1 - x; ny = h - 1 - y; }
        else             { nx = y; ny = w - 1 - x; }
        for (c = 0; c < ch; c++)
          d[(ny * nw + nx) * ch + c] = s[(y * w + x) * ch + c];
      }
  sz = [r size];
  [o setSize: (q == 2) ? sz : NSMakeSize(sz.height, sz.width)];
  return o;
}

NSImage *SSThumbnail(NSBitmapImageRep *r, float maxSide)
{
  int w, h, tw, th, ch, x, y, c;
  float f;
  NSBitmapImageRep *t;
  unsigned char *s, *d;
  NSImage *img;

  r = SSNormalizeRep(r);
  w = [r pixelsWide];
  h = [r pixelsHigh];
  if (w <= 0 || h <= 0)
    return nil;
  f = maxSide / (float)(w > h ? w : h);
  if (f > 1)
    f = 1;
  tw = w * f < 1 ? 1 : (int)(w * f);
  th = h * f < 1 ? 1 : (int)(h * f);
  ch = [r samplesPerPixel];
  t = SSNewRep(tw, th, ch == 3);
  s = [r bitmapData];
  d = [t bitmapData];
  /* box filter: average the source pixels that fall into each cell */
  for (y = 0; y < th; y++)
    {
      int y0 = y * h / th, y1 = (y + 1) * h / th;
      if (y1 <= y0) y1 = y0 + 1;
      for (x = 0; x < tw; x++)
        {
          int x0 = x * w / tw, x1 = (x + 1) * w / tw, xx, yy;
          long sum[3] = {0, 0, 0}, n = 0;
          int stepx, stepy;
          if (x1 <= x0) x1 = x0 + 1;
          /* sample at most ~8x8 points per cell to stay fast */
          stepx = (x1 - x0) / 8 + 1;
          stepy = (y1 - y0) / 8 + 1;
          for (yy = y0; yy < y1; yy += stepy)
            for (xx = x0; xx < x1; xx += stepx)
              {
                for (c = 0; c < ch; c++)
                  sum[c] += s[(yy * w + xx) * ch + c];
                n++;
              }
          for (c = 0; c < ch; c++)
            d[(y * tw + x) * ch + c] = (unsigned char)(sum[c] / n);
        }
    }
  img = [[NSImage alloc] initWithSize: NSMakeSize(tw, th)];
  [img addRepresentation: t];
  return [img autorelease];
}

/* ------------------------------------------------------------------ */
/* PNM                                                                */

NSData *SSPNMData(NSBitmapImageRep *r)
{
  NSMutableData *m;
  NSString *hdr;
  int w, h, ch, y;
  r = SSNormalizeRep(r);
  w = [r pixelsWide];
  h = [r pixelsHigh];
  ch = [r samplesPerPixel];
  hdr = [NSString stringWithFormat: @"P%d\n%d %d\n255\n", ch == 3 ? 6 : 5, w, h];
  m = [NSMutableData dataWithData: [hdr dataUsingEncoding: NSASCIIStringEncoding]];
  for (y = 0; y < h; y++)
    [m appendBytes: [r bitmapData] + y * [r bytesPerRow] length: w * ch];
  return m;
}

static int pnmInt(const unsigned char *b, NSUInteger len, NSUInteger *pos)
{
  int v = 0;
  BOOL any = NO;
  while (*pos < len)
    {
      unsigned char c = b[*pos];
      if (c == '#')
        {
          while (*pos < len && b[*pos] != '\n')
            (*pos)++;
        }
      else if (c == ' ' || c == '\t' || c == '\r' || c == '\n')
        (*pos)++;
      else
        break;
    }
  while (*pos < len && b[*pos] >= '0' && b[*pos] <= '9')
    {
      v = v * 10 + (b[*pos] - '0');
      (*pos)++;
      any = YES;
    }
  return any ? v : -1;
}

NSBitmapImageRep *SSRepFromPNM(NSData *data)
{
  const unsigned char *b = [data bytes];
  NSUInteger len = [data length], pos = 2;
  int kind, w, h, maxv = 1, ch, x, y, c;
  NSBitmapImageRep *o;
  unsigned char *d;

  if (len < 3 || b[0] != 'P' || b[1] < '1' || b[1] > '6')
    return nil;
  kind = b[1] - '0';
  w = pnmInt(b, len, &pos);
  h = pnmInt(b, len, &pos);
  if (w <= 0 || h <= 0)
    return nil;
  if (kind != 1 && kind != 4)
    maxv = pnmInt(b, len, &pos);
  if (maxv <= 0 || maxv > 65535)
    return nil;
  ch = (kind == 3 || kind == 6) ? 3 : 1;
  o = SSNewRep(w, h, ch == 3);
  d = [o bitmapData];

  if (kind >= 4)
    {
      pos++;                    /* single whitespace after the header */
      if (kind == 4)
        {
          int bpr = (w + 7) / 8;
          if (pos + (NSUInteger)bpr * h > len)
            return nil;
          for (y = 0; y < h; y++)
            for (x = 0; x < w; x++)
              d[y * w + x] = (b[pos + y * bpr + x / 8] & (0x80 >> (x & 7)))
                ? 0 : 255;
        }
      else
        {
          int bps = maxv > 255 ? 2 : 1;
          NSUInteger need = (NSUInteger)w * h * ch * bps;
          if (pos + need > len)
            return nil;
          for (y = 0; y < h; y++)
            for (x = 0; x < w; x++)
              for (c = 0; c < ch; c++)
                {
                  NSUInteger i = ((NSUInteger)(y * w + x) * ch + c) * bps;
                  int v = bps == 2 ? (b[pos + i] << 8 | b[pos + i + 1])
                                   : b[pos + i];
                  d[(y * w + x) * ch + c] = (unsigned char)(v * 255 / maxv);
                }
        }
    }
  else
    {
      for (y = 0; y < h; y++)
        for (x = 0; x < w; x++)
          for (c = 0; c < ch; c++)
            {
              int v = pnmInt(b, len, &pos);
              if (v < 0)
                return nil;
              if (kind == 1)
                v = v ? 0 : 255;
              else
                v = v * 255 / maxv;
              d[(y * w + x) * ch + c] = (unsigned char)v;
            }
    }
  return o;
}

/* ------------------------------------------------------------------ */
/* encoders                                                           */

NSData *SSPNGData(NSBitmapImageRep *r)
{
  return [SSNormalizeRep(r) representationUsingType: NSPNGFileType
                                         properties: nil];
}

NSData *SSJPEGData(NSBitmapImageRep *r, float quality)
{
  NSDictionary *p = [NSDictionary dictionaryWithObject:
                       [NSNumber numberWithFloat: quality]
                                                forKey: NSImageCompressionFactor];
  /* GNUstep's JPEG writer wants RGB; gray reps are expanded first */
  NSBitmapImageRep *n = SSNormalizeRep(r);
  if (!SSRepIsColor(n))
    {
      int w = [n pixelsWide], h = [n pixelsHigh], i;
      NSBitmapImageRep *c = SSNewRep(w, h, YES);
      unsigned char *s = [n bitmapData], *d = [c bitmapData];
      for (i = 0; i < w * h; i++)
        d[3 * i] = d[3 * i + 1] = d[3 * i + 2] = s[i];
      [c setSize: [n size]];
      n = c;
    }
  return [n representationUsingType: NSJPEGFileType properties: p];
}

NSData *SSWebPData(NSBitmapImageRep *r, float quality, BOOL lossless)
{
  NSBitmapImageRep *n = SSNormalizeRep(r);
  int w = [n pixelsWide], h = [n pixelsHigh];
  uint8_t *outv = NULL, *rgb;
  size_t size;
  NSData *d;
  BOOL tmp = NO;

  if (SSRepIsColor(n))
    rgb = [n bitmapData];
  else
    {
      int i;
      unsigned char *s = [n bitmapData];
      rgb = malloc((size_t)w * h * 3);
      if (rgb == NULL)
        return nil;
      for (i = 0; i < w * h; i++)
        rgb[3 * i] = rgb[3 * i + 1] = rgb[3 * i + 2] = s[i];
      tmp = YES;
    }
  if (lossless)
    size = WebPEncodeLosslessRGB(rgb, w, h, w * 3, &outv);
  else
    size = WebPEncodeRGB(rgb, w, h, w * 3, quality, &outv);
  if (tmp)
    free(rgb);
  if (size == 0 || outv == NULL)
    return nil;
  d = [NSData dataWithBytes: outv length: size];
  WebPFree(outv);
  return d;
}

NSBitmapImageRep *SSRepFromWebP(NSData *data)
{
  int w = 0, h = 0;
  uint8_t *p;
  NSBitmapImageRep *o;
  p = WebPDecodeRGB([data bytes], [data length], &w, &h);
  if (p == NULL)
    return nil;
  o = SSNewRep(w, h, YES);
  memcpy([o bitmapData], p, (size_t)w * h * 3);
  WebPFree(p);
  return o;
}

NSBitmapImageRep *SSRepFromData(NSData *d)
{
  const unsigned char *b = [d bytes];
  NSArray *reps;
  NSUInteger i;
  if ([d length] < 12)
    return nil;
  if (b[0] == 'P' && b[1] >= '1' && b[1] <= '6')
    return SSRepFromPNM(d);
  if (memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0)
    return SSRepFromWebP(d);
  reps = [NSBitmapImageRep imageRepsWithData: d];
  for (i = 0; i < [reps count]; i++)
    {
      id r = [reps objectAtIndex: i];
      if ([r isKindOfClass: [NSBitmapImageRep class]])
        return SSNormalizeRep(r);
    }
  return nil;
}
