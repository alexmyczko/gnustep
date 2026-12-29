/* PTFormats.m - file codecs */
#import <AppKit/AppKit.h>
#import "PTFormats.h"
#import "PTFilters.h"
#include <webp/decode.h>
#include <webp/encode.h>
#include <libheif/heif.h>

#define FAIL(...) do { if (err) *err = (__VA_ARGS__); return nil; } while (0)

NSArray *PTWritableExtensions(void)
{
  return [NSArray arrayWithObjects: @"painter", @"png", @"bmp", @"gif",
                  @"pcx", @"webp", @"heic", @"heif", @"avif", @"tiff", @"tif", @"jpg", @"jpeg", nil];
}

NSArray *PTReadableExtensions(void)
{
  return PTWritableExtensions();
}

BOOL PTFormatIsLayered(NSString *ext)
{
  return [[ext lowercaseString] isEqual: @"painter"];
}

/* ------------------------------------------------------------------ */
/* NSBitmapImageRep bridge                                              */

static PTLayer *layerFromRep(NSBitmapImageRep *rep)
{
  int w = [rep pixelsWide], h = [rep pixelsHigh], x, y;
  int spp = [rep samplesPerPixel], bps = [rep bitsPerSample];
  BOOL alpha = [rep hasAlpha];
  int fmt = [rep bitmapFormat];
  BOOL alphaFirst = (fmt & NSAlphaFirstBitmapFormat) != 0;
  BOOL premul = alpha && !(fmt & NSAlphaNonpremultipliedBitmapFormat);
  NSString *cs = [rep colorSpaceName];
  BOOL inverted = [cs isEqual: NSDeviceBlackColorSpace]
    || [cs isEqual: NSCalibratedBlackColorSpace];
  int colors = spp - (alpha ? 1 : 0);
  unsigned maxv = bps >= 32 ? 0xffffffffu : ((1u << bps) - 1);
  PTLayer *l;
  PTPixel *d;
  BOOL fast;

  if (w <= 0 || h <= 0 || bps > 16)
    return nil;
  l = [[[PTLayer alloc] initWithWidth: w height: h] autorelease];
  d = [l pixels];
  fast = (bps == 8 && ![rep isPlanar] && !alphaFirst && [rep bitmapData]
          && (spp == 3 || spp == 4) && colors == 3
          && [rep bitsPerPixel] == spp * 8);
  for (y = 0; y < h; y++)
    {
      const unsigned char *row = fast ? [rep bitmapData] + y * [rep bytesPerRow] : NULL;
      for (x = 0; x < w; x++)
        {
          NSUInteger s[5] = { 0, 0, 0, 0, 0 };
          int r, g, b, a = 255, k, ci = alphaFirst ? 1 : 0;
          if (fast)
            {
              const unsigned char *p = row + x * spp;
              r = p[0]; g = p[1]; b = p[2];
              if (spp == 4) a = p[3];
            }
          else
            {
              [rep getPixel: s atX: x y: y];
              for (k = 0; k < spp && k < 5; k++)
                s[k] = (NSUInteger)((unsigned long long)s[k] * 255 / maxv);
              if (alpha)
                a = alphaFirst ? s[0] : s[spp - 1];
              if (colors >= 3)
                { r = s[ci]; g = s[ci + 1]; b = s[ci + 2]; }
              else
                {
                  r = g = b = s[ci];
                  if (inverted) r = g = b = 255 - r;
                }
            }
          if (premul && a > 0 && a < 255)
            {
              r = MIN(255, r * 255 / a);
              g = MIN(255, g * 255 / a);
              b = MIN(255, b * 255 / a);
            }
          if (a == 0)
            r = g = b = 0;
          d[y * w + x] = PTMakePixel(r, g, b, a);
        }
    }
  return l;
}

PTLayer *PTLayerFromBitmapData(NSData *data)
{
  NSArray *reps = [NSBitmapImageRep imageRepsWithData: data];
  NSEnumerator *e = [reps objectEnumerator];
  id rep;
  while ((rep = [e nextObject]))
    if ([rep isKindOfClass: [NSBitmapImageRep class]])
      return layerFromRep(rep);
  return nil;
}

static NSBitmapImageRep *repForPixels(const PTPixel *px, int w, int h,
                                      BOOL withAlpha, PTPixel matte)
{
  int spp = withAlpha ? 4 : 3, x, y;
  NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
    initWithBitmapDataPlanes: NULL pixelsWide: w pixelsHigh: h
               bitsPerSample: 8 samplesPerPixel: spp hasAlpha: withAlpha
                    isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
                bitmapFormat: withAlpha ? NSAlphaNonpremultipliedBitmapFormat : 0
                 bytesPerRow: w * spp bitsPerPixel: spp * 8] autorelease];
  unsigned char *d = [rep bitmapData];
  if (withAlpha)
    {
      memcpy(d, px, (size_t)w * h * 4);
      return rep;
    }
  for (y = 0; y < h; y++)
    for (x = 0; x < w; x++)
      {
        PTPixel p = PTBlendOver(matte, px[y * w + x], 255);
        unsigned char *o = d + (y * w + x) * 3;
        o[0] = PTR(p); o[1] = PTG(p); o[2] = PTB(p);
      }
  return rep;
}

