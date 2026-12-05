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

- (void)drawBarInside:(NSRect)rect flipped:(BOOL)flipped
{
    CGFloat trackHeight = 6;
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
    if (fraction <= 0)
    {
        return;
    }

    CGFloat fillWidth = MAX(trackHeight, trackRect.size.width * fraction);
    NSRect fillRect = NSMakeRect(trackRect.origin.x, trackRect.origin.y, fillWidth, trackRect.size.height);
    NSBezierPath *fillPath = [NSBezierPath bezierPathWithRoundedRect:fillRect
                                                             xRadius:trackHeight / 2
                                                             yRadius:trackHeight / 2];

    NSColor *fillColor;
    if (@available(macOS 10.14, *))
    {
        fillColor = NSColor.controlAccentColor;
    }
    else
    {
        fillColor = NSColor.systemBlueColor;
    }

    [fillColor setFill];
    [fillPath fill];
}

- (void)drawKnob:(NSRect)knobRect
{
    CGFloat size = 18;
    double fraction = [self fraction];

    NSRect rect = NSMakeRect(NSMidX(knobRect) - size / 2,
                             NSMidY(knobRect) - size / 2,
                             size,
                             size);

    NSBezierPath *shadow = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(rect, 0, -1.5)];
    [[NSColor.blackColor colorWithAlphaComponent:0.24] setFill];
    [shadow fill];

    NSBezierPath *knob = [NSBezierPath bezierPathWithOvalInRect:rect];

    if (self.isDragging)
    {
        [HBQualityColorForFraction(fraction) setFill];
        [knob fill];
        [[NSColor colorWithWhite:0.0 alpha:0.55] setStroke];
        [knob setLineWidth:2];
        [knob stroke];
    }
    else
    {
        [NSColor.whiteColor setFill];
        [knob fill];

        NSColor *ringColor = self.hovered ? [NSColor colorWithWhite:0.45 alpha:0.95]
                                         : [NSColor colorWithWhite:0.58 alpha:0.75];
        [ringColor setStroke];
        [knob setLineWidth:2];
        [knob stroke];
    }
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

    [controlView setNeedsDisplay:YES];
    return result;
}

- (void)stopTracking:(NSPoint)lastPoint at:(NSPoint)currentPoint inView:(NSView *)controlView mouseIsUp:(BOOL)flag
{
    self.dragging = NO;
    [super stopTracking:lastPoint at:currentPoint inView:controlView mouseIsUp:flag];
    [controlView setNeedsDisplay:YES];
}

@end

@implementation HBModernSlider

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self)
    {
        self.wantsLayer = YES;
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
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
