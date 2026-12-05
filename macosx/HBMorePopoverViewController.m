/*  HBMorePopoverViewController.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBMorePopoverViewController.h"
#import "HBJob.h"
#import "HBPicture.h"
#import "HBVideoFilters.h"

#include "handbrake/handbrake.h"

@interface HBMorePopoverViewController ()

@property (nonatomic, strong) NSButton *webOptimizedCheck;
@property (nonatomic, strong) NSButton *autoCropCheck;
@property (nonatomic, strong) NSPopUpButton *deinterlacePopUp;
@property (nonatomic, strong) NSPopUpButton *rotationPopUp;
@property (nonatomic, strong) NSButton *flipCheck;

@property (nonatomic) BOOL reloading;

@end

@implementation HBMorePopoverViewController

static NSTextField *HBMoreLabel(NSString *title, CGFloat size, NSFontWeight weight)
{
    NSTextField *label = [NSTextField labelWithString:title];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.controlSize = NSControlSizeSmall;
    [label setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

static NSPopUpButton *HBMorePopUp(void)
{
    NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    popUp.controlSize = NSControlSizeSmall;
    popUp.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    [popUp setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [popUp.widthAnchor constraintGreaterThanOrEqualToConstant:130].active = YES;
    return popUp;
}

static NSButton *HBMoreCheckBox(NSString *title, id target, SEL action)
{
    NSButton *button = [NSButton checkboxWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeSmall;
    button.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    return button;
}

- (void)setJob:(HBJob *)job
{
    _job = job;

    if (self.isViewLoaded)
    {
        [self reloadUI];
    }
}

- (void)loadView
{
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 420, 180)];
    root.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSStackView *stack = [[NSStackView alloc] init];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:stack];

    NSTextField *title = HBMoreLabel(NSLocalizedString(@"More", @"More popover title"), 13, NSFontWeightSemibold);

    self.webOptimizedCheck = HBMoreCheckBox(NSLocalizedString(@"Web Optimized", @"More popover web optimized checkbox"),
                                            self, @selector(webOptimizedChanged:));
    self.webOptimizedCheck.toolTip = NSLocalizedString(@"Move the movie index to the start of the file so it can begin playing before it is fully downloaded.",
                                                       @"More popover web optimized tooltip");

    self.autoCropCheck = HBMoreCheckBox(NSLocalizedString(@"Auto crop black bars", @"More popover automatic crop checkbox"),
                                        self, @selector(autoCropChanged:));
    self.autoCropCheck.toolTip = NSLocalizedString(@"Crop the black bars detected in the source. This changes the output dimensions.",
                                                   @"More popover automatic crop tooltip");

    self.deinterlacePopUp = HBMorePopUp();
    self.deinterlacePopUp.target = self;
    self.deinterlacePopUp.action = @selector(deinterlaceChanged:);
    [self.deinterlacePopUp addItemWithTitle:NSLocalizedString(@"Off", @"More popover deinterlace off")];
    self.deinterlacePopUp.lastItem.representedObject = @(0);
    [self.deinterlacePopUp addItemWithTitle:NSLocalizedString(@"Decomb", @"More popover deinterlace decomb")];
    self.deinterlacePopUp.lastItem.representedObject = @(HB_FILTER_DECOMB);
    [self.deinterlacePopUp addItemWithTitle:NSLocalizedString(@"Yadif", @"More popover deinterlace yadif")];
    self.deinterlacePopUp.lastItem.representedObject = @(HB_FILTER_YADIF);
    [self.deinterlacePopUp addItemWithTitle:NSLocalizedString(@"Bwdif", @"More popover deinterlace bwdif")];
    self.deinterlacePopUp.lastItem.representedObject = @(HB_FILTER_BWDIF);

    NSStackView *deinterlaceRow = [self rowWithTitle:NSLocalizedString(@"Deinterlace", @"More popover deinterlace label")
                                             control:self.deinterlacePopUp];

    self.rotationPopUp = HBMorePopUp();
    self.rotationPopUp.target = self;
    self.rotationPopUp.action = @selector(rotationChanged:);
    [self.rotationPopUp addItemWithTitle:@"0°"];
    self.rotationPopUp.lastItem.representedObject = @(0);
    [self.rotationPopUp addItemWithTitle:@"90°"];
    self.rotationPopUp.lastItem.representedObject = @(90);
    [self.rotationPopUp addItemWithTitle:@"180°"];
    self.rotationPopUp.lastItem.representedObject = @(180);
    [self.rotationPopUp addItemWithTitle:@"270°"];
    self.rotationPopUp.lastItem.representedObject = @(270);

    NSStackView *rotationRow = [self rowWithTitle:NSLocalizedString(@"Rotation", @"More popover rotation label")
                                          control:self.rotationPopUp];

    self.flipCheck = HBMoreCheckBox(NSLocalizedString(@"Flip horizontally", @"More popover flip checkbox"),
                                    self, @selector(flipChanged:));
    self.flipCheck.toolTip = NSLocalizedString(@"Mirror the picture horizontally.", @"More popover flip tooltip");

    [stack addArrangedSubview:title];
    [stack addArrangedSubview:self.webOptimizedCheck];
    [stack addArrangedSubview:self.autoCropCheck];
    [stack addArrangedSubview:deinterlaceRow];
    [stack addArrangedSubview:rotationRow];
    [stack addArrangedSubview:self.flipCheck];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [stack.topAnchor constraintEqualToAnchor:root.topAnchor constant:14],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-14],
        [deinterlaceRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [rotationRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
    ]];

    self.view = root;
    self.preferredContentSize = NSMakeSize(420, 180);

    [self reloadUI];
}

- (NSStackView *)rowWithTitle:(NSString *)title control:(NSView *)control
{
    NSTextField *label = HBMoreLabel(title, NSFont.smallSystemFontSize, NSFontWeightRegular);
    label.textColor = NSColor.secondaryLabelColor;
    [label.widthAnchor constraintEqualToConstant:74].active = YES;

    NSStackView *row = [NSStackView stackViewWithViews:@[label, control]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 8;
    [control setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    return row;
}

- (void)reloadUI
{
    if (self.job == nil)
    {
        return;
    }

    self.reloading = YES;

    BOOL mp4 = (self.job.container & HB_MUX_MASK_MP4) != 0;
    self.webOptimizedCheck.enabled = mp4;
    self.webOptimizedCheck.state = self.job.optimize ? NSControlStateValueOn : NSControlStateValueOff;

    self.autoCropCheck.state = self.job.picture.cropMode == HBPictureCropModeAutomatic ? NSControlStateValueOn : NSControlStateValueOff;
    self.flipCheck.state = self.job.picture.flip ? NSControlStateValueOn : NSControlStateValueOff;

    [self selectRepresentedObject:@(self.job.picture.angle) inPopUp:self.rotationPopUp];

    int deinterlace = 0;
    if ([self.job.filters containsFilterWithID:HB_FILTER_DECOMB])
    {
        deinterlace = HB_FILTER_DECOMB;
    }
    else if ([self.job.filters containsFilterWithID:HB_FILTER_YADIF])
    {
        deinterlace = HB_FILTER_YADIF;
    }
    else if ([self.job.filters containsFilterWithID:HB_FILTER_BWDIF])
    {
        deinterlace = HB_FILTER_BWDIF;
    }
    [self selectRepresentedObject:@(deinterlace) inPopUp:self.deinterlacePopUp];

    self.reloading = NO;
}

- (void)selectRepresentedObject:(NSNumber *)value inPopUp:(NSPopUpButton *)popUp
{
    for (NSMenuItem *item in popUp.itemArray)
    {
        if ([item.representedObject isEqual:value])
        {
            [popUp selectItem:item];
            return;
        }
    }

    if (popUp.numberOfItems > 0)
    {
        [popUp selectItemAtIndex:0];
    }
}

#pragma mark - Actions

- (IBAction)webOptimizedChanged:(id)sender
{
    if (self.job == nil || self.reloading)
    {
        return;
    }

    self.job.optimize = self.webOptimizedCheck.state == NSControlStateValueOn;

    if (self.onChange)
    {
        self.onChange();
    }
}

- (IBAction)autoCropChanged:(id)sender
{
    if (self.job == nil || self.reloading)
    {
        return;
    }

    self.job.picture.cropMode = self.autoCropCheck.state == NSControlStateValueOn ? HBPictureCropModeAutomatic : HBPictureCropModeNone;

    if (self.onChange)
    {
        self.onChange();
    }
}

- (IBAction)deinterlaceChanged:(id)sender
{
    if (self.job == nil || self.reloading)
    {
        return;
    }

    [self.job.filters removeFilterWithID:HB_FILTER_DECOMB];
    [self.job.filters removeFilterWithID:HB_FILTER_YADIF];
    [self.job.filters removeFilterWithID:HB_FILTER_BWDIF];

    int filterID = [self.deinterlacePopUp.selectedItem.representedObject intValue];
    if (filterID != 0)
    {
        [self.job.filters addFilterWithID:filterID];
        [self.job.filters addFilterWithID:HB_FILTER_COMB_DETECT];
    }
    else
    {
        [self.job.filters removeFilterWithID:HB_FILTER_COMB_DETECT];
    }

    if (self.onChange)
    {
        self.onChange();
    }
}

- (IBAction)rotationChanged:(id)sender
{
    if (self.job == nil || self.reloading)
    {
        return;
    }

    int angle = [self.rotationPopUp.selectedItem.representedObject intValue];
    if (angle != self.job.picture.angle)
    {
        self.job.picture.angle = angle;
    }

    if (self.onChange)
    {
        self.onChange();
    }
}

- (IBAction)flipChanged:(id)sender
{
    if (self.job == nil || self.reloading)
    {
        return;
    }

    self.job.picture.flip = self.flipCheck.state == NSControlStateValueOn;

    if (self.onChange)
    {
        self.onChange();
    }
}

@end
