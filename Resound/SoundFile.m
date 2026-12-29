#import "SoundFile.h"
#include <math.h>
#include <string.h>
#include <stdint.h>

NSString *RSFormatName(int fmt)
{
  switch (fmt)
    {
    case RSFormatMulaw8:   return @"8-Bit Mu-Law";
    case RSFormatLinear8:  return @"8-Bit Linear";
    case RSFormatLinear16: return @"16-Bit Linear";
    case RSFormatLinear24: return @"24-Bit Linear";
    case RSFormatLinear32: return @"32-Bit Linear";
    case RSFormatFloat32:  return @"32-Bit Float";
    case RSFormatFloat64:  return @"64-Bit Float";
    case RSFormatAlaw8:    return @"8-Bit A-Law";
    }
  return @"Unknown";
}

NSArray *RSFormatNames(void)
{
  NSMutableArray *a = [NSMutableArray array];
  int i;
  for (i = 0; i < RSFormatCount; i++)
    [a addObject: RSFormatName(i)];
  return a;
}

int RSFormatBytes(int fmt)
{
  switch (fmt)
    {
    case RSFormatLinear16: return 2;
    case RSFormatLinear24: return 3;
    case RSFormatLinear32: case RSFormatFloat32: return 4;
    case RSFormatFloat64:  return 8;
    default: return 1;
    }
}

NSArray *RSSoundFileExtensions(void)
{
  return [NSArray arrayWithObjects: @"snd", @"au", @"wav", @"aif", @"aiff",
                  @"aifc", nil];
}

/* ---------------- G.711 (after the public domain Sun g711.c) ---------- */

static float ulaw2f(unsigned char u)
{
  int t;
  u = ~u;
  t = ((u & 0x0F) << 3) + 0x84;
  t <<= ((unsigned)u & 0x70) >> 4;
  return ((u & 0x80) ? (0x84 - t) : (t - 0x84)) / 32768.0f;
}

static float alaw2f(unsigned char a)
{
  int t, seg;
  a ^= 0x55;
  t = (a & 0x0F) << 4;
  seg = (a & 0x70) >> 4;
  if (seg == 0)
    t += 8;
  else if (seg == 1)
    t += 0x108;
  else
    {
      t += 0x108;
      t <<= seg - 1;
    }
  return ((a & 0x80) ? t : -t) / 32768.0f;
}

static int clamp16(float f)
{
  long v = lrintf(f * 32767.0f);
  if (v > 32767) v = 32767;
  if (v < -32768) v = -32768;
  return (int)v;
}

static unsigned char f2ulaw(float f)
{
  int pcm = clamp16(f), sign, exponent, expMask, mantissa;
  sign = (pcm >> 8) & 0x80;
  if (sign)
    pcm = -pcm;
  if (pcm > 32635)
    pcm = 32635;
  pcm += 0x84;
  exponent = 7;
  for (expMask = 0x4000; (pcm & expMask) == 0 && exponent > 0;
       exponent--, expMask >>= 1)
    ;
  mantissa = (pcm >> (exponent + 3)) & 0x0F;
  return ~(sign | (exponent << 4) | mantissa);
}

static unsigned char f2alaw(float f)
{
  static const int segEnd[8] = { 0xFF, 0x1FF, 0x3FF, 0x7FF,
                                 0xFFF, 0x1FFF, 0x3FFF, 0x7FFF };
  int pcm = clamp16(f), mask, seg;
  unsigned char aval;
  if (pcm >= 0)
    mask = 0xD5;
  else
    {
      mask = 0x55;
      pcm = -pcm - 8;
      if (pcm < 0)
        pcm = 0;
    }
  for (seg = 0; seg < 8; seg++)
    if (pcm <= segEnd[seg])
      break;
  if (seg >= 8)
    return 0x7F ^ mask;
  aval = seg << 4;
  if (seg < 2)
    aval |= (pcm >> 4) & 0x0F;
  else
    aval |= (pcm >> (seg + 3)) & 0x0F;
  return aval ^ mask;
}

/* ---------------- generic sample (de)coding --------------------------- */

