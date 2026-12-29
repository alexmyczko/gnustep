/* PTFilters.m */
#import "PTFilters.h"

#define EACH(l, r) \
  PTPixel *px_ = [l pixels]; int w_ = [l width], x_, y_; \
  r = PTIntersectRect(r, PTMakeRect(0, 0, w_, [l height])); \
  for (y_ = r.y; y_ < r.y + r.h; y_++) \
    for (x_ = r.x; x_ < r.x + r.w; x_++)
#define PIX px_[y_ * w_ + x_]

void PTFilterInvert(PTLayer *l, PTRect r)
{
  EACH(l, r)
    {
      PTPixel p = PIX;
      PIX = PTMakePixel(255 - PTR(p), 255 - PTG(p), 255 - PTB(p), PTA(p));
    }
}

void PTFilterDesaturate(PTLayer *l, PTRect r)
{
  EACH(l, r)
    {
      PTPixel p = PIX;
      int v = (PTR(p) * 299 + PTG(p) * 587 + PTB(p) * 114 + 500) / 1000;
      PIX = PTMakePixel(v, v, v, PTA(p));
    }
}

void PTFilterBrightnessContrast(PTLayer *l, PTRect r, int br, int ct)
{
  /* br, ct in -100..100 */
  double f = (ct >= 0) ? 1.0 + ct * 3.0 / 100.0 : 1.0 + ct / 100.0;
  int lut[256], i;
  for (i = 0; i < 256; i++)
    lut[i] = PTClamp255((int)lround((i - 128) * f + 128 + br * 2.55));
  {
    EACH(l, r)
      {
        PTPixel p = PIX;
        PIX = PTMakePixel(lut[PTR(p)], lut[PTG(p)], lut[PTB(p)], PTA(p));
      }
  }
}

static void rgb2hsl(int r, int g, int b, double *h, double *s, double *l)
{
  double R = r / 255.0, G = g / 255.0, B = b / 255.0;
  double mx = MAX(R, MAX(G, B)), mn = MIN(R, MIN(G, B)), d = mx - mn;
  *l = (mx + mn) / 2;
  if (d < 1e-9) { *h = 0; *s = 0; return; }
  *s = *l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
  if (mx == R)      *h = (G - B) / d + (G < B ? 6 : 0);
  else if (mx == G) *h = (B - R) / d + 2;
  else              *h = (R - G) / d + 4;
  *h /= 6;
}

static double hue2rgb(double p, double q, double t)
{
  if (t < 0) t += 1;
  if (t > 1) t -= 1;
  if (t < 1.0 / 6) return p + (q - p) * 6 * t;
  if (t < 0.5) return q;
  if (t < 2.0 / 3) return p + (q - p) * (2.0 / 3 - t) * 6;
  return p;
}

static void hsl2rgb(double h, double s, double l, int *r, int *g, int *b)
{
  double q, p;
  if (s < 1e-9)
    {
      *r = *g = *b = (int)lround(l * 255);
      return;
    }
  q = l < 0.5 ? l * (1 + s) : l + s - l * s;
  p = 2 * l - q;
  *r = (int)lround(hue2rgb(p, q, h + 1.0 / 3) * 255);
  *g = (int)lround(hue2rgb(p, q, h) * 255);
  *b = (int)lround(hue2rgb(p, q, h - 1.0 / 3) * 255);
}

void PTFilterHueSaturation(PTLayer *l, PTRect r, int hue, int sat, int light)
{
  EACH(l, r)
    {
      PTPixel p = PIX;
      double h, s, li;
      int R, G, B;
      if (PTA(p) == 0)
        continue;
      rgb2hsl(PTR(p), PTG(p), PTB(p), &h, &s, &li);
      h = fmod(h + hue / 360.0 + 1.0, 1.0);
      s = s * (1 + sat / 100.0);
      s = s < 0 ? 0 : (s > 1 ? 1 : s);
      if (light > 0) li = li + (1 - li) * light / 100.0;
      else li = li * (1 + light / 100.0);
      hsl2rgb(h, s, li, &R, &G, &B);
      PIX = PTMakePixel(PTClamp255(R), PTClamp255(G), PTClamp255(B), PTA(p));
    }
}