NSData *PTPNGDataForLayer(PTLayer *l)
{
  return [repForPixels([l pixels], [l width], [l height], YES, 0)
           representationUsingType: NSPNGFileType properties: nil];
}

/* ------------------------------------------------------------------ */
/* indexed conversion shared by GIF / PCX / 8-bit BMP                   */

typedef struct {
  unsigned char *idx;
  PTPixel pal[256];
  int ncolors;
  int transparent;   /* index or -1 */
} PTIndexed;

static void freeIndexed(PTIndexed *ix) { free(ix->idx); ix->idx = NULL; }

/* map an RGBA image to <= 256 colours: exact if possible, else median cut */
static void makeIndexed(const PTPixel *px, int w, int h, BOOL allowTransparent,
                        PTIndexed *ix)
{
  int n = w * h, i, k, max;
  BOOL hasTrans = NO;
  NSMapTable *map = NSCreateMapTable(NSIntMapKeyCallBacks,
                                     NSIntMapValueCallBacks, 512);
  ix->idx = malloc(n ? n : 1);
  ix->ncolors = 0;
  ix->transparent = -1;
  for (i = 0; i < n && allowTransparent; i++)
    if (PTA(px[i]) < 128) { hasTrans = YES; break; }
  max = hasTrans ? 255 : 256;
  if (hasTrans)
    {
      ix->transparent = 0;
      ix->pal[0] = 0;
      ix->ncolors = 1;
    }
  /* exact pass; key is colour+1 so 0 never appears */
  for (i = 0; i < n; i++)
    {
      PTPixel p = px[i];
      uintptr_t key, v;
      if (hasTrans && PTA(p) < 128)
        {
          ix->idx[i] = 0;
          continue;
        }
      key = (uintptr_t)((p & 0x00ffffffu) + 1);
      v = (uintptr_t)NSMapGet(map, (void *)key);
      if (v == 0)
        {
          if (ix->ncolors - (hasTrans ? 1 : 0) >= max)
            break;
          ix->pal[ix->ncolors] = (p & 0x00ffffffu) | 0xff000000u;
          v = ++ix->ncolors;
          NSMapInsert(map, (void *)key, (void *)v);
        }
      ix->idx[i] = (unsigned char)(v - 1);
    }
  NSFreeMapTable(map);
  if (i == n)
    return;

  /* too many colours: median cut over opaque pixels, nearest mapping */
  {
    PTPixel q[256];
    int nq = PTMedianCut(px, n, max, q);
    int base = hasTrans ? 1 : 0;
    for (k = 0; k < nq; k++)
      ix->pal[base + k] = q[k] | 0xff000000u;
    ix->ncolors = base + nq;
    PTMapToPalette(px, n, q, nq, ix->idx, base, hasTrans);
  }
}

static int bitsForColors(int n)
{
  int b = 1;
  while ((1 << b) < n) b++;
  return b;
}

static inline void put16(NSMutableData *d, int v)
{
  unsigned char b[2] = { v & 0xff, (v >> 8) & 0xff };
  [d appendBytes: b length: 2];
}

static inline void put32(NSMutableData *d, unsigned v)
{
  unsigned char b[4] = { v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, v >> 24 };
  [d appendBytes: b length: 4];
}

static inline void put8(NSMutableData *d, int v)
{
  unsigned char b = v;
  [d appendBytes: &b length: 1];
}

static inline int rd16(const unsigned char *p) { return p[0] | (p[1] << 8); }
static inline unsigned rd32(const unsigned char *p)
{ return p[0] | (p[1] << 8) | (p[2] << 16) | ((unsigned)p[3] << 24); }

/* ------------------------------------------------------------------ */
/* GIF                                                                  */

typedef struct {
  NSMutableData *out;
  unsigned char block[256];
  int blen;
  unsigned long acc;
  int nbits;
} GifBits;

static void gifFlushBlock(GifBits *g)
{
  if (g->blen > 0)
    {
      put8(g->out, g->blen);
      [g->out appendBytes: g->block length: g->blen];
      g->blen = 0;
    }
}

static void gifCode(GifBits *g, int code, int size)
{
  g->acc |= (unsigned long)code << g->nbits;
  g->nbits += size;
  while (g->nbits >= 8)
    {
      g->block[g->blen++] = g->acc & 0xff;
      g->acc >>= 8;
      g->nbits -= 8;
      if (g->blen == 255)
        gifFlushBlock(g);
    }
}

