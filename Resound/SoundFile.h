/* SoundFile - readers/writers for NeXT/Sun .snd/.au, RIFF WAVE and AIFF/AIFC.
 * Samples are handled in memory as interleaved 32-bit floats in [-1, 1].
 */
#import <Foundation/Foundation.h>

typedef enum {
  RSFormatMulaw8 = 0,
  RSFormatLinear8,
  RSFormatLinear16,
  RSFormatLinear24,
  RSFormatLinear32,
  RSFormatFloat32,
  RSFormatFloat64,
  RSFormatAlaw8,
  RSFormatCount
} RSDataFormat;

NSString *RSFormatName(int fmt);
NSArray *RSFormatNames(void);
int RSFormatBytes(int fmt);

/* On success returns YES and fills the out parameters (samples autoreleased). */
BOOL RSReadSoundFile(NSString *path, NSMutableData **samples, int *channels,
                     double *rate, int *format, NSString **info,
                     NSString **error);

/* File type chosen from the extension (.snd/.au, .wav, .aif/.aiff).
 * If the container cannot hold fmt, *usedFormat receives the substitute. */
BOOL RSWriteSoundFile(NSString *path, const float *samples, long frames,
                      int channels, double rate, int fmt, NSString *info,
                      int *usedFormat, NSString **error);

NSArray *RSSoundFileExtensions(void);
