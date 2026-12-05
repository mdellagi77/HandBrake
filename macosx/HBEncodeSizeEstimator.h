/*  HBEncodeSizeEstimator.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Foundation/Foundation.h>

@class HBJob;

NS_ASSUME_NONNULL_BEGIN

typedef void (^HBEncodeSizeEstimatorCompletion)(unsigned long long bytes, NSError * _Nullable error);

/**
 *  Estimates the size of an encode by encoding a short sample with the
 *  job's current settings and extrapolating to the selected range duration.
 */
@interface HBEncodeSizeEstimator : NSObject

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithJob:(HBJob *)job NS_DESIGNATED_INITIALIZER;

- (void)estimateWithCompletionHandler:(HBEncodeSizeEstimatorCompletion)handler;
- (void)cancel;

@end

NS_ASSUME_NONNULL_END
