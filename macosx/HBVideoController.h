/*  HBVideoController.h $

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

@class HBVideo;
@class HBJob;
@class HBPreviewGenerator;

NS_ASSUME_NONNULL_BEGIN

@interface HBVideoController : NSViewController

@property (nonatomic, readwrite, weak, nullable) HBVideo *video;
@property (nonatomic, readwrite, weak, nullable) HBJob *job;
@property (nonatomic, readwrite, weak, nullable) HBPreviewGenerator *generator;

/**
 *  Suspends size estimation while an encode is running.
 */
@property (nonatomic) BOOL estimatingSuspended;

/**
 *  Re-schedules a size estimate after a setting changed.
 */
- (void)scheduleSizeEstimate;
- (void)cancelSizeEstimate;

@end

NS_ASSUME_NONNULL_END
