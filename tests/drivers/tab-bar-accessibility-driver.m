// spec: candidates/README.md -- the tab bar comes up on 10.9 and answers accessibility as a tab group: making
//       it (iTermTabBarControlView, the class iTerm2's windows make) sends 10.10 accessibility setters (Recaulk
//       provides them on 10.9), and its children and tabs are arrays with no nil in them, since a tab's 10.10
//       accessibility element can be absent (patch 0022).
#import "driver.h"
#import <AppKit/AppKit.h>
#include <unistd.h>
#import "iTermTabBarControlView.h"

// platform: the 10.9 SDK has no NSAccessibilityTabGroup protocol (10.10), which declares it
@interface PSMTabBarControl (DriverAccessibility)
- (NSArray *)accessibilityTabs;
@end

DRIVER_MAIN({
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(60);
    [NSApplication sharedApplication];
    if (!NSApp) {
        printf("skip: tab bar: no window server\n");
        return 77;
    }
    PSMTabBarControl *bar = nil;
    @try {
        NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 200)
                                                        styleMask:NSTitledWindowMask
                                                          backing:NSBackingStoreBuffered
                                                            defer:YES] autorelease];
        NSTabView *tabView = [[[NSTabView alloc] initWithFrame:NSMakeRect(0, 0, 600, 170)] autorelease];
        bar = [[[iTermTabBarControlView alloc] initWithFrame:NSMakeRect(0, 170, 600, 24)] autorelease];
        bar.tabView = tabView;
        tabView.delegate = (id<NSTabViewDelegate>)bar;
        [window.contentView addSubview:tabView];
        [window.contentView addSubview:bar];
        for (NSString *label in @[ @"one", @"two", @"three" ]) {
            NSTabViewItem *item = [[[NSTabViewItem alloc] initWithIdentifier:label] autorelease];
            item.label = label;
            [tabView addTabViewItem:item];
        }
    } @catch (NSException *exception) {
        printf("  %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String);
        bar = nil;
    }
    DRIVER_EXPECT(bar != nil, "tab bar: made with three tabs, no exception");
    DRIVER_EXPECT([bar isKindOfClass:NSClassFromString(@"iTermTabBarControlView")],
                  "tab bar: it is the class iTerm2's windows make (iTermTabBarControlView)");
    NSArray *children = nil, *tabs = nil;
    @try {
        children = [bar accessibilityChildren];
        tabs = [bar accessibilityTabs];
    } @catch (NSException *exception) {
        printf("  %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String);
    }
    DRIVER_EXPECT(bar && [children isKindOfClass:[NSArray class]] && ![children containsObject:[NSNull null]],
                  "tab bar: its accessibility children are an array with no nil");
    DRIVER_EXPECT(bar && [tabs isKindOfClass:[NSArray class]] && ![tabs containsObject:[NSNull null]],
                  "tab bar: its accessibility tabs are an array with no nil");
    DRIVER_EXPECT(bar && [[bar accessibilityRole] isEqualToString:NSAccessibilityTabGroupRole],
                  "tab bar: it is a tab group");
})