static NSData *writeGIF(PTImage *img)
{
  PTLayer *f = [img flattened];
  int w = [img width], h = [img height], n = w * h, i, bits, mcs;
  int clear, codeSize, maxCode, prefix;
  PTIndexed ix;
  NSMutableData *d = [NSMutableData data];
  unsigned short *tree;
  GifBits g;

  makeIndexed([f pixels], w, h, YES, &ix);
  bits = bitsForColors(MAX(ix.ncolors, 2));
  [d appendBytes: "GIF89a" length: 6];
  put16(d, w);
  put16(d, h);
  put8(d, 0x80 | ((bits - 1) << 4) | (bits - 1));
  put8(d, 0);
  put8(d, 0);
  for (i = 0; i < (1 << bits); i++)
    {
      PTPixel p = i < ix.ncolors ? ix.pal[i] : 0;
      put8(d, PTR(p)); put8(d, PTG(p)); put8(d, PTB(p));
    }
  if (ix.transparent >= 0)
    {
      unsigned char gce[8] = { 0x21, 0xF9, 4, 1, 0, 0, ix.transparent, 0 };
      [d appendBytes: gce length: 8];
    }
  put8(d, 0x2C);
  put16(d, 0); put16(d, 0); put16(d, w); put16(d, h);
  put8(d, 0);

  mcs = MAX(2, bits);
  put8(d, mcs);
  memset(&g, 0, sizeof(g));
  g.out = d;
  clear = 1 << mcs;
  codeSize = mcs + 1;
  maxCode = clear + 1;
  tree = calloc(4096 * 256, sizeof(unsigned short));
  gifCode(&g, clear, codeSize);
  prefix = ix.idx[0];
  for (i = 1; i < n; i++)
    {
      int c = ix.idx[i];
      int next = tree[prefix * 256 + c];
      if (next)
        {
          prefix = next;
          continue;
        }
      gifCode(&g, prefix, codeSize);
      tree[prefix * 256 + c] = ++maxCode;
      if (maxCode >= (1 << codeSize))
        codeSize++;
      if (maxCode == 4095)
        {
          gifCode(&g, clear, codeSize);
          memset(tree, 0, 4096 * 256 * sizeof(unsigned short));
          codeSize = mcs + 1;
          maxCode = clear + 1;
        }
      prefix = c;
    }
  gifCode(&g, prefix, codeSize);
  gifCode(&g, clear + 1, codeSize);
  if (g.nbits > 0)
    gifCode(&g, 0, 8 - g.nbits);
  gifFlushBlock(&g);
  put8(d, 0);
  put8(d, 0x3B);
  free(tree);
  freeIndexed(&ix);
  return d;
}

static PTImage *readGIF(NSData *data, NSString **err)
{
  const unsigned char *p = [data bytes], *end = p + [data length];
  PTPixel gct[256], lct[256], *pal;
  int w, h, flags, transparent = -1, i;
  PTImage *img;

  if ([data length] < 13 || memcmp(p, "GIF", 3))
    FAIL(@"Not a GIF file.");
  w = rd16(p + 6);
  h = rd16(p + 8);
  flags = p[10];
  p += 13;
  if (flags & 0x80)
    {
      int n = 1 << ((flags & 7) + 1);
      if (p + 3 * n > end) FAIL(@"Truncated GIF.");
      for (i = 0; i < n; i++, p += 3)
        gct[i] = PTMakePixel(p[0], p[1], p[2], 255);
    }
  while (p < end)
    {
      int b = *p++;
      if (b == 0x21 && p < end)
        {
          int label = *p++;
          if (label == 0xF9 && p + 5 < end && p[0] >= 4 && (p[1] & 1))
            transparent = p[4];
          while (p < end && *p)
            p += *p + 1;
          p++;
        }
      else if (b == 0x2C)
        {
          int ix, iy, iw, ih, f2, mcs, clear, eoi, codeSize, next, old = -1;
          int first = 0, x, y = 0, pass = 0, row = 0;
          NSMutableData *lzw = [NSMutableData data];
          unsigned short prefix[4096];
          unsigned char suffix[4096], stack[4097];
          const unsigned char *q, *qe;
          unsigned long acc = 0;
          int nbits = 0, pos = 0;
          PTPixel *px;
          static const int pstart[4] = { 0, 4, 2, 1 }, pstep[4] = { 8, 8, 4, 2 };

          if (p + 9 > end) FAIL(@"Truncated GIF.");
          ix = rd16(p); iy = rd16(p + 2); iw = rd16(p + 4); ih = rd16(p + 6);
          f2 = p[8];
          p += 9;
          pal = gct;
          if (f2 & 0x80)
            {
              int n = 1 << ((f2 & 7) + 1);
              if (p + 3 * n > end) FAIL(@"Truncated GIF.");
              for (i = 0; i < n; i++, p += 3)
                lct[i] = PTMakePixel(p[0], p[1], p[2], 255);
              pal = lct;
            }
          if (p >= end) FAIL(@"Truncated GIF.");
          mcs = *p++;
          if (mcs < 2 || mcs > 11) FAIL(@"Bad GIF LZW code size.");
          while (p < end && *p)
            {
              int n = *p;
              if (p + 1 + n > end) break;
              [lzw appendBytes: p + 1 length: n];
              p += n + 1;
            }
          img = [[[PTImage alloc] initWithWidth: w height: h background: 0]
                  autorelease];
          px = [[img activeLayer] pixels];
          clear = 1 << mcs;
          eoi = clear + 1;
          codeSize = mcs + 1;
          next = eoi + 1;
          for (i = 0; i < clear; i++)
            {
              prefix[i] = 0;
              suffix[i] = i;
            }
          q = [lzw bytes];
          qe = q + [lzw length];
          x = 0;
          for (;;)
            {
              int code, in, sp = 0;
              while (nbits < codeSize && q < qe)
                {
                  acc |= (unsigned long)*q++ << nbits;
                  nbits += 8;
                }
              if (nbits < codeSize)
                break;
              code = acc & ((1 << codeSize) - 1);
              acc >>= codeSize;
              nbits -= codeSize;
              if (code == clear)
                {
                  codeSize = mcs + 1;
                  next = eoi + 1;
                  old = -1;
                  continue;
                }
              if (code == eoi)
                break;
              in = code;
              if (old == -1)
                {
                  if (code >= clear) break;
                  stack[sp++] = code;
                  first = code;
                }
              else
                {
                  if (code >= next)
                    {
                      if (code > next) break;
                      stack[sp++] = first;
                      code = old;
                    }
                  while (code >= clear && sp < 4096)
                    {
                      stack[sp++] = suffix[code];
                      code = prefix[code];
                    }
                  first = code;
                  stack[sp++] = first;
                  if (next < 4096)
                    {
                      prefix[next] = old;
                      suffix[next] = first;
                      next++;
                      if (next == (1 << codeSize) && codeSize < 12)
                        codeSize++;
                    }
                }
              old = in;
              while (sp > 0 && y < ih)
                {
                  int c = stack[--sp];
                  int ty = (f2 & 0x40) ? row : y;
                  int dx = ix + x, dy = iy + ty;
                  if (dx < w && dy < h && c != transparent)
                    px[dy * w + dx] = pal[c];
                  pos++;
                  if (++x >= iw)
                    {
                      x = 0;
                      y++;
                      if (f2 & 0x40)
                        {
                          row += pstep[pass];
                          while (row >= ih && pass < 3)
                            row = pstart[++pass];
                        }
                    }
                }
              if (y >= ih)
                break;
            }
          return img;   /* first frame only */
        }
      else if (b == 0x3B)
        break;
    }
  FAIL(@"GIF contains no image.");
}

