/*  HBModernSlider.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Interpolates the quality colour: coral (low) -> gold (mid) -> teal (high).
NSColor *HBQualityColorForFraction(double fraction);

@interface HBModernSliderCell : NSSliderCell

@property (nonatomic) BOOL hovered;
@property (nonatomic, getter=isDragging) BOOL dragging;

@end

@interface HBModernSlider : NSSlider
@end

NS_ASSUME_NONNULL_END
