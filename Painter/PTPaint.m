/* PTPaint.m - pixel plotting, brushes, lines, shapes, fill, gradient */
#import "PTPaint.h"

static inline void touch(PTPaintCtx *c, int x, int y)
{
  if (PTRectIsEmpty(c->dirty))
    c->dirty = PTMakeRect(x, y, 1, 1);
  else
    {
      if (x < c->dirty.x) { c->dirty.w += c->dirty.x - x; c->dirty.x = x; }
      else if (x >= c->dirty.x + c->dirty.w) c->dirty.w = x - c->dirty.x + 1;
      if (y < c->dirty.y) { c->dirty.h += c->dirty.y - y; c->dirty.y = y; }
      else if (y >= c->dirty.y + c->dirty.h) c->dirty.h = y - c->dirty.y + 1;
    }
}

static inline BOOL inClip(PTPaintCtx *c, int x, int y)
{
  return x >= c->clip.x && y >= c->clip.y
    && x < c->clip.x + c->clip.w && y < c->clip.y + c->clip.h;
}

/* paint one pixel with an explicit colour and coverage (1..255); the
 * stroke mask remembers the coverage already applied, so overlapping
 * dabs keep the maximum instead of building up */
static inline void rawPlotCov(PTPaintCtx *c, int x, int y, PTPixel color, int cov)
{
  int i, op;
  PTPixel src;
  if (!inClip(c, x, y) || cov <= 0)
    return;
  i = y * c->w + x;
  if (c->mask)
    {
      if (c->mask[i] >= cov)
        return;
      c->mask[i] = cov;
      src = c->base ? c->base[i] : c->px[i];
    }
  else
    src = c->px[i];
  op = c->opacity * cov / 255;
  c->px[i] = c->erase ? PTErase(src, op) : PTBlendOver(src, color, op);
  touch(c, x, y);
}

static inline void rawPlotColor(PTPaintCtx *c, int x, int y, PTPixel color)
{
  rawPlotCov(c, x, y, color, 255);
}

static inline void rawPlot(PTPaintCtx *c, int x, int y)
{
  rawPlotColor(c, x, y, c->color);
}

void PTPaintPlot(PTPaintCtx *c, int x, int y)
{
  rawPlot(c, x, y);
  if (c->mirror & 1) rawPlot(c, c->w - 1 - x, y);
  if (c->mirror & 2) rawPlot(c, x, c->h - 1 - y);
  if ((c->mirror & 3) == 3) rawPlot(c, c->w - 1 - x, c->h - 1 - y);
}

/* custom brushes are stamped directly (no mask), like GrafX2 brushes;
 * the brush is centred on the hot spot and flipped for mirror copies */
static void stampCustom(PTPaintCtx *c, int cx, int cy, BOOL fx, BOOL fy)
{
  PTLayer *b = c->custom;
  int bw = [b width], bh = [b height], i, j;
  PTPixel *bp = [b pixels];
  int ox = cx - bw / 2, oy = cy - bh / 2;
  for (j = 0; j < bh; j++)
    for (i = 0; i < bw; i++)
      {
        int x = ox + i, y = oy + j, k;
        PTPixel p = bp[(fy ? bh - 1 - j : j) * bw + (fx ? bw - 1 - i : i)];
        if (PTA(p) == 0 || !inClip(c, x, y))
          continue;
        k = y * c->w + x;
        if (c->erase)
          c->px[k] = PTErase(c->px[k], PTA(p) * c->opacity / 255);
        else
          {
            if (c->customUseColor)
              p = (c->color & 0x00ffffffu)
                | ((PTPixel)(PTA(p) * PTA(c->color) / 255) << 24);
            c->px[k] = PTBlendOver(c->px[k], p, c->opacity);
          }
        touch(c, x, y);
      }
}

static void stampAt(PTPaintCtx *c, int x, int y, BOOL fx, BOOL fy)
{
  int s = c->size, i, j, o;
  if (c->shape == PTShapeCustom && c->custom)
    {
      stampCustom(c, x, y, fx, fy);
      return;
    }
  if (s <= 1)
    {
      rawPlot(c, x, y);
      return;
    }
  o = (s - 1) / 2;
  if (c->shape == PTShapeSquare)
    {
      for (j = 0; j < s; j++)
        for (i = 0; i < s; i++)
          rawPlot(c, x - o + i, y - o + j);
      return;
    }
  {
    double cc = (s - 1) / 2.0, rad = s / 2.0, r2 = rad * rad + 0.2;
    double core = 1.0 - c->fade / 100.0;
    for (j = 0; j < s; j++)
      for (i = 0; i < s; i++)
        {
          double dx = i - cc, dy = j - cc, d2 = dx * dx + dy * dy;
          if (d2 > r2)
            continue;
          if (c->fade <= 0)
            rawPlot(c, x - o + i, y - o + j);
          else
            {
              double d = sqrt(d2) / rad, t;
              int cov = 255;
              if (d > core)
                {
                  t = (d - core) / (1.0 - core + 1e-9);
                  t = t > 1 ? 1 : t;
                  cov = (int)lround(255 * (1 - t * t * (3 - 2 * t)));
                }
              rawPlotCov(c, x - o + i, y - o + j, c->color, cov);
            }
        }
  }
}