/* ------------------------------------------------------------------ */
/* PCX                                                                  */

static NSData *writePCX(PTImage *img)
{
  PTLayer *f = [img flattened];
  int w = [img width], h = [img height], bpl = (w + 1) & ~1, x, y, i;
  PTIndexed ix;
  NSMutableData *d = [NSMutableData data];
  unsigned char hdr[128];
  unsigned char *line = calloc(bpl, 1);

  /* PCX has no transparency: composite over white first */
  {
    PTPixel *p = [f pixels];
    for (i = 0; i < w * h; i++)
      p[i] = PTBlendOver(0xffffffffu, p[i], 255);
  }
  makeIndexed([f pixels], w, h, NO, &ix);
  memset(hdr, 0, sizeof(hdr));
  hdr[0] = 10; hdr[1] = 5; hdr[2] = 1; hdr[3] = 8;
  hdr[8] = (w - 1) & 0xff; hdr[9] = (w - 1) >> 8;
  hdr[10] = (h - 1) & 0xff; hdr[11] = (h - 1) >> 8;
  hdr[12] = 72; hdr[14] = 72;
  for (i = 0; i < 16 && i < ix.ncolors; i++)
    {
      hdr[16 + i * 3] = PTR(ix.pal[i]);
      hdr[17 + i * 3] = PTG(ix.pal[i]);
      hdr[18 + i * 3] = PTB(ix.pal[i]);
    }
  hdr[65] = 1;
  hdr[66] = bpl & 0xff; hdr[67] = bpl >> 8;
  hdr[68] = 1;
  [d appendBytes: hdr length: 128];
  for (y = 0; y < h; y++)
    {
      memcpy(line, ix.idx + y * w, w);
      x = 0;
      while (x < bpl)
        {
          int c = line[x], run = 1;
          while (x + run < bpl && run < 63 && line[x + run] == c)
            run++;
          if (run > 1 || c >= 0xC0)
            put8(d, 0xC0 | run);
          put8(d, c);
          x += run;
        }
    }
  put8(d, 12);
  for (i = 0; i < 256; i++)
    {
      PTPixel p = i < ix.ncolors ? ix.pal[i] : 0;
      put8(d, PTR(p)); put8(d, PTG(p)); put8(d, PTB(p));
    }
  free(line);
  freeIndexed(&ix);
  return d;
}

