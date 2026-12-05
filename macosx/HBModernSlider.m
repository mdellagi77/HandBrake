/*  HBModernSlider.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBModernSlider.h"

static NSColor *HBAccentColor(void)
{
    if (@available(macOS 10.14, *))
    {
        return NSColor.controlAccentColor;
    }
    return NSColor.systemBlueColor;
}

@implementation HBModernSliderCell

- (CGFloat)knobThickness
{
    return 20;
}

- (void)drawBarInside:(NSRect)rect flipped:(BOOL)flipped
{
    CGFloat trackHeight = 5;
    NSRect trackRect = NSMakeRect(rect.origin.x,
                                  NSMidY(rect) - trackHeight / 2,
                                  rect.size.width,
                                  trackHeight);

    NSBezierPath *track = [NSBezierPath bezierPathWithRoundedRect:trackRect xRadius:trackHeight / 2 yRadius:trackHeight / 2];
    [NSColor.quaternaryLabelColor setFill];
    [track fill];

    double minValue = self.minValue;
    double maxValue = self.maxValue;
    if (maxValue <= minValue)
    {
        return;
    }

    double fraction = (self.doubleValue - minValue) / (maxValue - minValue);
    fraction = MAX(0, MIN(1, fraction));

    if (fraction > 0)
    {
        NSRect fillRect = NSMakeRect(trackRect.origin.x,
                                     trackRect.origin.y,
                                     trackRect.size.width * fraction,
                                     trackRect.size.height);
        NSBezierPath *fill = [NSBezierPath bezierPathWithRoundedRect:fillRect
                                                             xRadius:trackHeight / 2
                                                             yRadius:trackHeight / 2];
        [HBAccentColor() setFill];
        [fill fill];
    }
}

- (void)drawKnob:(NSRect)knobRect
{
    CGFloat size = 16;
    NSRect rect = NSMakeRect(NSMidX(knobRect) - size / 2,
                             NSMidY(knobRect) - size / 2,
                             size,
                             size);

    NSBezierPath *shadow = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(rect, 0, -1)];
    [[NSColor.blackColor colorWithAlphaComponent:0.18] setFill];
    [shadow fill];

    NSBezierPath *knob = [NSBezierPath bezierPathWithOvalInRect:rect];
    [NSColor.whiteColor setFill];
    [knob fill];

    [HBAccentColor() setStroke];
    [knob setLineWidth:2];
    [knob stroke];
}

@end

@implementation HBModernSlider

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self)
    {
        self.cell = [[HBModernSliderCell alloc] init];
    }
    return self;
}

@end
