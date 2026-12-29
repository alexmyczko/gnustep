#import "SoundEngine.h"
#include <alsa/asoundlib.h>
#include <math.h>

NSString *RSEngineDidStopNotification = @"RSEngineDidStopNotification";

#define BLOCK 1024

@implementation SoundEngine

+ (SoundEngine *) sharedEngine
{
  static SoundEngine *e = nil;
  if (e == nil)
    e = [SoundEngine new];
  return e;
}

- (id) init
{
  if ((self = [super init]))
    {
      lock = [NSLock new];
      gainL = gainR = 1.0;
    }
  return self;
}

- (int) state { return state; }
- (long) position { return position; }
- (long) startFrame { return startFrame; }
- (float) peak { return peak; }
- (id) owner { return owner; }
- (BOOL) isPaused { return paused; }
- (NSString *) lastError { return lastError; }
- (int) recordChannels { return channels; }
- (double) recordRate { return rate; }

- (void) setGainLeft: (float)l right: (float)r
{
  gainL = l;
  gainR = r;
}

- (void) setError: (NSString *)s
{
  [lastError autorelease];
  lastError = [s copy];
}

- (void) clearError
{
  [self setError: nil];
}

- (void) stop
{
  stopRequested = YES;
}

- (void) detachOwner: (id)o
{
  if (owner == o)
    {
      stopRequested = YES;
      owner = nil;
    }
}

- (void) setPaused: (BOOL)flag
{
  paused = flag;
}

- (void) finishedOnMainThread: (id)unused
{
  state = RSEngineIdle;
  paused = NO;
  [[NSNotificationCenter defaultCenter]
    postNotificationName: RSEngineDidStopNotification object: self];
  owner = nil;
}

static snd_pcm_t *openPCM(snd_pcm_stream_t dir, int ch, unsigned rate,
                          NSString **err)
{
  snd_pcm_t *h = NULL;
  int r = snd_pcm_open(&h, "default", dir, 0);
  if (r < 0)
    {
      *err = [NSString stringWithFormat: @"Cannot open audio device: %s",
                       snd_strerror(r)];
      return NULL;
    }
  r = snd_pcm_set_params(h, SND_PCM_FORMAT_S16, SND_PCM_ACCESS_RW_INTERLEAVED,
                         ch, rate, 1, 100000);
  if (r < 0)
    {
      *err = [NSString stringWithFormat: @"Cannot configure audio device: %s",
                       snd_strerror(r)];
      snd_pcm_close(h);
      return NULL;
    }
  return h;
}

/* ---------------- playback -------------------------------------------- */

- (BOOL) playSamples: (const float *)s frames: (long)n channels: (int)ch
                rate: (double)r startFrame: (long)start owner: (id)o
{
  long i;
  int c, outCh = ch > 2 ? 2 : ch;    /* play the first two channels only */
  if (state != RSEngineIdle || n <= 0)
    return NO;
  free(playBuf);
  playBuf = malloc(sizeof(short) * n * outCh);
  if (playBuf == NULL)
    return NO;
  for (i = 0; i < n; i++)
    for (c = 0; c < outCh; c++)
      {
        float f = s[i * ch + c] * 32767.0f;
        playBuf[i * outCh + c] = f > 32767 ? 32767
          : (f < -32768 ? -32768 : (short)lrintf(f));
      }
  playFrames = n;
  channels = outCh;
  rate = (unsigned)lrint(r);
  owner = o;
  startFrame = start;
  position = 0;
  peak = 0;
  paused = NO;
  stopRequested = NO;
  state = RSEnginePlaying;
  [NSThread detachNewThreadSelector: @selector(playThread:)
                           toTarget: self withObject: nil];
  return YES;
}