static PTImage *readPCX(NSData *data, NSString **err)
{
  const unsigned char *p = [data bytes], *end = p + [data length], *s;
  int bpp, planes, bpl, w, h, x, y, k, total;
  unsigned char *buf;
  PTPixel pal[256], *px;
  PTImage *img;

  if ([data length] < 128 || p[0] != 10)
    FAIL(@"Not a PCX file.");
  bpp = p[3];
  w = rd16(p + 8) - rd16(p + 4) + 1;
  h = rd16(p + 10) - rd16(p + 6) + 1;
  planes = p[65];
  bpl = rd16(p + 66);
  if (w <= 0 || h <= 0 || bpl <= 0 || planes < 1 || planes > 4)
    FAIL(@"Unsupported PCX file.");
  if (!((bpp == 8 && (planes == 1 || planes >= 3)) || bpp == 1))
    FAIL(@"Unsupported PCX colour depth.");
  for (k = 0; k < 16; k++)
    pal[k] = PTMakePixel(p[16 + k * 3], p[17 + k * 3], p[18 + k * 3], 255);
  if (bpp == 1 && planes == 1)
    {
      pal[0] = 0xff000000u;
      pal[1] = 0xffffffffu;
    }
  if (bpp == 8 && planes == 1 && [data length] >= 769 && end[-769] == 12)
    for (k = 0; k < 256; k++)
      pal[k] = PTMakePixel(end[-768 + k * 3], end[-767 + k * 3],
                           end[-766 + k * 3], 255);
  total = bpl * planes * h;
  buf = calloc(total, 1);
  s = p + 128;
  k = 0;
  while (k < total && s < end)
    {
      int c = *s++, run = 1;
      if (p[2] == 1 && (c & 0xC0) == 0xC0)
        {
          run = c & 0x3F;
          if (s >= end) break;
          c = *s++;
        }
      while (run-- > 0 && k < total)
        buf[k++] = c;
    }
  img = [[[PTImage alloc] initWithWidth: w height: h background: 0] autorelease];
  px = [[img activeLayer] pixels];
  for (y = 0; y < h; y++)
    {
      unsigned char *row = buf + y * bpl * planes;
      for (x = 0; x < w; x++)
        {
          if (bpp == 8 && planes == 1)
            px[y * w + x] = pal[row[x]];
          else if (bpp == 8)
            px[y * w + x] = PTMakePixel(row[x], row[bpl + x], row[2 * bpl + x],
                                        planes == 4 ? row[3 * bpl + x] : 255);
          else
            {
              int c = 0, pl;
              for (pl = 0; pl < planes; pl++)
                if (row[pl * bpl + x / 8] & (0x80 >> (x & 7)))
                  c |= 1 << pl;
              px[y * w + x] = pal[c];
            }
        }
    }
  free(buf);
  return img;
}

/* ------------------------------------------------------------------ */
/* BMP                                                                  */

static NSData *writeBMP(PTImage *img)
{
  PTLayer *f = [img flattened];
  PTPixel *px = [f pixels];
  int w = [img width], h = [img height], x, y, i;
  BOOL alpha = NO;
  int bpp, stride, size;
  NSMutableData *d = [NSMutableData data];

  for (i = 0; i < w * h; i++)
    if (PTA(px[i]) != 255) { alpha = YES; break; }
  bpp = alpha ? 32 : 24;
  stride = ((w * bpp / 8) + 3) & ~3;
  size = stride * h;
  [d appendBytes: "BM" length: 2];
  put32(d, 54 + size);
  put32(d, 0);
  put32(d, 54);
  put32(d, 40);
  put32(d, w);
  put32(d, h);
  put16(d, 1);
  put16(d, bpp);
  put32(d, 0);
  put32(d, size);
  put32(d, 2835);
  put32(d, 2835);
  put32(d, 0);
  put32(d, 0);
  for (y = h - 1; y >= 0; y--)
    {
      int written = 0;
      for (x = 0; x < w; x++)
        {
          PTPixel p = px[y * w + x];
          unsigned char b[4] = { PTB(p), PTG(p), PTR(p), PTA(p) };
          [d appendBytes: b length: bpp / 8];
          written += bpp / 8;
        }
      while (written++ < stride)
        put8(d, 0);
    }
  return d;
}

static int maskShift(unsigned m) { int s = 0; if (!m) return 0; while (!(m & 1)) { m >>= 1; s++; } return s; }
static int maskBits(unsigned m) { int n = 0; while (m) { n += m & 1; m >>= 1; } return n; }
static int maskGet(unsigned v, unsigned m)
{
  int bits = maskBits(m);
  unsigned c;
  if (!m) return 255;
  c = (v & m) >> maskShift(m);
  return bits >= 8 ? (int)(c >> (bits - 8)) : (int)(c * 255 / ((1u << bits) - 1));
}