void PTPaintStamp(PTPaintCtx *c, int x, int y)
{
  stampAt(c, x, y, NO, NO);
  if (c->mirror & 1) stampAt(c, c->w - 1 - x, y, YES, NO);
  if (c->mirror & 2) stampAt(c, x, c->h - 1 - y, NO, YES);
  if ((c->mirror & 3) == 3) stampAt(c, c->w - 1 - x, c->h - 1 - y, YES, YES);
}

void PTPaintLine(PTPaintCtx *c, int x0, int y0, int x1, int y1)
{
  int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
  int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
  int err = dx + dy, e2;
  for (;;)
    {
      PTPaintStamp(c, x0, y0);
      if (x0 == x1 && y0 == y1)
        break;
      e2 = 2 * err;
      if (e2 >= dy) { err += dy; x0 += sx; }
      if (e2 <= dx) { err += dx; y0 += sy; }
    }
}

void PTPaintRect(PTPaintCtx *c, int x0, int y0, int x1, int y1, BOOL filled)
{
  int t;
  if (x0 > x1) { t = x0; x0 = x1; x1 = t; }
  if (y0 > y1) { t = y0; y0 = y1; y1 = t; }
  if (filled)
    {
      int x, y;
      for (y = y0; y <= y1; y++)
        for (x = x0; x <= x1; x++)
          PTPaintPlot(c, x, y);
      return;
    }
  PTPaintLine(c, x0, y0, x1, y0);
  PTPaintLine(c, x1, y0, x1, y1);
  PTPaintLine(c, x1, y1, x0, y1);
  PTPaintLine(c, x0, y1, x0, y0);
}

static void hspan(PTPaintCtx *c, int xa, int xb, int y)
{
  int x;
  for (x = xa; x <= xb; x++)
    PTPaintPlot(c, x, y);
}

/* ellipse inscribed in a pixel rectangle (A. Zingl's algorithm) */
void PTPaintEllipse(PTPaintCtx *c, int x0, int y0, int x1, int y1, BOOL filled)
{
  long a = labs((long)x1 - x0), b = labs((long)y1 - y0), b1 = b & 1;
  double dx = 4 * (1.0 - a) * b * b, dy = 4 * (b1 + 1) * a * a;
  double err = dx + dy + b1 * a * a, e2;

  if (x0 > x1) { x0 = x1; x1 += a; }
  if (y0 > y1) y0 = y1;
  y0 += (b + 1) / 2;
  y1 = y0 - b1;
  a = 8 * a * a;
  b1 = 8 * b * b;
  do
    {
      if (filled)
        {
          hspan(c, x0, x1, y0);
          hspan(c, x0, x1, y1);
        }
      else
        {
          PTPaintStamp(c, x1, y0);
          PTPaintStamp(c, x0, y0);
          PTPaintStamp(c, x0, y1);
          PTPaintStamp(c, x1, y1);
        }
      e2 = 2 * err;
      if (e2 <= dy) { y0++; y1--; err += dy += a; }
      if (e2 >= dx || 2 * err > dy) { x0++; x1--; err += dx += b1; }
    }
  while (x0 <= x1);

  while (y0 - y1 <= b)
    {
      if (filled)
        {
          hspan(c, x0 - 1, x1 + 1, y0++);
          hspan(c, x0 - 1, x1 + 1, y1--);
        }
      else
        {
          PTPaintStamp(c, x0 - 1, y0);
          PTPaintStamp(c, x1 + 1, y0++);
          PTPaintStamp(c, x0 - 1, y1);
          PTPaintStamp(c, x1 + 1, y1--);
        }
    }
}

void PTPaintSpray(PTPaintCtx *c, int x, int y, int radius, int dots)
{
  unsigned char *m = c->mask;
  int i;
  c->mask = NULL;   /* spray accumulates */
  if (radius < 1)
    radius = 1;
  for (i = 0; i < dots; i++)
    {
      double ang = (random() % 36000) * M_PI / 18000.0;
      double r = radius * sqrt((random() % 10000) / 10000.0);
      int px = x + (int)lround(r * cos(ang)), py = y + (int)lround(r * sin(ang));
      PTPaintPlot(c, px, py);
    }
  c->mask = m;
}