- (void) playThread: (id)unused
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSString *err = nil;
  snd_pcm_t *h = openPCM(SND_PCM_STREAM_PLAYBACK, channels, rate, &err);
  long written = 0;

  if (h == NULL)
    [self setError: err];
  while (h && !stopRequested && written < playFrames)
    {
      long n, i;
      snd_pcm_sframes_t r, delay = 0;
      float pk = 0;

      if (paused)
        {
          /* drop what is queued and continue from what was heard */
          if (snd_pcm_delay(h, &delay) < 0)
            delay = 0;
          written -= delay;
          if (written < 0)
            written = 0;
          position = written;
          snd_pcm_drop(h);
          peak = 0;
          while (paused && !stopRequested)
            usleep(20000);
          snd_pcm_prepare(h);
          continue;
        }
      n = playFrames - written;
      if (n > BLOCK)
        n = BLOCK;
      for (i = 0; i < n * channels; i++)
        {
          float v = fabsf(playBuf[written * channels + i] / 32768.0f);
          if (v > pk)
            pk = v;
        }
      r = snd_pcm_writei(h, playBuf + written * channels, n);
      if (r < 0)
        {
          r = snd_pcm_recover(h, (int)r, 1);
          if (r < 0)
            {
              [self setError: [NSString stringWithFormat: @"Playback error: %s",
                                        snd_strerror((int)r)]];
              break;
            }
          continue;
        }
      written += r;
      peak = pk;
      if (snd_pcm_delay(h, &delay) < 0)
        delay = 0;
      position = written - delay < 0 ? 0 : written - delay;
    }
  if (h)
    {
      if (stopRequested)
        snd_pcm_drop(h);
      else
        {
          /* let the tail play out while still reporting the position.
           * Some ALSA plugins (pipewire) never report a delay of 0, so
           * also stop once the expected drain time has passed. */
          snd_pcm_sframes_t delay = 0;
          int waited = 0, limit;
          if (snd_pcm_delay(h, &delay) < 0)
            delay = 0;
          limit = (int)(delay * 100 / (long)rate) + 20;   /* 10 ms units */
          while (!stopRequested && waited++ < limit
                 && snd_pcm_delay(h, &delay) == 0 && delay > 0)
            {
              position = written - delay;
              usleep(10000);
            }
          snd_pcm_drop(h);
        }
      snd_pcm_close(h);
    }
  position = written;
  peak = 0;
  [self performSelectorOnMainThread: @selector(finishedOnMainThread:)
                         withObject: nil waitUntilDone: NO];
  [pool release];
}

/* ---------------- recording ------------------------------------------- */

- (BOOL) recordWithChannels: (int)ch rate: (double)r maxFrames: (long)max
{
  if (state != RSEngineIdle)
    return NO;
  [recData release];
  recData = [NSMutableData new];
  recMax = max;
  channels = ch;
  rate = (unsigned)lrint(r);
  owner = nil;
  startFrame = 0;
  position = 0;
  peak = 0;
  paused = NO;
  stopRequested = NO;
  state = RSEngineRecording;
  [NSThread detachNewThreadSelector: @selector(recordThread:)
                           toTarget: self withObject: nil];
  return YES;
}

- (void) recordThread: (id)unused
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSString *err = nil;
  snd_pcm_t *h = openPCM(SND_PCM_STREAM_CAPTURE, channels, rate, &err);
  short buf[BLOCK * 2];
  float fbuf[BLOCK * 2];

  if (h == NULL)
    [self setError: err];
  while (h && !stopRequested && (recMax <= 0 || position < recMax))
    {
      snd_pcm_sframes_t r = snd_pcm_readi(h, buf, BLOCK);
      long i, n;
      float pk = 0;
      if (r < 0)
        {
          r = snd_pcm_recover(h, (int)r, 1);
          if (r < 0)
            {
              [self setError: [NSString stringWithFormat: @"Recording error: %s",
                                        snd_strerror((int)r)]];
              break;
            }
          continue;
        }
      n = r;
      if (recMax > 0 && position + n > recMax)
        n = recMax - position;
      for (i = 0; i < n * channels; i++)
        {
          float g = (channels == 2 && (i & 1)) ? gainR : gainL;
          float v = buf[i] / 32768.0f * g;
          if (v > 1) v = 1;
          if (v < -1) v = -1;
          fbuf[i] = v;
          if (fabsf(v) > pk)
            pk = fabsf(v);
        }
      peak = pk;
      if (!paused)
        {
          [lock lock];
          [recData appendBytes: fbuf length: n * channels * sizeof(float)];
          [lock unlock];
          position += n;
        }
    }
  if (h)
    {
      snd_pcm_drop(h);
      snd_pcm_close(h);
    }
  peak = 0;
  [self performSelectorOnMainThread: @selector(finishedOnMainThread:)
                         withObject: nil waitUntilDone: NO];
  [pool release];
}

- (NSData *) takeRecordedSamples
{
  NSData *d;
  [lock lock];
  d = [recData autorelease];
  recData = nil;
  [lock unlock];
  return d;
}

@end