static PTImage *readBMP(NSData *data, NSString **err)
{
  const unsigned char *p = [data bytes], *end = p + [data length], *bits;
  unsigned off, hsize, comp = 0, ncols = 0, rm = 0, gm = 0, bm = 0, am = 0;
  int w, h, bpp, x, y, stride, i;
  BOOL topDown = NO, anyAlpha = NO;
  PTPixel pal[256], *px;
  PTImage *img;
  unsigned char *idx = NULL;

  if ([data length] < 26 || p[0] != 'B' || p[1] != 'M')
    FAIL(@"Not a BMP file.");
  off = rd32(p + 10);
  hsize = rd32(p + 14);
  if (hsize == 12)
    {
      w = rd16(p + 18); h = (short)rd16(p + 20); bpp = rd16(p + 24);
    }
  else
    {
      if ([data length] < 54) FAIL(@"Truncated BMP.");
      w = (int)rd32(p + 18); h = (int)rd32(p + 22); bpp = rd16(p + 28);
      comp = rd32(p + 30);
      ncols = rd32(p + 46);
    }
  if (h < 0) { topDown = YES; h = -h; }
  if (w <= 0 || h <= 0 || w > 32768 || h > 32768)
    FAIL(@"Bad BMP dimensions.");
  if (bpp <= 8)
    {
      const unsigned char *pp = p + 14 + hsize;
      int es = hsize == 12 ? 3 : 4, n = ncols ? (int)ncols : (1 << bpp);
      for (i = 0; i < n && i < 256 && pp + es <= end; i++, pp += es)
        pal[i] = PTMakePixel(pp[2], pp[1], pp[0], 255);
    }
  if (comp == 3 || comp == 6)
    {
      const unsigned char *mp = p + 14 + 40;
      if (hsize >= 52) mp = p + 14 + 40;
      rm = rd32(mp); gm = rd32(mp + 4); bm = rd32(mp + 8);
      if (comp == 6 || hsize >= 56) am = rd32(mp + 12);
    }
  else if (bpp == 16)
    { rm = 0x7C00; gm = 0x03E0; bm = 0x001F; }
  else if (bpp == 32)
    { rm = 0xFF0000; gm = 0xFF00; bm = 0xFF; am = 0xFF000000u; }
  if (comp != 0 && comp != 3 && comp != 6 && comp != 1)
    FAIL(@"Unsupported BMP compression.");
  if (off >= [data length])
    FAIL(@"Truncated BMP.");
  bits = p + off;
  img = [[[PTImage alloc] initWithWidth: w height: h background: 0] autorelease];
  px = [[img activeLayer] pixels];

  if (comp == 1)
    {
      /* RLE8 */
      const unsigned char *s = bits;
      idx = calloc((size_t)w * h, 1);
      x = 0; y = 0;
      while (s + 1 < end && y < h)
        {
          int n = s[0], c = s[1];
          s += 2;
          if (n)
            { while (n-- && x < w) idx[y * w + x++] = c; }
          else if (c == 0) { x = 0; y++; }
          else if (c == 1) break;
          else if (c == 2) { if (s + 1 >= end) break; x += s[0]; y += s[1]; s += 2; }
          else
            {
              for (i = 0; i < c && s + i < end; i++)
                if (x < w) idx[y * w + x++] = s[i];
              s += (c + 1) & ~1;
            }
        }
      for (y = 0; y < h; y++)
        for (x = 0; x < w; x++)
          px[(topDown ? y : h - 1 - y) * w + x] = pal[idx[y * w + x]];
      free(idx);
      return img;
    }

  stride = ((w * bpp + 31) / 32) * 4;
  if (bits + (size_t)stride * h > end)
    FAIL(@"Truncated BMP.");
  for (y = 0; y < h; y++)
    {
      const unsigned char *row = bits + (size_t)y * stride;
      PTPixel *out = px + (topDown ? y : h - 1 - y) * w;
      for (x = 0; x < w; x++)
        {
          switch (bpp)
            {
            case 1: out[x] = pal[(row[x / 8] >> (7 - (x & 7))) & 1]; break;
            case 4: out[x] = pal[(row[x / 2] >> ((x & 1) ? 0 : 4)) & 15]; break;
            case 8: out[x] = pal[row[x]]; break;
            case 24:
              out[x] = PTMakePixel(row[x * 3 + 2], row[x * 3 + 1], row[x * 3], 255);
              break;
            case 16: case 32:
              {
                unsigned v = bpp == 16 ? (unsigned)rd16(row + x * 2) : rd32(row + x * 4);
                int a = am ? maskGet(v, am) : 255;
                if (am && a) anyAlpha = YES;
                out[x] = PTMakePixel(maskGet(v, rm), maskGet(v, gm), maskGet(v, bm), a);
              }
              break;
            default:
              FAIL(@"Unsupported BMP colour depth.");
            }
        }
    }
  /* many writers leave the 4th byte zero: treat all-zero alpha as opaque */
  if (am && !anyAlpha)
    for (i = 0; i < w * h; i++)
      px[i] |= 0xff000000u;
  return img;
}

/* ------------------------------------------------------------------ */
/* WebP (libwebp): lossless on write, so pixels and alpha are exact     */

static NSData *writeWebP(PTImage *img)
{
  PTLayer *f = [img flattened];
  uint8_t *out = NULL;
  size_t n = WebPEncodeLosslessRGBA((const uint8_t *)[f pixels], [f width],
                                    [f height], [f width] * 4, &out);
  NSData *d = n ? [NSData dataWithBytes: out length: n] : nil;
  WebPFree(out);
  return d;
}

static PTImage *readWebP(NSData *data, NSString **err)
{
  int w = 0, h = 0;
  uint8_t *px = WebPDecodeRGBA([data bytes], [data length], &w, &h);
  PTImage *img;
  if (px == NULL || w <= 0 || h <= 0)
    {
      WebPFree(px);
      FAIL(@"Could not decode the WebP image.");
    }
  img = [[[PTImage alloc] initWithWidth: w height: h background: 0] autorelease];
  memcpy([[img activeLayer] pixels], px, (size_t)w * h * 4);
  WebPFree(px);
  return img;
}

/* ------------------------------------------------------------------ */
/* HEIF container via libheif: HEIC (HEVC-coded) and AVIF (AV1-coded).  */
/* Both are lossy here (quality 90) and keep the alpha channel.         */

static void heifInit(void)
{
  static BOOL done = NO;
  if (!done)
    {
      heif_init(NULL);
      done = YES;
    }
}

