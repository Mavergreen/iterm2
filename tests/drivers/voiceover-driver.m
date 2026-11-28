// spec: candidates/README.md -- VoiceOver on 10.9 reads the terminal and the tab bar as it did in 3.0.15: 10.9's
//       VoiceOver asks through the attribute API (accessibilityAttributeNames, accessibilityAttributeValue:),
//       which 3.0.15's views answer and 3.2.9's answer through Recaulk's bridge to their 10.10 properties
//       (patch 0024). Every attribute 3.0.15 offered (tests/fixtures/voiceover-3.0.15.tsv) is offered still.
// usage: with ITERM_VOICEOVER_RECORD=<file>, writes the rows to <file> instead of comparing (records the fixture)
#import "driver.h"
#import <AppKit/AppKit.h>
#include <unistd.h>
#import "iTermTabBarControlView.h"
#import "PTYTextView.h"
#import "VT100Screen.h"
#import "VT100Terminal.h"
#import "iTermApplication.h"
#import "iTermApplicationDelegate.h"
#import "iTermColorMap.h"

static NSString *const DriverText = @"VoiceOver reads this line";

static void AddRows(NSMutableArray *rows, NSString *cls, id view) {
    for (NSString *name in [view accessibilityAttributeNames]) {
        [rows addObject:[NSString stringWithFormat:@"%@\tattribute\t%@", cls, name]];
    }
    for (NSString *name in [view accessibilityParameterizedAttributeNames]) {
        [rows addObject:[NSString stringWithFormat:@"%@\tparameterized\t%@", cls, name]];
    }
}

static id Parameterized(id element, NSString *attribute, id parameter) {
    @try {
        return [element accessibilityAttributeValue:attribute forParameter:parameter];
    } @catch (NSException *exception) {
        printf("  %s: %s\n", attribute.UTF8String, exception.reason.UTF8String);
        return nil;
    }
}

// The attribute API throws for an attribute a view does not answer; VoiceOver then reads nothing.
static id Attribute(id element, NSString *attribute) {
    @try {
        return [element accessibilityAttributeValue:attribute];
    } @catch (NSException *exception) {
        printf("  %s: %s\n", attribute.UTF8String, exception.reason.UTF8String);
        return nil;
    }
}

