/*  HBCardView.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBCardView.h"

static NSColor *HBSeparatorColor(void)
{
    if (@available(macOS 10.14, *))
    {
        return NSColor.separatorColor;
    }
    return [NSColor colorWithWhite:0.5 alpha:0.25];
}

@implementation HBCardView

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
    _cornerRadius = 12;
    _cardBackgroundColor = NSColor.controlBackgroundColor;
    _cardBorderColor = [HBSeparatorColor() colorWithAlphaComponent:0.55];
    _cardBorderWidth = 1;
    _showsShadow = YES;
    self.layer.masksToBounds = NO;
}

- (void)setCornerRadius:(CGFloat)cornerRadius
{
    _cornerRadius = cornerRadius;
    self.layer.cornerRadius = cornerRadius;
}

- (void)setCardBackgroundColor:(NSColor *)cardBackgroundColor
{
    _cardBackgroundColor = cardBackgroundColor;
    [self updateAppearance];
}

- (void)setCardBorderColor:(NSColor *)cardBorderColor
{
    _cardBorderColor = cardBorderColor;
    [self updateAppearance];
}

- (void)setCardBorderWidth:(CGFloat)cardBorderWidth
{
    _cardBorderWidth = cardBorderWidth;
    [self updateAppearance];
}

- (void)setShowsShadow:(BOOL)showsShadow
{
    _showsShadow = showsShadow;
    [self updateAppearance];
}

- (void)updateAppearance
{
    self.layer.cornerRadius = self.cornerRadius;
    self.layer.backgroundColor = self.cardBackgroundColor.CGColor;
    self.layer.borderColor = self.cardBorderColor.CGColor;
    self.layer.borderWidth = self.cardBorderWidth;
    self.layer.shadowColor = NSColor.blackColor.CGColor;
    self.layer.shadowOpacity = self.showsShadow ? 0.08 : 0;
    self.layer.shadowRadius = self.showsShadow ? 8 : 0;
    self.layer.shadowOffset = CGSizeMake(0, -2);
}

- (void)viewDidChangeEffectiveAppearance
{
    [super viewDidChangeEffectiveAppearance];
    [self updateAppearance];
}

- (void)layout
{
    [super layout];
    [self updateAppearance];
}

@end