static struct heif_error heifWrite(struct heif_context *ctx, const void *data,
                                   size_t size, void *userdata)
{
  struct heif_error ok = { heif_error_Ok, heif_suberror_Unspecified, "ok" };
  [(NSMutableData *)userdata appendBytes: data length: size];
  return ok;
}

static NSData *writeHEIF(PTImage *img, BOOL av1, NSString **err)
{
  PTLayer *f = [img flattened];
  int w = [f width], h = [f height], y, stride = 0;
  struct heif_context *ctx;
  struct heif_encoder *enc = NULL;
  struct heif_image *hi = NULL;
  struct heif_error e;
  struct heif_writer writer;
  NSMutableData *out = [NSMutableData data];
  uint8_t *plane;

  heifInit();
  ctx = heif_context_alloc();
  e = heif_context_get_encoder_for_format(ctx, av1 ? heif_compression_AV1
                                                   : heif_compression_HEVC, &enc);
  if (e.code != heif_error_Ok)
    {
      heif_context_free(ctx);
      FAIL([NSString stringWithFormat: @"No %@ encoder: %s", av1 ? @"AV1" : @"HEVC",
                     e.message]);
    }
  heif_encoder_set_lossy_quality(enc, 90);
  heif_image_create(w, h, heif_colorspace_RGB, heif_chroma_interleaved_RGBA, &hi);
  heif_image_add_plane(hi, heif_channel_interleaved, w, h, 8);
  plane = heif_image_get_plane(hi, heif_channel_interleaved, &stride);
  for (y = 0; y < h; y++)
    memcpy(plane + y * stride, [f pixels] + y * w, (size_t)w * 4);
  e = heif_context_encode_image(ctx, hi, enc, NULL, NULL);
  heif_image_release(hi);
  heif_encoder_release(enc);
  if (e.code == heif_error_Ok)
    {
      writer.writer_api_version = 1;
      writer.write = heifWrite;
      e = heif_context_write(ctx, &writer, out);
    }
  heif_context_free(ctx);
  if (e.code != heif_error_Ok)
    FAIL([NSString stringWithFormat: @"HEIF encoding failed: %s", e.message]);
  return out;
}

static PTImage *readHEIF(NSData *data, NSString **err)
{
  struct heif_context *ctx;
  struct heif_image_handle *hd = NULL;
  struct heif_image *hi = NULL;
  struct heif_error e;
  const uint8_t *plane;
  int w, h, y, stride = 0;
  PTImage *img;

  heifInit();
  ctx = heif_context_alloc();
  e = heif_context_read_from_memory_without_copy(ctx, [data bytes], [data length], NULL);
  if (e.code == heif_error_Ok)
    e = heif_context_get_primary_image_handle(ctx, &hd);
  if (e.code == heif_error_Ok)
    e = heif_decode_image(hd, &hi, heif_colorspace_RGB,
                          heif_chroma_interleaved_RGBA, NULL);
  if (e.code != heif_error_Ok)
    {
      NSString *m = [NSString stringWithFormat: @"Could not decode HEIF image: %s",
                              e.message];
      if (hd) heif_image_handle_release(hd);
      heif_context_free(ctx);
      FAIL(m);
    }
  w = heif_image_get_width(hi, heif_channel_interleaved);
  h = heif_image_get_height(hi, heif_channel_interleaved);
  plane = heif_image_get_plane_readonly(hi, heif_channel_interleaved, &stride);
  img = [[[PTImage alloc] initWithWidth: w height: h background: 0] autorelease];
  for (y = 0; y < h; y++)
    memcpy([[img activeLayer] pixels] + y * w, plane + y * stride, (size_t)w * 4);
  heif_image_release(hi);
  heif_image_handle_release(hd);
  heif_context_free(ctx);
  return img;
}

/* ------------------------------------------------------------------ */
/* native layered format                                                */

static NSData *writeNative(PTImage *img)
{
  NSMutableArray *ls = [NSMutableArray array];
  int i;
  for (i = 0; i < [img layerCount]; i++)
    {
      PTLayer *l = [img layerAtIndex: i];
      [ls addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        [l name], @"Name",
        [NSNumber numberWithBool: [l visible]], @"Visible",
        [NSNumber numberWithInt: [l opacity]], @"Opacity",
        PTBlendModeName([l mode]), @"Mode",
        PTPNGDataForLayer(l), @"PNG", nil]];
    }
  return [NSPropertyListSerialization
           dataFromPropertyList: [NSDictionary dictionaryWithObjectsAndKeys:
             @"Painter", @"Format",
             [NSNumber numberWithInt: 1], @"Version",
             [NSNumber numberWithInt: [img width]], @"Width",
             [NSNumber numberWithInt: [img height]], @"Height",
             [NSNumber numberWithInt: [img activeIndex]], @"Active",
             ls, @"Layers", nil]
                         format: NSPropertyListBinaryFormat_v1_0
               errorDescription: NULL];
}