static uint64_t getUInt(const unsigned char *p, int n, BOOL big)
{
  uint64_t v = 0;
  int i;
  if (big)
    for (i = 0; i < n; i++)
      v = (v << 8) | p[i];
  else
    for (i = n - 1; i >= 0; i--)
      v = (v << 8) | p[i];
  return v;
}

static void putUInt(unsigned char *p, uint64_t v, int n, BOOL big)
{
  int i;
  if (big)
    for (i = n - 1; i >= 0; i--, v >>= 8)
      p[i] = v & 0xFF;
  else
    for (i = 0; i < n; i++, v >>= 8)
      p[i] = v & 0xFF;
}

/* unsigned8: 8-bit linear is unsigned (WAV) instead of signed (AU, AIFF) */
static float decodeSample(const unsigned char *p, int fmt, BOOL big,
                          BOOL unsigned8)
{
  switch (fmt)
    {
    case RSFormatMulaw8:
      return ulaw2f(p[0]);
    case RSFormatAlaw8:
      return alaw2f(p[0]);
    case RSFormatLinear8:
      return unsigned8 ? (p[0] - 128) / 128.0f : ((signed char)p[0]) / 128.0f;
    case RSFormatLinear16:
      return (int16_t)getUInt(p, 2, big) / 32768.0f;
    case RSFormatLinear24:
      {
        int32_t v = (int32_t)(getUInt(p, 3, big) << 8);
        return (v >> 8) / 8388608.0f;
      }
    case RSFormatLinear32:
      return (int32_t)getUInt(p, 4, big) / 2147483648.0f;
    case RSFormatFloat32:
      {
        uint32_t u = (uint32_t)getUInt(p, 4, big);
        float f;
        memcpy(&f, &u, 4);
        return isfinite(f) ? f : 0;
      }
    case RSFormatFloat64:
      {
        uint64_t u = getUInt(p, 8, big);
        double d;
        memcpy(&d, &u, 8);
        return isfinite(d) ? (float)d : 0;
      }
    }
  return 0;
}

static double clampd(double v, double lo, double hi)
{
  return v < lo ? lo : (v > hi ? hi : v);
}

static void encodeSample(unsigned char *p, float f, int fmt, BOOL big,
                         BOOL unsigned8)
{
  switch (fmt)
    {
    case RSFormatMulaw8:
      p[0] = f2ulaw(f);
      break;
    case RSFormatAlaw8:
      p[0] = f2alaw(f);
      break;
    case RSFormatLinear8:
      {
        int v = (int)lrint(clampd(f * 127.0, -128, 127));
        p[0] = unsigned8 ? (unsigned char)(v + 128) : (unsigned char)(signed char)v;
        break;
      }
    case RSFormatLinear16:
      putUInt(p, (uint16_t)(int16_t)clamp16(f), 2, big);
      break;
    case RSFormatLinear24:
      {
        int32_t v = (int32_t)lrint(clampd(f * 8388607.0, -8388608, 8388607));
        putUInt(p, (uint32_t)v & 0xFFFFFF, 3, big);
        break;
      }
    case RSFormatLinear32:
      {
        int32_t v = (int32_t)llrint(clampd(f * 2147483647.0,
                                           -2147483648.0, 2147483647.0));
        putUInt(p, (uint32_t)v, 4, big);
        break;
      }
    case RSFormatFloat32:
      {
        uint32_t u;
        memcpy(&u, &f, 4);
        putUInt(p, u, 4, big);
        break;
      }
    case RSFormatFloat64:
      {
        double d = f;
        uint64_t u;
        memcpy(&u, &d, 8);
        putUInt(p, u, 8, big);
        break;
      }
    }
}

static NSMutableData *decodeBlock(const unsigned char *p, long frames, int ch,
                                  int fmt, BOOL big, BOOL unsigned8)
{
  int bps = RSFormatBytes(fmt);
  long i, n = frames * ch;
  NSMutableData *d = [NSMutableData dataWithLength: n * sizeof(float)];
  float *s = [d mutableBytes];
  for (i = 0; i < n; i++)
    s[i] = decodeSample(p + i * bps, fmt, big, unsigned8);
  return d;
}