void PTFilterPosterize(PTLayer *l, PTRect r, int levels)
{
  int lut[256], i;
  levels = MAX(2, MIN(levels, 256));
  for (i = 0; i < 256; i++)
    lut[i] = (int)lround(lround(i * (levels - 1) / 255.0) * 255.0 / (levels - 1));
  {
    EACH(l, r)
      {
        PTPixel p = PIX;
        PIX = PTMakePixel(lut[PTR(p)], lut[PTG(p)], lut[PTB(p)], PTA(p));
      }
  }
}

void PTFilterThreshold(PTLayer *l, PTRect r, int level, PTPixel dark, PTPixel light)
{
  EACH(l, r)
    {
      PTPixel p = PIX;
      int v = (PTR(p) * 299 + PTG(p) * 587 + PTB(p) * 114) / 1000;
      PTPixel q = v >= level ? light : dark;
      PIX = (q & 0x00ffffffu) | ((PTPixel)(PTA(p) * PTA(q) / 255) << 24);
    }
}

/* separable box blur, premultiplied, run three times ~ gaussian */
void PTFilterBlur(PTLayer *l, PTRect r, int radius)
{
  int w = [l width], h = [l height], pass, x, y, k, n;
  PTPixel *px = [l pixels];
  float *buf, *tmp;
  r = PTIntersectRect(r, PTMakeRect(0, 0, w, h));
  if (PTRectIsEmpty(r) || radius < 1)
    return;
  n = r.w * r.h;
  buf = malloc(sizeof(float) * 4 * n);
  tmp = malloc(sizeof(float) * 4 * MAX(r.w, r.h));
  for (y = 0; y < r.h; y++)
    for (x = 0; x < r.w; x++)
      {
        PTPixel p = px[(r.y + y) * w + r.x + x];
        float a = PTA(p) / 255.0f, *o = buf + 4 * (y * r.w + x);
        o[0] = PTR(p) * a; o[1] = PTG(p) * a; o[2] = PTB(p) * a; o[3] = PTA(p);
      }
  for (pass = 0; pass < 3; pass++)
    {
      /* horizontal */
      for (y = 0; y < r.h; y++)
        {
          float *row = buf + 4 * y * r.w;
          for (x = 0; x < r.w; x++)
            {
              float s[4] = { 0, 0, 0, 0 };
              int cnt = 0, i;
              for (i = x - radius; i <= x + radius; i++)
                {
                  int ci = MAX(0, MIN(r.w - 1, i));
                  for (k = 0; k < 4; k++) s[k] += row[4 * ci + k];
                  cnt++;
                }
              for (k = 0; k < 4; k++) tmp[4 * x + k] = s[k] / cnt;
            }
          memcpy(row, tmp, sizeof(float) * 4 * r.w);
        }
      /* vertical */
      for (x = 0; x < r.w; x++)
        {
          for (y = 0; y < r.h; y++)
            {
              float s[4] = { 0, 0, 0, 0 };
              int cnt = 0, i;
              for (i = y - radius; i <= y + radius; i++)
                {
                  int ci = MAX(0, MIN(r.h - 1, i));
                  for (k = 0; k < 4; k++) s[k] += buf[4 * (ci * r.w + x) + k];
                  cnt++;
                }
              for (k = 0; k < 4; k++) tmp[4 * y + k] = s[k] / cnt;
            }
          for (y = 0; y < r.h; y++)
            for (k = 0; k < 4; k++)
              buf[4 * (y * r.w + x) + k] = tmp[4 * y + k];
        }
    }
  for (y = 0; y < r.h; y++)
    for (x = 0; x < r.w; x++)
      {
        float *o = buf + 4 * (y * r.w + x);
        int a = (int)lroundf(o[3]);
        float af = o[3] / 255.0f;
        px[(r.y + y) * w + r.x + x] = a <= 0 ? 0
          : PTMakePixel(PTClamp255((int)lroundf(o[0] / af)),
                        PTClamp255((int)lroundf(o[1] / af)),
                        PTClamp255((int)lroundf(o[2] / af)), PTClamp255(a));
      }
  free(tmp);
  free(buf);
}