static inline BOOL similar(PTPixel a, PTPixel b, int tol)
{
  if (a == b)
    return YES;
  if (PTA(a) == 0 && PTA(b) == 0)
    return YES;
  return abs(PTR(a) - PTR(b)) <= tol && abs(PTG(a) - PTG(b)) <= tol
    && abs(PTB(a) - PTB(b)) <= tol && abs(PTA(a) - PTA(b)) <= tol;
}

void PTPaintFill(PTPaintCtx *c, const PTPixel *sample, int sx, int sy,
                 int tol, BOOL contiguous)
{
  PTPixel seed;
  PTRect r = c->clip;
  int x, y;

  if (!inClip(c, sx, sy))
    return;
  seed = sample[sy * c->w + sx];
  if (!contiguous)
    {
      for (y = r.y; y < r.y + r.h; y++)
        for (x = r.x; x < r.x + r.w; x++)
          if (similar(sample[y * c->w + x], seed, tol))
            rawPlot(c, x, y);
      return;
    }
  {
    /* scanline fill with an explicit stack */
    unsigned char *seen = calloc((size_t)c->w * c->h, 1);
    int cap = 4096, n = 0;
    int *stack = malloc(sizeof(int) * 2 * cap);
#define PUSH(px, py) do { if (n >= cap) { cap *= 2; \
      stack = realloc(stack, sizeof(int) * 2 * cap); } \
      stack[2 * n] = (px); stack[2 * n + 1] = (py); n++; } while (0)
#define OK(px, py) (inClip(c, px, py) && !seen[(py) * c->w + (px)] \
                    && similar(sample[(py) * c->w + (px)], seed, tol))
    PUSH(sx, sy);
    while (n > 0)
      {
        int xl, xr, i;
        n--;
        x = stack[2 * n];
        y = stack[2 * n + 1];
        if (!OK(x, y))
          continue;
        xl = x;
        while (OK(xl - 1, y)) xl--;
        xr = x;
        while (OK(xr + 1, y)) xr++;
        for (i = xl; i <= xr; i++)
          {
            seen[y * c->w + i] = 1;
            rawPlot(c, i, y);
          }
        for (i = xl; i <= xr; i++)
          {
            if (OK(i, y - 1) && !(i > xl && OK(i - 1, y - 1))) PUSH(i, y - 1);
            if (OK(i, y + 1) && !(i > xl && OK(i - 1, y + 1))) PUSH(i, y + 1);
          }
      }
#undef PUSH
#undef OK
    free(stack);
    free(seen);
  }
}

static const unsigned char bayer8[8][8] = {
  { 0, 32,  8, 40,  2, 34, 10, 42}, {48, 16, 56, 24, 50, 18, 58, 26},
  {12, 44,  4, 36, 14, 46,  6, 38}, {60, 28, 52, 20, 62, 30, 54, 22},
  { 3, 35, 11, 43,  1, 33,  9, 41}, {51, 19, 59, 27, 49, 17, 57, 25},
  {15, 47,  7, 39, 13, 45,  5, 37}, {63, 31, 55, 23, 61, 29, 53, 21}
};

void PTPaintGradient(PTPaintCtx *c, PTPixel a, PTPixel b,
                     int x0, int y0, int x1, int y1,
                     BOOL dithered, BOOL radial)
{
  PTRect r = c->clip;
  double vx = x1 - x0, vy = y1 - y0, len2 = vx * vx + vy * vy;
  int x, y;
  if (len2 < 1)
    len2 = 1;
  for (y = r.y; y < r.y + r.h; y++)
    for (x = r.x; x < r.x + r.w; x++)
      {
        double t;
        PTPixel p;
        if (radial)
          t = sqrt(((x - x0) * (x - x0) + (y - y0) * (y - y0)) / len2);
        else
          t = ((x - x0) * vx + (y - y0) * vy) / len2;
        if (t < 0) t = 0;
        if (t > 1) t = 1;
        if (dithered)
          p = (t * 64.0 > bayer8[y & 7][x & 7] + 0.5) ? b : a;
        else
          p = PTMakePixel((int)lround(PTR(a) + (PTR(b) - PTR(a)) * t),
                          (int)lround(PTG(a) + (PTG(b) - PTG(a)) * t),
                          (int)lround(PTB(a) + (PTB(b) - PTB(a)) * t),
                          (int)lround(PTA(a) + (PTA(b) - PTA(a)) * t));
        rawPlotColor(c, x, y, p);
      }
}