static NSData *encodeBlock(const float *s, long frames, int ch, int fmt,
                           BOOL big, BOOL unsigned8)
{
  int bps = RSFormatBytes(fmt);
  long i, n = frames * ch;
  NSMutableData *d = [NSMutableData dataWithLength: n * bps];
  unsigned char *p = [d mutableBytes];
  for (i = 0; i < n; i++)
    encodeSample(p + i * bps, s[i], fmt, big, unsigned8);
  return d;
}

/* ---------------- 80-bit IEEE extended (AIFF sample rate) ------------- */

static double readExtended(const unsigned char *p)
{
  int expon = ((p[0] & 0x7F) << 8) | p[1];
  uint64_t mant = getUInt(p + 2, 8, YES);
  double f;
  if (expon == 0 && mant == 0)
    return 0;
  f = ldexp((double)mant, expon - 16383 - 63);
  return (p[0] & 0x80) ? -f : f;
}

static void writeExtended(unsigned char *p, double v)
{
  int expon;
  double fr;
  uint64_t mant;
  memset(p, 0, 10);
  if (v <= 0)
    return;
  fr = frexp(v, &expon);         /* v = fr * 2^expon, 0.5 <= fr < 1 */
  expon += 16382;
  mant = (uint64_t)ldexp(fr, 64);
  p[0] = (expon >> 8) & 0x7F;
  p[1] = expon & 0xFF;
  putUInt(p + 2, mant, 8, YES);
}

/* ---------------- readers --------------------------------------------- */

#define FAIL(msg) do { if (error) *error = (msg); return NO; } while (0)

static BOOL readAU(NSData *file, NSMutableData **samples, int *channels,
                   double *rate, int *format, NSString **info,
                   NSString **error)
{
  const unsigned char *b = [file bytes];
  unsigned long len = [file length];
  uint32_t off, size, enc, sr, ch;
  int fmt;
  long frames;

  if (len < 24)
    FAIL(@"File too short for a .snd header");
  off = getUInt(b + 4, 4, YES);
  size = getUInt(b + 8, 4, YES);
  enc = getUInt(b + 12, 4, YES);
  sr = getUInt(b + 16, 4, YES);
  ch = getUInt(b + 20, 4, YES);
  if (off < 24 || off > len)
    FAIL(@"Bad data offset in .snd header");
  switch (enc)
    {
    case 1: fmt = RSFormatMulaw8; break;
    case 2: fmt = RSFormatLinear8; break;
    case 3: fmt = RSFormatLinear16; break;
    case 4: fmt = RSFormatLinear24; break;
    case 5: fmt = RSFormatLinear32; break;
    case 6: fmt = RSFormatFloat32; break;
    case 7: fmt = RSFormatFloat64; break;
    case 27: fmt = RSFormatAlaw8; break;
    default:
      FAIL(([NSString stringWithFormat:
               @"Unsupported .snd data format %u (compressed or DSP data)", enc]));
    }
  if (ch < 1 || ch > 16 || sr == 0)
    FAIL(@"Bad channel count or sampling rate in .snd header");
  if (size == 0xFFFFFFFF || off + (unsigned long)size > len)
    size = len - off;
  frames = size / (RSFormatBytes(fmt) * ch);
  *samples = decodeBlock(b + off, frames, ch, fmt, YES, NO);
  *channels = ch;
  *rate = sr;
  *format = fmt;
  if (info)
    {
      NSString *s = nil;
      if (off > 24)
        {
          NSData *d = [file subdataWithRange: NSMakeRange(24, off - 24)];
          const char *c = [d bytes];
          size_t n = strnlen(c, [d length]);
          s = [[[NSString alloc] initWithBytes: c length: n
                                      encoding: NSISOLatin1StringEncoding]
                autorelease];
        }
      *info = s ? s : @"";
    }
  return YES;
}