void PTFilterSharpen(PTLayer *l, PTRect r, int amount)
{
  int w = [l width], h = [l height], x, y;
  PTPixel *px = [l pixels], *src;
  double f = amount / 100.0;
  r = PTIntersectRect(r, PTMakeRect(0, 0, w, h));
  if (PTRectIsEmpty(r))
    return;
  src = malloc(sizeof(PTPixel) * w * h);
  memcpy(src, px, sizeof(PTPixel) * w * h);
  for (y = r.y; y < r.y + r.h; y++)
    for (x = r.x; x < r.x + r.w; x++)
      {
        PTPixel c = src[y * w + x];
        int xl = MAX(x - 1, 0), xr = MIN(x + 1, w - 1);
        int yu = MAX(y - 1, 0), yd = MIN(y + 1, h - 1), ch, out[3];
        PTPixel n4[4];
        n4[0] = src[y * w + xl]; n4[1] = src[y * w + xr];
        n4[2] = src[yu * w + x]; n4[3] = src[yd * w + x];
        for (ch = 0; ch < 3; ch++)
          {
            int sh = ch * 8, cv = (c >> sh) & 0xff, sum = 0, i;
            for (i = 0; i < 4; i++) sum += (n4[i] >> sh) & 0xff;
            out[ch] = PTClamp255((int)lround(cv + f * (4 * cv - sum)));
          }
        px[y * w + x] = PTMakePixel(out[0], out[1], out[2], PTA(c));
      }
  free(src);
}

void PTFilterPixelate(PTLayer *l, PTRect r, int size)
{
  int w = [l width], h = [l height], bx, by, x, y;
  PTPixel *px = [l pixels];
  r = PTIntersectRect(r, PTMakeRect(0, 0, w, h));
  if (size < 2)
    return;
  for (by = r.y; by < r.y + r.h; by += size)
    for (bx = r.x; bx < r.x + r.w; bx += size)
      {
        int ex = MIN(bx + size, r.x + r.w), ey = MIN(by + size, r.y + r.h);
        long sr = 0, sg = 0, sb = 0, sa = 0, n = 0;
        PTPixel avg;
        for (y = by; y < ey; y++)
          for (x = bx; x < ex; x++)
            {
              PTPixel p = px[y * w + x];
              sr += PTR(p) * PTA(p); sg += PTG(p) * PTA(p);
              sb += PTB(p) * PTA(p); sa += PTA(p); n++;
            }
        avg = sa ? PTMakePixel(sr / sa, sg / sa, sb / sa, sa / n) : 0;
        for (y = by; y < ey; y++)
          for (x = bx; x < ex; x++)
            px[y * w + x] = avg;
      }
}

/* GrafX2-style outline: transparent pixels touching opaque ones get color */
void PTFilterOutline(PTLayer *l, PTRect r, PTPixel color, BOOL diag)
{
  int w = [l width], h = [l height], x, y, dx, dy;
  PTPixel *px = [l pixels], *src;
  r = PTIntersectRect(r, PTMakeRect(0, 0, w, h));
  src = malloc(sizeof(PTPixel) * w * h);
  memcpy(src, px, sizeof(PTPixel) * w * h);
  for (y = r.y; y < r.y + r.h; y++)
    for (x = r.x; x < r.x + r.w; x++)
      {
        BOOL hit = NO;
        if (PTA(src[y * w + x]) >= 128)
          continue;
        for (dy = -1; dy <= 1 && !hit; dy++)
          for (dx = -1; dx <= 1 && !hit; dx++)
            {
              int nx = x + dx, ny = y + dy;
              if ((dx == 0 && dy == 0) || (!diag && dx && dy))
                continue;
              if (nx >= 0 && ny >= 0 && nx < w && ny < h
                  && PTA(src[ny * w + nx]) >= 128)
                hit = YES;
            }
        if (hit)
          px[y * w + x] = color;
      }
  free(src);
}

void PTFilterNoise(PTLayer *l, PTRect r, int amount, BOOL mono)
{
  EACH(l, r)
    {
      PTPixel p = PIX;
      int nr, ng, nb;
      if (PTA(p) == 0)
        continue;
      nr = (int)(random() % (2 * amount + 1)) - amount;
      ng = mono ? nr : (int)(random() % (2 * amount + 1)) - amount;
      nb = mono ? nr : (int)(random() % (2 * amount + 1)) - amount;
      PIX = PTMakePixel(PTClamp255(PTR(p) + nr), PTClamp255(PTG(p) + ng),
                        PTClamp255(PTB(p) + nb), PTA(p));
    }
}

