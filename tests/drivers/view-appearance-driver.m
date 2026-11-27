// spec: candidates/README.md -- 10.9's NSViewController never sends viewDidLoad or viewWillAppear (10.10), so
//       the state 3.2.9 sets there is set on 10.9 another way (patch 0023): the tip card's shadow and manual
//       layout, the GPU choice disabled when there are no GPUs to choose between, and the "semantic history
//       disabled" tip shown exactly when Cmd-click opens URLs instead.
// platform: a view controller in a nib loads its own nib from the main bundle, which for a bare executable is
//           its directory; the driver makes the assembled app the main bundle, as it is when the app runs
#import "driver.h"
#import <AppKit/AppKit.h>
#include <unistd.h>
#include <objc/runtime.h>
#import "iTermAdvancedGPUSettingsViewController.h"
#import "iTermPreferences.h"
#import "PreferencePanel.h"

#import "driver-app.h"

static void ExpectDisabledTip(BOOL cmdClickOpensURLs) {
    [iTermPreferences setBool:cmdClickOpensURLs forKey:kPreferenceKeyCmdClickOpensURLs];
    PreferencePanel *panel = [[[PreferencePanel alloc] initWithWindowNibName:@"PreferencePanel"] autorelease];
    [panel window];
    id profiles = [panel valueForKey:@"_profilesViewController"];
    id advanced = [profiles valueForKey:@"_advancedViewController"];
    NSTextField *tip = [advanced valueForKey:@"_disabledTip"];
    NSString *name = [NSString stringWithFormat:@"semantic history tip: %s when Cmd-click %s URLs",
                      cmdClickOpensURLs ? "hidden" : "shown", cmdClickOpensURLs ? "opens" : "does not open"];
    DRIVER_EXPECT(tip != nil && tip.hidden == cmdClickOpensURLs, name.UTF8String);
}

DRIVER_MAIN({
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(120);
    [NSApplication sharedApplication];
    if (!NSApp) {
        printf("skip: view appearance: no window server\n");
        return 77;
    }
    DriverUseApp(@ITERM_DRIVER_APP, @"view-appearance");
    // Never the person's own Mavericks iTerm2: the support directory and preferences go by these
    DRIVER_EXPECT(![[[NSBundle mainBundle] infoDictionary][(id)kCFBundleNameKey] isEqual:@"Mavericks iTerm2"]
                  && ![[NSBundle mainBundle].bundleIdentifier isEqual:@"dev.mavergreen.iterm2.app"],
                  "view appearance: the app's name and bundle id are the driver's own, not the shipping app's");

    NSViewController *tipCard = [[[NSClassFromString(@"iTermTipCardViewController") alloc]
                                  initWithNibName:@"iTermTipCardViewController" bundle:DriverApp] autorelease];
    DRIVER_EXPECT(tipCard.view.shadow != nil, "tip card: its view has the card's shadow");
    NSView *container = [tipCard valueForKey:@"_container"];
    DRIVER_EXPECT(container != nil && !container.autoresizesSubviews, "tip card: its container is laid out by hand");

    iTermAdvancedGPUSettingsWindowController *gpu =
        [[[iTermAdvancedGPUSettingsWindowController alloc] initWithWindowNibName:@"iTermAdvancedGPUSettingsWindowController"] autorelease];
    [gpu window];
    DRIVER_EXPECT(gpu.viewController.preferIntegratedGPU != nil && !gpu.viewController.preferIntegratedGPU.enabled,
                  "GPU settings: no GPUs to choose between, so the integrated-GPU choice is disabled");

    ExpectDisabledTip(YES);
    ExpectDisabledTip(NO);
})
