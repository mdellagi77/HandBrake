/*  HBTimelineView.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <math.h>
#import "HBTimelineView.h"

static NSColor *HBTimelineAccentColor(void)
{
    if (@available(macOS 10.14, *))
    {
        return NSColor.controlAccentColor;
    }
    return NSColor.systemBlueColor;
}

typedef NS_ENUM(NSInteger, HBTimelineDragMode) {
    HBTimelineDragModeNone,
    HBTimelineDragModePlayhead,
    HBTimelineDragModeStart,
    HBTimelineDragModeStop,
};

@interface HBTimelineView ()

@property (nonatomic) HBTimelineDragMode dragMode;

@end

@implementation HBTimelineView

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self)
    {
        [self setUp];
    }
    return self;
}

- (nullable instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self)
    {
        [self setUp];
    }
    return self;
}

- (void)setUp
{
    self.wantsLayer = YES;
    self.layer.cornerRadius = 10;
    _maxFrame = 1;
    _startFrame = 0;
    _stopFrame = 1;
    _playheadFrame = 0;
    _framesPerSecond = 30;
    _enabled = YES;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (BOOL)becomeFirstResponder
{
    self.needsDisplay = YES;
    return YES;
}

- (BOOL)resignFirstResponder
{
    self.needsDisplay = YES;
    return YES;
}

#pragma mark - Properties

- (void)setMaxFrame:(NSInteger)maxFrame
{
    _maxFrame = MAX(1, maxFrame);
    [self clampValues];
}

- (void)setStartFrame:(NSInteger)startFrame
{
    _startFrame = startFrame;
    [self clampValues];
}

- (void)setStopFrame:(NSInteger)stopFrame
{
    _stopFrame = stopFrame;
    [self clampValues];
}

- (void)setPlayheadFrame:(NSInteger)playheadFrame
{
    _playheadFrame = playheadFrame;
    [self clampValues];
}

- (void)setThumbnails:(NSArray<NSImage *> *)thumbnails
{
    _thumbnails = [thumbnails copy];
    self.needsDisplay = YES;
}

- (void)setChapterFrames:(NSArray<NSNumber *> *)chapterFrames
{
    _chapterFrames = [chapterFrames copy];
    self.needsDisplay = YES;
}

- (void)clampValues
{
    _startFrame = MAX(0, MIN(_startFrame, _maxFrame));
    _stopFrame = MAX(0, MIN(_stopFrame, _maxFrame));

    if (_stopFrame < _startFrame)
    {
        _stopFrame = _startFrame;
    }

    _playheadFrame = MAX(0, MIN(_playheadFrame, _maxFrame));
    self.needsDisplay = YES;
}

#pragma mark - Geometry

- (NSRect)filmstripRect
{
    CGFloat height = self.thumbnails.count > 0 ? 42 : 0;
    if (height == 0)
    {
        return NSZeroRect;
    }
    return NSMakeRect(10, NSHeight(self.bounds) - height - 8, NSWidth(self.bounds) - 20, height);
}

- (NSRect)trackRect
{
    return NSMakeRect(10, 16, NSWidth(self.bounds) - 20, 5);
}

- (CGFloat)xForFrame:(NSInteger)frame
{
    if (self.maxFrame <= 0)
    {
        return NSMinX(self.trackRect);
    }
    double fraction = MAX(0, MIN(1, frame / (double)self.maxFrame));
    return NSMinX(self.trackRect) + fraction * NSWidth(self.trackRect);
}

- (NSInteger)frameForX:(CGFloat)x
{
    CGFloat width = NSWidth(self.trackRect);
    if (width <= 0)
    {
        return 0;
    }
    double fraction = (x - NSMinX(self.trackRect)) / width;
    fraction = MAX(0, MIN(1, fraction));
    return (NSInteger)llround(fraction * self.maxFrame);
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirtyRect
{
    [super drawRect:dirtyRect];

    NSRect track = self.trackRect;
    NSRect filmstrip = self.filmstripRect;

    if (!NSIsEmptyRect(filmstrip))
    {
        [self drawFilmstripInRect:filmstrip];
    }

    CGFloat startX = [self xForFrame:self.startFrame];
    CGFloat stopX = [self xForFrame:self.stopFrame];

    // Track background
    NSBezierPath *trackPath = [NSBezierPath bezierPathWithRoundedRect:track xRadius:track.size.height / 2 yRadius:track.size.height / 2];
    [NSColor.quaternaryLabelColor setFill];
    [trackPath fill];

    // Selected range
    NSRect selectedRect = NSMakeRect(startX, NSMinY(track), MAX(1, stopX - startX), NSHeight(track));
    NSBezierPath *selectedPath = [NSBezierPath bezierPathWithRoundedRect:selectedRect
                                                                 xRadius:track.size.height / 2
                                                                 yRadius:track.size.height / 2];
    [HBTimelineAccentColor() setFill];
    [selectedPath fill];

    // Chapter ticks
    for (NSNumber *chapter in self.chapterFrames)
    {
        CGFloat x = [self xForFrame:chapter.integerValue];
        NSBezierPath *tick = [NSBezierPath bezierPath];
        [tick moveToPoint:NSMakePoint(x, NSMinY(track) - 3)];
        [tick lineToPoint:NSMakePoint(x, NSMaxY(track) + 3)];
        tick.lineWidth = 1;
        [[NSColor.secondaryLabelColor colorWithAlphaComponent:0.35] setStroke];
        [tick stroke];
    }

    // Handles
    [self drawHandleAtX:startX];
    [self drawHandleAtX:stopX];

    // Playhead
    CGFloat playheadX = [self xForFrame:self.playheadFrame];
    NSBezierPath *playhead = [NSBezierPath bezierPath];
    CGFloat playheadTop = NSIsEmptyRect(filmstrip) ? NSMaxY(track) + 10 : NSMaxY(filmstrip) - 2;
    [playhead moveToPoint:NSMakePoint(playheadX, NSMinY(track) - 10)];
    [playhead lineToPoint:NSMakePoint(playheadX, playheadTop)];
    playhead.lineWidth = 2;
    [HBTimelineAccentColor() setStroke];
    [playhead stroke];

    NSBezierPath *playheadKnob = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(playheadX - 4, NSMinY(track) - 13, 8, 8)];
    [HBTimelineAccentColor() setFill];
    [playheadKnob fill];

}

- (void)drawFilmstripInRect:(NSRect)rect
{
    NSBezierPath *clip = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:8 yRadius:8];
    [NSGraphicsContext saveGraphicsState];
    [clip addClip];

    [[NSColor colorWithWhite:0.08 alpha:1] setFill];
    NSRectFill(rect);

    NSUInteger count = self.thumbnails.count;
    if (count > 0)
    {
        CGFloat slotWidth = rect.size.width / count;
        for (NSUInteger i = 0; i < count; i++)
        {
            NSImage *image = self.thumbnails[i];
            NSRect slot = NSMakeRect(NSMinX(rect) + i * slotWidth, NSMinY(rect), slotWidth, rect.size.height);
            [image drawInRect:slot fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        }
    }

    CGFloat startX = [self xForFrame:self.startFrame];
    CGFloat stopX = [self xForFrame:self.stopFrame];
    CGFloat minX = NSMinX(rect);
    CGFloat maxX = NSMaxX(rect);

    [[NSColor colorWithWhite:0 alpha:0.55] setFill];
    if (startX > minX)
    {
        NSRectFill(NSMakeRect(minX, NSMinY(rect), startX - minX, rect.size.height));
    }
    if (stopX < maxX)
    {
        NSRectFill(NSMakeRect(stopX, NSMinY(rect), maxX - stopX, rect.size.height));
    }

    NSBezierPath *rangeOutline = [NSBezierPath bezierPathWithRect:NSMakeRect(startX, NSMinY(rect), MAX(1, stopX - startX), rect.size.height)];
    rangeOutline.lineWidth = 2;
    [HBTimelineAccentColor() setStroke];
    [rangeOutline stroke];

    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawHandleAtX:(CGFloat)x
{
    NSRect center = NSMakeRect(x - 7, NSMidY(self.trackRect) - 7, 14, 14);
    NSBezierPath *knob = [NSBezierPath bezierPathWithOvalInRect:center];
    [NSColor.whiteColor setFill];
    [knob fill];
    [HBTimelineAccentColor() setStroke];
    [knob setLineWidth:2];
    [knob stroke];
}

#pragma mark - Mouse

- (void)mouseDown:(NSEvent *)event
{
    if (!self.enabled)
    {
        return;
    }

    [self.window makeFirstResponder:self];

    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    CGFloat startX = [self xForFrame:self.startFrame];
    CGFloat stopX = [self xForFrame:self.stopFrame];
    CGFloat maxY = NSIsEmptyRect(self.filmstripRect) ? NSMaxY(self.trackRect) + 14 : NSMaxY(self.filmstripRect);

    if (fabs(point.x - startX) <= 10 && point.y >= NSMinY(self.trackRect) - 14 && point.y <= maxY)
    {
        self.dragMode = HBTimelineDragModeStart;
    }
    else if (fabs(point.x - stopX) <= 10 && point.y >= NSMinY(self.trackRect) - 14 && point.y <= maxY)
    {
        self.dragMode = HBTimelineDragModeStop;
    }
    else
    {
        self.dragMode = HBTimelineDragModePlayhead;
    }

    [self updateDragForPoint:point];
}

- (void)mouseDragged:(NSEvent *)event
{
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    [self updateDragForPoint:point];
}

- (void)mouseUp:(NSEvent *)event
{
    self.dragMode = HBTimelineDragModeNone;
    [self.delegate timelineViewDidFinishScrubbing:self];
}

- (void)updateDragForPoint:(NSPoint)point
{
    NSInteger frame = [self frameForX:point.x];

    if (self.dragMode == HBTimelineDragModeStart)
    {
        self.startFrame = MIN(frame, self.stopFrame);
        [self.delegate timelineViewDidChangeRange:self];
    }
    else if (self.dragMode == HBTimelineDragModeStop)
    {
        self.stopFrame = MAX(frame, self.startFrame);
        [self.delegate timelineViewDidChangeRange:self];
    }
    else if (self.dragMode == HBTimelineDragModePlayhead)
    {
        [self updatePlayheadForPoint:point];
    }
}

- (void)updatePlayheadForPoint:(NSPoint)point
{
    self.playheadFrame = [self frameForX:point.x];
    [self.delegate timelineView:self didChangePlayheadToFrame:self.playheadFrame];
}

#pragma mark - Keyboard

- (void)keyDown:(NSEvent *)event
{
    if (!self.enabled)
    {
        [super keyDown:event];
        return;
    }

    NSInteger step = 1;
    if (event.modifierFlags & NSEventModifierFlagShift)
    {
        step = MAX(1, (NSInteger)llround(self.framesPerSecond));
    }

    NSInteger frame = self.playheadFrame;
    switch (event.keyCode)
    {
        case 123: // left
            frame -= step;
            break;
        case 124: // right
            frame += step;
            break;
        case 115: // home
            frame = 0;
            break;
        case 119: // end
            frame = self.maxFrame;
            break;
        default:
            [super keyDown:event];
            return;
    }

    self.playheadFrame = frame;
    [self.delegate timelineView:self didChangePlayheadToFrame:self.playheadFrame];
    [self.delegate timelineViewDidFinishScrubbing:self];
}

#pragma mark - Accessibility

- (BOOL)isAccessibilityElement
{
    return YES;
}

- (NSString *)accessibilityLabel
{
    return NSLocalizedString(@"Video range", @"Timeline -> accessibility label");
}

- (NSString *)accessibilityValue
{
    return [NSString stringWithFormat:NSLocalizedString(@"Frame %ld of %ld", @"Timeline -> accessibility value"),
            (long)self.playheadFrame, (long)self.maxFrame];
}

- (id)accessibilityMinValue
{
    return @0;
}

- (id)accessibilityMaxValue
{
    return @(self.maxFrame);
}

- (BOOL)accessibilityPerformIncrement
{
    self.playheadFrame = MIN(self.maxFrame, self.playheadFrame + 1);
    [self.delegate timelineView:self didChangePlayheadToFrame:self.playheadFrame];
    [self.delegate timelineViewDidFinishScrubbing:self];
    return YES;
}

- (BOOL)accessibilityPerformDecrement
{
    self.playheadFrame = MAX(0, self.playheadFrame - 1);
    [self.delegate timelineView:self didChangePlayheadToFrame:self.playheadFrame];
    [self.delegate timelineViewDidFinishScrubbing:self];
    return YES;
}

@end