void PTFilterReplaceColor(PTLayer *l, PTRect r, PTPixel from, PTPixel to, int tol)
{
  EACH(l, r)
    {
      PTPixel p = PIX;
      if (abs(PTR(p) - PTR(from)) <= tol && abs(PTG(p) - PTG(from)) <= tol
          && abs(PTB(p) - PTB(from)) <= tol && abs(PTA(p) - PTA(from)) <= tol)
        PIX = to;
    }
}

static inline int nearest(const PTPixel *pal, int n, int r, int g, int b)
{
  int i, best = 0, bd = INT_MAX;
  for (i = 0; i < n; i++)
    {
      int dr = r - PTR(pal[i]), dg = g - PTG(pal[i]), db = b - PTB(pal[i]);
      int d = 3 * dr * dr + 4 * dg * dg + 2 * db * db;
      if (d < bd) { bd = d; best = i; if (!d) break; }
    }
  return best;
}

static const unsigned char bayer8[8][8] = {
  { 0, 32,  8, 40,  2, 34, 10, 42}, {48, 16, 56, 24, 50, 18, 58, 26},
  {12, 44,  4, 36, 14, 46,  6, 38}, {60, 28, 52, 20, 62, 30, 54, 22},
  { 3, 35, 11, 43,  1, 33,  9, 41}, {51, 19, 59, 27, 49, 17, 57, 25},
  {15, 47,  7, 39, 13, 45,  5, 37}, {63, 31, 55, 23, 61, 29, 53, 21}
};

void PTFilterReduceToPalette(PTLayer *l, PTRect r, const PTPixel *pal, int n,
                             int dither)
{
  int w = [l width], h = [l height], x, y;
  PTPixel *px = [l pixels];
  float *err = NULL;
  r = PTIntersectRect(r, PTMakeRect(0, 0, w, h));
  if (PTRectIsEmpty(r) || n < 1)
    return;
  if (dither == 1)
    err = calloc((size_t)3 * (r.w + 2) * 2, sizeof(float));
  for (y = r.y; y < r.y + r.h; y++)
    {
      float *cur = err ? err + 3 * (r.w + 2) * ((y - r.y) & 1) : NULL;
      float *nxt = err ? err + 3 * (r.w + 2) * (((y - r.y) + 1) & 1) : NULL;
      if (nxt)
        memset(nxt, 0, sizeof(float) * 3 * (r.w + 2));
      for (x = r.x; x < r.x + r.w; x++)
        {
          PTPixel p = px[y * w + x], q;
          int cr = PTR(p), cg = PTG(p), cb = PTB(p), i = x - r.x + 1;
          if (PTA(p) == 0)
            continue;
          if (dither == 1)
            {
              cr = PTClamp255((int)lroundf(cr + cur[3 * i]));
              cg = PTClamp255((int)lroundf(cg + cur[3 * i + 1]));
              cb = PTClamp255((int)lroundf(cb + cur[3 * i + 2]));
            }
          else if (dither == 2)
            {
              int t = (bayer8[y & 7][x & 7] - 32) * 48 / 64;
              cr = PTClamp255(cr + t); cg = PTClamp255(cg + t); cb = PTClamp255(cb + t);
            }
          q = pal[nearest(pal, n, cr, cg, cb)];
          px[y * w + x] = (q & 0x00ffffffu) | (p & 0xff000000u);
          if (dither == 1)
            {
              float er = cr - PTR(q), eg = cg - PTG(q), eb = cb - PTB(q);
              float e[3] = { er, eg, eb };
              int k;
              for (k = 0; k < 3; k++)
                {
                  cur[3 * (i + 1) + k] += e[k] * 7 / 16;
                  nxt[3 * (i - 1) + k] += e[k] * 3 / 16;
                  nxt[3 * i + k] += e[k] * 5 / 16;
                  nxt[3 * (i + 1) + k] += e[k] * 1 / 16;
                }
            }
        }
    }
  free(err);
}

/* ---- median cut ---- */