DRIVER_MAIN({
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(60);
    // platform: the text view asks for +[iTermApplication sharedApplication], which must be the app's own class
    [iTermApplication sharedApplication];
    if (!NSApp) {
        printf("skip: voiceover: no window server\n");
        return 77;
    }
#if ITERM_DRIVER_UPSTREAM >= 30200
    // As the app does in applicationWillFinishLaunching:, before any window (patch 0024)
    iTermBridgeAccessibility();
#endif
    NSMutableArray *rows = [NSMutableArray array];

    VT100Terminal *terminal = [[[VT100Terminal alloc] init] autorelease];
    VT100Screen *screen = [[[VT100Screen alloc] initWithTerminal:terminal] autorelease];
    [screen destructivelySetScreenWidth:80 height:25];
    [screen appendStringAtCursor:DriverText];
    PTYTextView *textView = [[[PTYTextView alloc] initWithFrame:NSMakeRect(0, 0, 640, 400)
                                                       colorMap:[[[iTermColorMap alloc] init] autorelease]] autorelease];
    textView.dataSource = screen;
    AddRows(rows, @"PTYTextView", textView);
    id value = Attribute(textView, NSAccessibilityValueAttribute);
    DRIVER_EXPECT([value isKindOfClass:[NSString class]] && [value rangeOfString:DriverText].location != NSNotFound,
                  "voiceover: the terminal's AXValue is its text");
    // A listed attribute is read only if it answers with the type VoiceOver expects: a number of characters,
    // ranges as NSValue, and the text of a range
    id count = Attribute(textView, NSAccessibilityNumberOfCharactersAttribute);
    DRIVER_EXPECT([count isKindOfClass:[NSNumber class]] && [count unsignedIntegerValue] >= DriverText.length,
                  "voiceover: the terminal's AXNumberOfCharacters counts its text");
    DRIVER_EXPECT([Attribute(textView, NSAccessibilitySelectedTextRangeAttribute) isKindOfClass:[NSValue class]]
                  && [Attribute(textView, NSAccessibilityVisibleCharacterRangeAttribute) isKindOfClass:[NSValue class]],
                  "voiceover: the terminal's selected and visible ranges are ranges");
    id head = Parameterized(textView, NSAccessibilityStringForRangeParameterizedAttribute,
                            [NSValue valueWithRange:NSMakeRange(0, 5)]);
    DRIVER_EXPECT([head isKindOfClass:[NSString class]] && [head isEqualToString:@"Voice"],
                  "voiceover: the terminal's AXStringForRange reads its text");

    NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 200)
                                                    styleMask:NSTitledWindowMask
                                                      backing:NSBackingStoreBuffered
                                                        defer:YES] autorelease];
    NSTabView *tabView = [[[NSTabView alloc] initWithFrame:NSMakeRect(0, 0, 600, 170)] autorelease];
    PSMTabBarControl *bar = [[[iTermTabBarControlView alloc] initWithFrame:NSMakeRect(0, 170, 600, 24)] autorelease];
    bar.tabView = tabView;
    tabView.delegate = (id<NSTabViewDelegate>)bar;
    [window.contentView addSubview:tabView];
    [window.contentView addSubview:bar];
    for (NSString *label in @[ @"one", @"two", @"three" ]) {
        NSTabViewItem *item = [[[NSTabViewItem alloc] initWithIdentifier:label] autorelease];
        item.label = label;
        [tabView addTabViewItem:item];
    }
    DRIVER_EXPECT([bar isKindOfClass:NSClassFromString(@"iTermTabBarControlView")],
                  "voiceover: the tab bar is the class iTerm2's windows make (iTermTabBarControlView)");
    AddRows(rows, @"PSMTabBarControl", bar);
    NSArray *children = Attribute(bar, NSAccessibilityChildrenAttribute);
    NSUInteger titled = 0;
    // 3.0.15 names a tab by AXTitle; 3.2.9, as upstream does on every macOS, by AXDescription, which
    // VoiceOver speaks the same way (the maintainer's call, 2026-11-27)
    for (id child in children) {
        if ([Attribute(child, NSAccessibilityTitleAttribute) length] || [Attribute(child, NSAccessibilityDescriptionAttribute) length]) {
            titled++;
        }
    }
    NSString *tabs = [NSString stringWithFormat:@"voiceover: the tab bar's AXChildren include its three tabs, each named by its AXTitle or AXDescription (%lu of %lu named)",
                      (unsigned long)titled, (unsigned long)children.count];
    DRIVER_EXPECT(titled >= 3, tabs.UTF8String);
    // A VoiceOver user switches tabs with AXPress, as in 3.0.15, and hears the selected one as the bar's value
    NSUInteger pressable = 0;
    for (id child in children) {
        @try {
            if ([[child accessibilityActionNames] containsObject:NSAccessibilityPressAction]) {
                pressable++;
            }
        } @catch (NSException *exception) {
            printf("  actions: %s\n", exception.reason.UTF8String);
        }
    }
    DRIVER_EXPECT(children.count >= 3 && pressable >= 3, "voiceover: each tab offers AXPress");
    id selected = Attribute(bar, NSAccessibilityValueAttribute);
    DRIVER_EXPECT(selected != nil && [children containsObject:selected], "voiceover: the tab bar's AXValue is one of its tabs");

    [rows sortUsingSelector:@selector(compare:)];
    const char *record = getenv("ITERM_VOICEOVER_RECORD");
    if (record) {
        NSString *out = [[rows componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
        DRIVER_EXPECT([out writeToFile:@(record) atomically:YES encoding:NSUTF8StringEncoding error:NULL],
                      "voiceover: the attribute rows are recorded");
    } else {
        NSString *fixture = [NSString stringWithContentsOfFile:@ITERM_DRIVER_FIXTURE encoding:NSUTF8StringEncoding error:NULL];
        DRIVER_EXPECT(fixture != nil, "voiceover: 3.0.15's attribute rows are readable");
        for (NSString *row in [fixture componentsSeparatedByString:@"\n"]) {
            if (row.length && ![rows containsObject:row]) {
                printf("  missing: %s\n", row.UTF8String);
                DRIVER_EXPECT(NO, "voiceover: every attribute 3.0.15 offered is offered");
            }
        }
    }
})
