/*  HBFramePreviewProvider.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

@class HBJob;
@class HBPreviewGenerator;

NS_ASSUME_NONNULL_BEGIN

/**
 *  Provides frame accurate previews from the source file.
 *
 *  Uses AVFoundation when possible, and falls back to the scan preview
 *  images for sources AVFoundation cannot open (DVD, Blu-ray, MKV, ...).
 */
@interface HBFramePreviewProvider : NSObject

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithJob:(HBJob *)job previewGenerator:(nullable HBPreviewGenerator *)previewGenerator NS_DESIGNATED_INITIALIZER;

- (void)requestCGImageAtFrame:(NSInteger)frame exact:(BOOL)exact completion:(void (^)(CGImageRef _Nullable image))completion;
- (void)requestThumbnailsAtFrames:(NSArray<NSNumber *> *)frames completion:(void (^)(NSArray<NSImage *> *images))completion;
- (void)invalidate;

@end

NS_ASSUME_NONNULL_END
