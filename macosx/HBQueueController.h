/* HBQueueController.h

   This file is part of the HandBrake source code.
   Homepage: <http://handbrake.fr/>.
   It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class HBAppDelegate;
@class HBController;
@class HBQueue;

@interface HBQueueController : NSWindowController <NSToolbarDelegate, NSWindowDelegate>

- (instancetype)initWithQueue:(HBQueue *)queue;

@property (nonatomic, weak, readonly) HBQueue *queue;

@property (nonatomic, weak, nullable) HBAppDelegate *delegate;

/// Window to attach queue alerts to when the queue is embedded in the main window.
@property (nonatomic, weak, nullable) NSWindow *presentationWindow;

/// Returns the queue content controller after loading the queue window.
- (NSViewController *)queueViewController;

/// Prepares the queue content for embedding in the main window.
- (void)prepareForEmbedding;

- (IBAction)toggleStartCancel:(id)sender;
- (IBAction)togglePauseResume:(id)sender;
- (IBAction)toggleDetails:(id)sender;
- (IBAction)toggleQuickLook:(id)sender;

- (IBAction)resetAll:(id)sender;
- (IBAction)resetFailed:(id)sender;
- (IBAction)removeAll:(id)sender;
- (IBAction)removeCompleted:(id)sender;

@end

NS_ASSUME_NONNULL_END

