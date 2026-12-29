/* SoundEngine - ALSA playback and recording on a background thread.
 * The main thread polls -position / -peak (e.g. from a timer) and gets
 * RSEngineDidStopNotification when playback or recording ends.
 */
#import <Foundation/Foundation.h>

extern NSString *RSEngineDidStopNotification;

typedef enum { RSEngineIdle = 0, RSEnginePlaying, RSEngineRecording } RSEngineState;

@interface SoundEngine : NSObject
{
  NSLock *lock;
  volatile int state;
  volatile BOOL stopRequested;
  volatile BOOL paused;
  volatile long position;        /* frames played/recorded */
  volatile float peak;           /* last block peak, 0..1 */
  volatile float gainL, gainR;
  id owner;                      /* document being played (not retained) */
  long startFrame;               /* offset of the played region in owner */
  /* playback */
  short *playBuf;
  long playFrames;
  /* recording */
  NSMutableData *recData;
  long recMax;
  int channels;
  unsigned int rate;
  NSString *lastError;
}
+ (SoundEngine *) sharedEngine;

- (BOOL) playSamples: (const float *)s frames: (long)n channels: (int)ch
                rate: (double)r startFrame: (long)start owner: (id)o;
- (BOOL) recordWithChannels: (int)ch rate: (double)r maxFrames: (long)max;
- (void) stop;
/* forget the owner (document closing); playback is stopped as well */
- (void) detachOwner: (id)o;
- (void) setPaused: (BOOL)flag;
- (BOOL) isPaused;
- (int) state;
- (long) position;
- (long) startFrame;
- (float) peak;
- (id) owner;
- (void) setGainLeft: (float)l right: (float)r;
- (int) recordChannels;
- (double) recordRate;
/* float interleaved; valid after recording stopped */
- (NSData *) takeRecordedSamples;
- (NSString *) lastError;
- (void) clearError;
@end