static PTImage *readNative(NSData *data, NSString **err)
{
  NSDictionary *d = [NSPropertyListSerialization
                      propertyListFromData: data
                          mutabilityOption: NSPropertyListImmutable
                                    format: NULL errorDescription: NULL];
  NSArray *ls;
  PTImage *img;
  int w, h, i;

  if (![d isKindOfClass: [NSDictionary class]]
      || ![[d objectForKey: @"Format"] isEqual: @"Painter"])
    FAIL(@"Not a Painter document.");
  w = [[d objectForKey: @"Width"] intValue];
  h = [[d objectForKey: @"Height"] intValue];
  ls = [d objectForKey: @"Layers"];
  if (w <= 0 || h <= 0 || [ls count] == 0)
    FAIL(@"Damaged Painter document.");
  img = [[[PTImage alloc] initWithWidth: w height: h background: 0] autorelease];
  [[img layers] removeAllObjects];
  for (i = 0; i < (int)[ls count]; i++)
    {
      NSDictionary *ld = [ls objectAtIndex: i];
      PTLayer *src = PTLayerFromBitmapData([ld objectForKey: @"PNG"]);
      PTLayer *l = [[PTLayer alloc] initWithWidth: w height: h];
      NSString *mode = [ld objectForKey: @"Mode"];
      int m;
      if (src)
        [l drawLayer: src atX: 0 y: 0 over: NO];
      [l setName: [ld objectForKey: @"Name"] ? [ld objectForKey: @"Name"] : @"Layer"];
      [l setVisible: [ld objectForKey: @"Visible"] ? [[ld objectForKey: @"Visible"] boolValue] : YES];
      [l setOpacity: [ld objectForKey: @"Opacity"] ? [[ld objectForKey: @"Opacity"] intValue] : 255];
      for (m = 0; m < PTBlendCount; m++)
        if ([PTBlendModeName(m) isEqual: mode])
          [l setMode: m];
      [[img layers] addObject: l];
      [l release];
    }
  [img setActiveIndex: [[d objectForKey: @"Active"] intValue]];
  return img;
}

/* ------------------------------------------------------------------ */

PTImage *PTReadImageData(NSData *data, NSString *ext, NSString **err)
{
  const unsigned char *p = [data bytes];
  NSUInteger n = [data length];
  PTLayer *l;
  PTImage *img;

  if (n < 4)
    FAIL(@"The file is empty or too short.");
  /* sniff by content first, the extension may lie */
  if (n > 8 && (!memcmp(p, "bplist", 6) || !memcmp(p, "<?xml", 5)))
    return readNative(data, err);
  if (!memcmp(p, "GIF8", 4))
    return readGIF(data, err);
  if (n > 12 && !memcmp(p, "RIFF", 4) && !memcmp(p + 8, "WEBP", 4))
    return readWebP(data, err);
  if (n > 12 && !memcmp(p + 4, "ftyp", 4)
      && (!memcmp(p + 8, "hei", 3) || !memcmp(p + 8, "hev", 3)
          || !memcmp(p + 8, "mif1", 4) || !memcmp(p + 8, "msf1", 4)
          || !memcmp(p + 8, "avi", 3)))
    return readHEIF(data, err);
  if (p[0] == 'B' && p[1] == 'M')
    return readBMP(data, err);
  if (p[0] == 10 && p[1] <= 5 && p[2] <= 1 && n > 128
      && [[ext lowercaseString] isEqual: @"pcx"])
    return readPCX(data, err);
  if ([[ext lowercaseString] isEqual: @"painter"])
    return readNative(data, err);
  l = PTLayerFromBitmapData(data);
  if (l == nil)
    FAIL(@"The image format is not recognised.");
  img = [[[PTImage alloc] initWithWidth: [l width] height: [l height]
                             background: 0] autorelease];
  [[img activeLayer] drawLayer: l atX: 0 y: 0 over: NO];
  return img;
}

NSData *PTWriteImageData(PTImage *img, NSString *ext, NSString **err)
{
  NSData *d = nil;
  ext = [ext lowercaseString];
  if ([ext isEqual: @"painter"])
    d = writeNative(img);
  else if ([ext isEqual: @"gif"])
    d = writeGIF(img);
  else if ([ext isEqual: @"pcx"])
    d = writePCX(img);
  else if ([ext isEqual: @"bmp"])
    d = writeBMP(img);
  else if ([ext isEqual: @"webp"])
    d = writeWebP(img);
  else if ([ext isEqual: @"heic"] || [ext isEqual: @"heif"] || [ext isEqual: @"avif"])
    {
      d = writeHEIF(img, [ext isEqual: @"avif"], err);
      if (d == nil)
        return nil;
    }
  else
    {
      PTLayer *f = [img flattened];
      if ([ext isEqual: @"jpg"] || [ext isEqual: @"jpeg"])
        d = [repForPixels([f pixels], [f width], [f height], NO, 0xffffffffu)
              representationUsingType: NSJPEGFileType
                           properties: [NSDictionary dictionaryWithObject:
                             [NSNumber numberWithFloat: 0.9]
                                                       forKey: NSImageCompressionFactor]];
      else if ([ext isEqual: @"tif"] || [ext isEqual: @"tiff"])
        d = [repForPixels([f pixels], [f width], [f height], YES, 0)
              TIFFRepresentation];
      else
        d = PTPNGDataForLayer(f);
    }
  if (d == nil || [d length] == 0)
    FAIL([NSString stringWithFormat: @"Could not encode %@ data.", ext]);
  return d;
}