static BOOL readWAV(NSData *file, NSMutableData **samples, int *channels,
                    double *rate, int *format, NSString **info,
                    NSString **error)
{
  const unsigned char *b = [file bytes];
  unsigned long len = [file length], pos = 12;
  int tag = -1, ch = 0, bits = 0, fmt = -1;
  unsigned long sr = 0, dataOff = 0, dataLen = 0;
  BOOL haveFmt = NO;

  while (pos + 8 <= len)
    {
      unsigned long csize = getUInt(b + pos + 4, 4, NO);
      const unsigned char *c = b + pos + 8;
      if (memcmp(b + pos, "fmt ", 4) == 0 && csize >= 16 && pos + 8 + 16 <= len)
        {
          tag = getUInt(c, 2, NO);
          ch = getUInt(c + 2, 2, NO);
          sr = getUInt(c + 4, 4, NO);
          bits = getUInt(c + 14, 2, NO);
          if (tag == 0xFFFE && csize >= 40 && pos + 8 + 26 <= len)
            tag = getUInt(c + 24, 2, NO);   /* sub-format GUID */
          haveFmt = YES;
        }
      else if (memcmp(b + pos, "data", 4) == 0)
        {
          dataOff = pos + 8;
          dataLen = csize;
          if (dataOff + dataLen > len || dataLen == 0xFFFFFFFF)
            dataLen = len - dataOff;
          break;
        }
      pos += 8 + csize + (csize & 1);
    }
  if (!haveFmt || dataOff == 0)
    FAIL(@"WAVE file lacks a fmt or data chunk");
  if (tag == 1)
    {
      if (bits <= 8) fmt = RSFormatLinear8;
      else if (bits <= 16) fmt = RSFormatLinear16;
      else if (bits <= 24) fmt = RSFormatLinear24;
      else if (bits <= 32) fmt = RSFormatLinear32;
    }
  else if (tag == 3)
    fmt = bits == 64 ? RSFormatFloat64 : RSFormatFloat32;
  else if (tag == 6)
    fmt = RSFormatAlaw8;
  else if (tag == 7)
    fmt = RSFormatMulaw8;
  if (fmt < 0)
    FAIL(([NSString stringWithFormat:
             @"Unsupported WAVE encoding (tag %d, %d bits)", tag, bits]));
  if (ch < 1 || ch > 16 || sr == 0)
    FAIL(@"Bad channel count or sampling rate in WAVE file");
  *samples = decodeBlock(b + dataOff, dataLen / (RSFormatBytes(fmt) * ch),
                         ch, fmt, NO, YES);
  *channels = ch;
  *rate = sr;
  *format = fmt;
  if (info)
    *info = @"";
  return YES;
}

static BOOL readAIFF(NSData *file, NSMutableData **samples, int *channels,
                     double *rate, int *format, NSString **info,
                     NSString **error)
{
  const unsigned char *b = [file bytes];
  unsigned long len = [file length], pos = 12;
  BOOL aifc = memcmp(b + 8, "AIFC", 4) == 0, little = NO, haveComm = NO;
  int ch = 0, bits = 0, fmt = -1;
  unsigned long frames = 0, dataOff = 0;
  double sr = 0;

  while (pos + 8 <= len)
    {
      unsigned long csize = getUInt(b + pos + 4, 4, YES);
      const unsigned char *c = b + pos + 8;
      if (memcmp(b + pos, "COMM", 4) == 0 && pos + 8 + 18 <= len)
        {
          ch = getUInt(c, 2, YES);
          frames = getUInt(c + 2, 4, YES);
          bits = getUInt(c + 6, 2, YES);
          sr = readExtended(c + 8);
          if (bits <= 8) fmt = RSFormatLinear8;
          else if (bits <= 16) fmt = RSFormatLinear16;
          else if (bits <= 24) fmt = RSFormatLinear24;
          else fmt = RSFormatLinear32;
          if (aifc && csize >= 22 && pos + 8 + 22 <= len)
            {
              const unsigned char *t = c + 18;
              if (!memcmp(t, "NONE", 4) || !memcmp(t, "twos", 4))
                ;
              else if (!memcmp(t, "sowt", 4))
                little = YES;
              else if (!memcmp(t, "fl32", 4) || !memcmp(t, "FL32", 4))
                fmt = RSFormatFloat32;
              else if (!memcmp(t, "fl64", 4) || !memcmp(t, "FL64", 4))
                fmt = RSFormatFloat64;
              else if (!memcmp(t, "ulaw", 4) || !memcmp(t, "ULAW", 4))
                fmt = RSFormatMulaw8;
              else if (!memcmp(t, "alaw", 4) || !memcmp(t, "ALAW", 4))
                fmt = RSFormatAlaw8;
              else
                FAIL(([NSString stringWithFormat:
                         @"Unsupported AIFC compression '%.4s'", t]));
            }
          haveComm = YES;
        }
      else if (memcmp(b + pos, "SSND", 4) == 0 && pos + 16 <= len)
        dataOff = pos + 16 + getUInt(c, 4, YES);
      pos += 8 + csize + (csize & 1);
    }
  if (!haveComm || dataOff == 0 || dataOff > len)
    FAIL(@"AIFF file lacks a COMM or SSND chunk");
  if (ch < 1 || ch > 16 || sr <= 0)
    FAIL(@"Bad channel count or sampling rate in AIFF file");
  if (dataOff + frames * RSFormatBytes(fmt) * ch > len)
    frames = (len - dataOff) / (RSFormatBytes(fmt) * ch);
  *samples = decodeBlock(b + dataOff, frames, ch, fmt, !little, NO);
  *channels = ch;
  *rate = sr;
  *format = fmt;
  if (info)
    *info = @"";
  return YES;
}

