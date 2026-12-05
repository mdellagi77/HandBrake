/*  HBModernSlider.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <math.h>
#import "HBModernSlider.h"

NSColor *HBQualityColorForFraction(double fraction)
{
    fraction = MAX(0, MIN(1, fraction));

    NSColor *low = [NSColor colorWithCalibratedRed:1.0 green:0.42 blue:0.42 alpha:1.0];
    NSColor *mid = [NSColor colorWithCalibratedRed:1.0 green:0.82 blue:0.38 alpha:1.0];
    NSColor *high = [NSColor colorWithCalibratedRed:0.16 green:0.76 blue:0.70 alpha:1.0];

    if (fraction < 0.5)
    {
        return [low blendedColorWithFraction:(fraction / 0.5) ofColor:mid];
    }

    return [mid blendedColorWithFraction:((fraction - 0.5) / 0.5) ofColor:high];
}

@implementation HBModernSliderCell

- (void)setHovered:(BOOL)hovered
{
    if (_hovered != hovered)
    {
        _hovered = hovered;
        [self.controlView setNeedsDisplay:YES];
    }
}

- (void)setDragging:(BOOL)dragging
{
    if (_dragging != dragging)
    {
        _dragging = dragging;
        [self.controlView setNeedsDisplay:YES];
    }
}

- (CGFloat)knobThickness
{
    return 28;
}

- (double)fraction
{
    double minValue = self.minValue;
    double maxValue = self.maxValue;
    if (maxValue <= minValue)
    {
        return 0;
    }
    return MAX(0, MIN(1, (self.doubleValue - minValue) / (maxValue - minValue)));
}

- (NSGradient *)qualityGradient
{
    NSColor *low = [HBQualityColorForFraction(0) colorWithAlphaComponent:1.0];
    NSColor *mid = [HBQualityColorForFraction(0.5) colorWithAlphaComponent:1.0];
    NSColor *high = [HBQualityColorForFraction(1) colorWithAlphaComponent:1.0];
    return [[NSGradient alloc] initWithColors:@[low, mid, high]];
}

- (void)drawBarInside:(NSRect)rect flipped:(BOOL)flipped
{
    CGFloat trackHeight = 8;
    NSRect trackRect = NSMakeRect(rect.origin.x,
                                  NSMidY(rect) - trackHeight / 2,
                                  rect.size.width,
                                  trackHeight);
    NSBezierPath *track = [NSBezierPath bezierPathWithRoundedRect:trackRect
                                                          xRadius:trackHeight / 2
                                                          yRadius:trackHeight / 2];

    [[NSColor colorWithWhite:0.5 alpha:0.18] setFill];
    [track fill];

    double fraction = [self fraction];

    // Draw a muted version of the full gradient on the unselected track.
    NSGradient *gradient = [self qualityGradient];
    NSGradient *mutedGradient = [[NSGradient alloc] initWithColors:@[
        [HBQualityColorForFraction(0) colorWithAlphaComponent:0.20],
        [HBQualityColorForFraction(0.5) colorWithAlphaComponent:0.20],
        [HBQualityColorForFraction(1) colorWithAlphaComponent:0.20]
    ]];
    [mutedGradient drawInRect:trackRect angle:0];

    if (fraction > 0)
    {
        CGFloat fillWidth = trackRect.size.width * fraction;
        NSRect fillRect = NSMakeRect(trackRect.origin.x, trackRect.origin.y, MAX(trackHeight, fillWidth), trackRect.size.height);
        NSBezierPath *fillPath = [NSBezierPath bezierPathWithRoundedRect:fillRect
                                                                 xRadius:trackHeight / 2
                                                                 yRadius:trackHeight / 2];

        [NSGraphicsContext saveGraphicsState];
        [fillPath addClip];
        [gradient drawInRect:trackRect angle:0];
        [NSGraphicsContext restoreGraphicsState];
    }
}

- (void)drawKnob:(NSRect)knobRect
{
    CGFloat size = 18;
    if (self.isDragging)
    {
        size = 22;
    }
    else if (self.hovered)
    {
        size = 20;
    }

    double fraction = [self fraction];
    NSColor *qualityColor = HBQualityColorForFraction(fraction);

    NSRect rect = NSMakeRect(NSMidX(knobRect) - size / 2,
                             NSMidY(knobRect) - size / 2,
                             size,
                             size);

    // Soft coloured halo while interacting.
    if (self.hovered || self.isDragging)
    {
        NSRect halo = NSInsetRect(rect, -5, -5);
        NSBezierPath *haloPath = [NSBezierPath bezierPathWithOvalInRect:halo];
        [[qualityColor colorWithAlphaComponent:0.20] setFill];
        [haloPath fill];
    }

    NSBezierPath *shadow = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(rect, 0, -1.5)];
    [[NSColor.blackColor colorWithAlphaComponent:0.26] setFill];
    [shadow fill];

    NSBezierPath *knob = [NSBezierPath bezierPathWithOvalInRect:rect];
    [NSColor.whiteColor setFill];
    [knob fill];

    [qualityColor setStroke];
    [knob setLineWidth:3];
    [knob stroke];
}

#pragma mark - Tracking

- (BOOL)startTrackingAt:(NSPoint)startPoint inView:(NSView *)controlView
{
    self.dragging = YES;
    return [super startTrackingAt:startPoint inView:controlView];
}

- (BOOL)continueTracking:(NSPoint)lastPoint at:(NSPoint)currentPoint inView:(NSView *)controlView
{
    double oldValue = self.doubleValue;
    BOOL result = [super continueTracking:lastPoint at:currentPoint inView:controlView];
    double newValue = self.doubleValue;

    if (llround(oldValue) != llround(newValue))
    {
        [[NSHapticFeedbackManager defaultPerformer] performFeedbackPattern:NSHapticFeedbackPatternLevelChange
                                                          performanceTime:NSHapticFeedbackPerformanceTimeNow];
    }

    return result;
}

- (void)stopTracking:(NSPoint)lastPoint at:(NSPoint)currentPoint inView:(NSView *)controlView mouseIsUp:(BOOL)flag
{
    self.dragging = NO;
    [super stopTracking:lastPoint at:currentPoint inView:controlView mouseIsUp:flag];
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

- (void)updateTrackingAreas
{
    [super updateTrackingAreas];

    for (NSTrackingArea *area in self.trackingAreas)
    {
        if (area.owner == self)
        {
            [self removeTrackingArea:area];
        }
    }

    NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
                                                          owner:self
                                                       userInfo:nil];
    [self addTrackingArea:area];
}

- (void)mouseEntered:(NSEvent *)event
{
    if ([self.cell isKindOfClass:HBModernSliderCell.class])
    {
        ((HBModernSliderCell *)self.cell).hovered = YES;
    }
    [super mouseEntered:event];
}

- (void)mouseExited:(NSEvent *)event
{
    if ([self.cell isKindOfClass:HBModernSliderCell.class])
    {
        ((HBModernSliderCell *)self.cell).hovered = NO;
    }
    [super mouseExited:event];
}

@end
