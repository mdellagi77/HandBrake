/*  HBVideoController.m $

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBVideoController.h"
#import "HBPreferencesKeys.h"

@import HandBrakeKit;

static void *HBVideoControllerContext = &HBVideoControllerContext;

@interface HBVideoController ()

@property (nonatomic, strong) NSPopUpButton *encoderPopUp;
@property (nonatomic, strong) NSSlider *qualitySlider;
@property (nonatomic, strong) NSTextField *qualityValueLabel;

@end

@implementation HBVideoController

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        // Observe the x264 slider granularity, to update the slider when the pref is changed.
        [[NSUserDefaultsController sharedUserDefaultsController] addObserver:self
                                                                  forKeyPath:@"values.HBx264CqSliderFractional"
                                                                     options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionInitial
                                                                     context:HBVideoControllerContext];

        // Observe the video properties to update the UI.
        [self addObserver:self forKeyPath:@"video.encoder" options:NSKeyValueObservingOptionInitial context:HBVideoControllerContext];
        [self addObserver:self forKeyPath:@"video.quality" options:NSKeyValueObservingOptionInitial context:HBVideoControllerContext];
    }

    return self;
}

- (void)loadView
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 640, 90)];
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSTextField *encoderLabel = [NSTextField labelWithString:NSLocalizedString(@"Video Encoder:", @"Video -> Encoder label")];
    [encoderLabel setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.encoderPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.encoderPopUp.controlSize = NSControlSizeSmall;
    [self.encoderPopUp setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSTextField *qualityLabel = [NSTextField labelWithString:NSLocalizedString(@"Quality:", @"Video -> Quality label")];
    [qualityLabel setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.qualitySlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.qualitySlider.controlSize = NSControlSizeSmall;
    self.qualitySlider.continuous = YES;
    [self.qualitySlider setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.qualitySlider.accessibilityLabel = NSLocalizedString(@"Quality", @"Video -> Quality slider");

    self.qualityValueLabel = [NSTextField labelWithString:@""];
    self.qualityValueLabel.controlSize = NSControlSizeSmall;
    [self.qualityValueLabel setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *encoderRow = [NSStackView stackViewWithViews:@[encoderLabel, self.encoderPopUp]];
    encoderRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    encoderRow.alignment = NSLayoutAttributeCenterY;
    encoderRow.spacing = 8;

    NSStackView *qualityRow = [NSStackView stackViewWithViews:@[qualityLabel, self.qualitySlider, self.qualityValueLabel]];
    qualityRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    qualityRow.alignment = NSLayoutAttributeCenterY;
    qualityRow.spacing = 8;

    NSStackView *stack = [NSStackView stackViewWithViews:@[encoderRow, qualityRow]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    [view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:view.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:view.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:view.topAnchor constant:20],
        [encoderRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [qualityRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.encoderPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:240],
        [self.qualitySlider.widthAnchor constraintGreaterThanOrEqualToConstant:240],
        [self.qualityValueLabel.widthAnchor constraintGreaterThanOrEqualToConstant:70],
    ]];

    [self.encoderPopUp bind:NSContentBinding
                   toObject:self
                withKeyPath:@"video.encoders"
                    options:nil];

    [self.encoderPopUp bind:NSSelectedValueBinding
                   toObject:self
                withKeyPath:@"video.encoder"
                    options:@{NSValueTransformerBindingOption: [HBVideoEncoderTransformer new]}];

    [self.qualitySlider bind:NSEnabledBinding
                    toObject:self
                 withKeyPath:@"video.isConstantQualitySupported"
                     options:nil];

    self.view = view;

    [self setupQualitySlider];
    [self updateQualityValueLabel];
}

- (void)setVideo:(HBVideo *)video
{
    _video = video;

    if (video && video.isConstantQualitySupported)
    {
        video.qualityType = HBVideoQualityTypeConstantQuality;
    }

    [self setupQualitySlider];
    [self updateQualityValueLabel];
}

#pragma mark - KVO

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context == HBVideoControllerContext)
    {
        if ([keyPath isEqualToString:@"video.encoder"])
        {
            if (self.video.isConstantQualitySupported)
            {
                self.video.qualityType = HBVideoQualityTypeConstantQuality;
            }
            [self setupQualitySlider];
            [self updateQualityValueLabel];
        }
        else if ([keyPath isEqualToString:@"video.quality"])
        {
            [self updateQualityValueLabel];
        }
        else if ([keyPath isEqualToString:@"values.HBx264CqSliderFractional"])
        {
            [self setupQualitySlider];
        }
    }
    else
    {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

#pragma mark - Interface setup

/*
 * Use this method to setup the quality slider for cq/rf values depending on
 * the video encoder selected.
 */
- (void)setupQualitySlider
{
    if (self.video == nil)
    {
        return;
    }

    int direction = 1;
    float minValue = 0, maxValue = 0, granularity = 0;
    [self.video qualityLimitsForEncoder:self.video.encoder low:&minValue high:&maxValue granularity:&granularity direction:&direction];

    if (maxValue <= minValue)
    {
        minValue = 0;
        maxValue = 1;
        granularity = 1;
    }

    if (granularity < 1.0f)
    {
        // Encoders that allow fractional CQ values often have a low granularity
        // which makes the slider hard to use, so use a value from preferences.
        granularity = 1.0f / [NSUserDefaults.standardUserDefaults integerForKey:HBCqSliderFractional];
    }

    self.qualitySlider.minValue = minValue;
    self.qualitySlider.maxValue = maxValue;

    // Replace the slider transformer with a new one,
    // configured with the new max/min/direction values.
    [self.qualitySlider unbind:NSValueBinding];
    HBQualityTransformer *transformer = [[HBQualityTransformer alloc] initWithReversedDirection:(direction != 0)
                                                                                          min:minValue
                                                                                          max:maxValue
                                                                                  granularity:granularity];
    [self.qualitySlider bind:NSValueBinding
                    toObject:self
                 withKeyPath:@"video.quality"
                     options:@{NSValueTransformerBindingOption: transformer}];

    NSMutableString *tooltip = [[NSMutableString alloc] init];
    [tooltip appendString:NSLocalizedString(@"Constant Quality varies bitrate to ensure visual quality remains relatively consistent throughout the video.\n\nAdjust the quality slider to the right to increase quality or to the left to decrease quality, in small increments of plus or minus 1-2.", "Video -> Quality slider tooltip")];

    if (minValue != maxValue)
    {
        int defaultValue = self.video.defaultQualityValue;
        [tooltip appendString:@"\n\n"];
        [tooltip appendFormat:NSLocalizedString(@"Recommended values are %d-%d. Higher quality settings may produce extremely large files.", "Video -> Quality slider tooltip"),
         defaultValue - 2, defaultValue + 10];
    }

    self.qualitySlider.toolTip = [tooltip copy];
}

- (void)updateQualityValueLabel
{
    if (self.video)
    {
        self.qualityValueLabel.stringValue = [NSString stringWithFormat:@"%@ %.2f", self.video.constantQualityLabel, self.video.quality];
        self.qualitySlider.accessibilityValueDescription = self.qualityValueLabel.stringValue;
    }
    else
    {
        self.qualityValueLabel.stringValue = @"";
        self.qualitySlider.accessibilityValueDescription = @"";
    }
}

@end