BOOL RSReadSoundFile(NSString *path, NSMutableData **samples, int *channels,
                     double *rate, int *format, NSString **info,
                     NSString **error)
{
  NSData *file = [NSData dataWithContentsOfFile: path];
  const unsigned char *b;

  if (file == nil)
    FAIL(@"Cannot read file");
  if ([file length] < 12)
    FAIL(@"File too short to be a sound");
  b = [file bytes];
  if (memcmp(b, ".snd", 4) == 0)
    return readAU(file, samples, channels, rate, format, info, error);
  if (memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WAVE", 4) == 0)
    return readWAV(file, samples, channels, rate, format, info, error);
  if (memcmp(b, "FORM", 4) == 0
      && (memcmp(b + 8, "AIFF", 4) == 0 || memcmp(b + 8, "AIFC", 4) == 0))
    return readAIFF(file, samples, channels, rate, format, info, error);
  FAIL(@"Unrecognized sound file format");
}

/* ---------------- writers --------------------------------------------- */

static NSData *makeAU(const float *s, long frames, int ch, double rate,
                      int fmt, NSString *info)
{
  static const int enc[RSFormatCount] = { 1, 2, 3, 4, 5, 6, 7, 27 };
  NSData *body = encodeBlock(s, frames, ch, fmt, YES, NO);
  NSData *istr = [info dataUsingEncoding: NSISOLatin1StringEncoding
                    allowLossyConversion: YES];
  unsigned long ilen = [istr length] + 1;
  NSMutableData *d;
  unsigned char h[24];

  if (ilen < 4)
    ilen = 4;
  ilen = (ilen + 3) & ~3UL;
  memcpy(h, ".snd", 4);
  putUInt(h + 4, 24 + ilen, 4, YES);
  putUInt(h + 8, [body length], 4, YES);
  putUInt(h + 12, enc[fmt], 4, YES);
  putUInt(h + 16, (uint32_t)lrint(rate), 4, YES);
  putUInt(h + 20, ch, 4, YES);
  d = [NSMutableData dataWithBytes: h length: 24];
  [d appendData: istr];
  [d increaseLengthBy: ilen - [istr length]];
  [d appendData: body];
  return d;
}

static NSData *makeWAV(const float *s, long frames, int ch, double rate,
                       int fmt)
{
  NSData *body = encodeBlock(s, frames, ch, fmt, NO, YES);
  int bps = RSFormatBytes(fmt), tag;
  BOOL ext = (fmt != RSFormatLinear8 && fmt != RSFormatLinear16
              && fmt != RSFormatMulaw8 && fmt != RSFormatAlaw8) || ch > 2;
  unsigned long fmtLen = ext ? 40 : 16;
  unsigned char h[68];
  NSMutableData *d;
  unsigned long blen = [body length];

  if (fmt == RSFormatFloat32 || fmt == RSFormatFloat64)
    tag = 3;
  else if (fmt == RSFormatMulaw8)
    tag = 7;
  else if (fmt == RSFormatAlaw8)
    tag = 6;
  else
    tag = 1;
  memset(h, 0, sizeof(h));
  memcpy(h, "RIFF", 4);
  putUInt(h + 4, 4 + 8 + fmtLen + 8 + blen + (blen & 1), 4, NO);
  memcpy(h + 8, "WAVEfmt ", 8);
  putUInt(h + 16, fmtLen, 4, NO);
  putUInt(h + 20, ext ? 0xFFFE : tag, 2, NO);
  putUInt(h + 22, ch, 2, NO);
  putUInt(h + 24, (uint32_t)lrint(rate), 4, NO);
  putUInt(h + 28, (uint32_t)lrint(rate) * bps * ch, 4, NO);
  putUInt(h + 32, bps * ch, 2, NO);
  putUInt(h + 34, bps * 8, 2, NO);
  if (ext)
    {
      static const unsigned char guidTail[14] =
        { 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x80, 0x00,
          0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71 };
      putUInt(h + 36, 22, 2, NO);
      putUInt(h + 38, bps * 8, 2, NO);
      putUInt(h + 40, 0, 4, NO);
      putUInt(h + 44, tag, 2, NO);
      memcpy(h + 46, guidTail, 14);
    }
  d = [NSMutableData dataWithBytes: h length: 20 + fmtLen];
  [d appendBytes: "data" length: 4];
  putUInt(h, blen, 4, NO);
  [d appendBytes: h length: 4];
  [d appendData: body];
  if (blen & 1)
    [d increaseLengthBy: 1];
  return d;
}

static NSData *makeAIFF(const float *s, long frames, int ch, double rate,
                        int fmt)
{
  NSData *body = encodeBlock(s, frames, ch, fmt, YES, NO);
  unsigned long blen = [body length];
  unsigned char h[54];
  NSMutableData *d;

  memcpy(h, "FORM", 4);
  putUInt(h + 4, 4 + 26 + 16 + blen + (blen & 1), 4, YES);
  memcpy(h + 8, "AIFFCOMM", 8);
  putUInt(h + 16, 18, 4, YES);
  putUInt(h + 20, ch, 2, YES);
  putUInt(h + 22, frames, 4, YES);
  putUInt(h + 26, RSFormatBytes(fmt) * 8, 2, YES);
  writeExtended(h + 28, rate);
  memcpy(h + 38, "SSND", 4);
  putUInt(h + 42, 8 + blen, 4, YES);
  putUInt(h + 46, 0, 4, YES);
  putUInt(h + 50, 0, 4, YES);
  d = [NSMutableData dataWithBytes: h length: 54];
  [d appendData: body];
  if (blen & 1)
    [d increaseLengthBy: 1];
  return d;
}

BOOL RSWriteSoundFile(NSString *path, const float *samples, long frames,
                      int channels, double rate, int fmt, NSString *info,
                      int *usedFormat, NSString **error)
{
  NSString *ext = [[path pathExtension] lowercaseString];
  NSData *d;

  if (fmt < 0 || fmt >= RSFormatCount)
    fmt = RSFormatLinear16;
  if ([ext isEqual: @"wav"])
    d = makeWAV(samples, frames, channels, rate, fmt);
  else if ([ext hasPrefix: @"aif"])
    {
      if (fmt != RSFormatLinear8 && fmt != RSFormatLinear16
          && fmt != RSFormatLinear24 && fmt != RSFormatLinear32)
        fmt = RSFormatLinear16;
      d = makeAIFF(samples, frames, channels, rate, fmt);
    }
  else
    d = makeAU(samples, frames, channels, rate, fmt, info ? info : @"");
  if (usedFormat)
    *usedFormat = fmt;
  if (![d writeToFile: path atomically: YES])
    FAIL(@"Cannot write file");
  return YES;
}