typedef struct { int lo, hi; } MCBox;
static int mcChannel;
static int mcCompare(const void *a, const void *b)
{
  int sh = mcChannel * 8;
  return (int)((*(const PTPixel *)a >> sh) & 0xff)
       - (int)((*(const PTPixel *)b >> sh) & 0xff);
}

static void boxRange(PTPixel *c, MCBox b, int *ch, int *range)
{
  int mn[3] = { 255, 255, 255 }, mx[3] = { 0, 0, 0 }, i, k;
  for (i = b.lo; i < b.hi; i++)
    for (k = 0; k < 3; k++)
      {
        int v = (c[i] >> (k * 8)) & 0xff;
        if (v < mn[k]) mn[k] = v;
        if (v > mx[k]) mx[k] = v;
      }
  *ch = 0;
  *range = -1;
  for (k = 0; k < 3; k++)
    if (mx[k] - mn[k] > *range) { *range = mx[k] - mn[k]; *ch = k; }
}

int PTMedianCut(const PTPixel *px, int n, int maxColors, PTPixel *out)
{
  PTPixel *c = malloc(sizeof(PTPixel) * (n ? n : 1));
  MCBox boxes[256];
  int m = 0, i, nb = 1;
  for (i = 0; i < n; i++)
    if (PTA(px[i]) >= 128)
      c[m++] = px[i] & 0x00ffffffu;
  if (m == 0)
    {
      free(c);
      out[0] = 0xff000000u;
      return 1;
    }
  boxes[0].lo = 0;
  boxes[0].hi = m;
  while (nb < maxColors)
    {
      int best = -1, bestRange = 0, ch = 0, b;
      for (b = 0; b < nb; b++)
        {
          int bc, br;
          if (boxes[b].hi - boxes[b].lo < 2)
            continue;
          boxRange(c, boxes[b], &bc, &br);
          /* weight by population so big regions split first */
          br = br * 4 + (int)MIN(1000, (boxes[b].hi - boxes[b].lo) / 64);
          if (br > bestRange) { bestRange = br; best = b; ch = bc; }
        }
      if (best < 0 || bestRange == 0)
        break;
      {
        MCBox bx = boxes[best];
        int mid;
        mcChannel = ch;
        qsort(c + bx.lo, bx.hi - bx.lo, sizeof(PTPixel), mcCompare);
        mid = (bx.lo + bx.hi) / 2;
        boxes[best].hi = mid;
        boxes[nb].lo = mid;
        boxes[nb].hi = bx.hi;
        nb++;
      }
    }
  for (i = 0; i < nb; i++)
    {
      long r = 0, g = 0, b = 0;
      int k, cnt = boxes[i].hi - boxes[i].lo;
      for (k = boxes[i].lo; k < boxes[i].hi; k++)
        {
          r += PTR(c[k]); g += PTG(c[k]); b += PTB(c[k]);
        }
      out[i] = cnt ? PTMakePixel(r / cnt, g / cnt, b / cnt, 255) : 0xff000000u;
    }
  free(c);
  return nb;
}

void PTMapToPalette(const PTPixel *px, int n, const PTPixel *pal, int npal,
                    unsigned char *idx, int base, BOOL skipTransparent)
{
  int i;
  PTPixel lastP = 0;
  int lastI = -1;
  for (i = 0; i < n; i++)
    {
      PTPixel p = px[i];
      if (skipTransparent && PTA(p) < 128)
        {
          idx[i] = 0;
          continue;
        }
      if (lastI < 0 || p != lastP)
        {
          lastI = nearest(pal, npal, PTR(p), PTG(p), PTB(p));
          lastP = p;
        }
      idx[i] = (unsigned char)(base + lastI);
    }
}

static int cmpPix(const void *a, const void *b)
{
  PTPixel x = *(const PTPixel *)a, y = *(const PTPixel *)b;
  return x < y ? -1 : (x > y);
}

int PTCountColors(const PTPixel *px, int n)
{
  PTPixel *c;
  int i, cnt = 0;
  if (n <= 0)
    return 0;
  c = malloc(sizeof(PTPixel) * n);
  memcpy(c, px, sizeof(PTPixel) * n);
  qsort(c, n, sizeof(PTPixel), cmpPix);
  for (i = 0; i < n; i++)
    if (i == 0 || c[i] != c[i - 1])
      cnt++;
  free(c);
  return cnt;
}
