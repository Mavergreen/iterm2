// spec: README.md "Going back to 3.0.15" -- an upgrade is tested with settings the shipping baseline made. This driver, on the
//       3.0.15 table only, saves them through 3.0.15's own code into its own preferences domain and support
//       directory: two profiles (one with a key mapping, bound to the dedicated hotkey window of the single
//       hotkey 3.0.15 has), the hotkey itself, a window arrangement named upgrade-fixture, and version.txt. With
//       ITERM_DRIVER_FIXTURE_OUT it writes them there (preferences.plist, support/version.txt), which is how
//       tests/fixtures/upgrade-3.0.15 was made; it always checks they were saved, then removes them.
// platform: Foundation finds Application Support from the password database, not $HOME, so the driver uses a
//           directory and a domain named for itself (upgrade-fixture-Info.plist).
#import "driver.h"
#import "ITAddressBookMgr.h"
#import "ProfileModel.h"
#import "WindowArrangements.h"
#import "iTermPreferences.h"
#import "NSFileManager+iTerm.h"

static NSString *const kDomain = @"dev.mavergreen.iterm2.driver.upgrade-fixture";
static NSString *const kGuidA = @"UPGRADE-FIXTURE-A";
static NSString *const kGuidB = @"UPGRADE-FIXTURE-B";

DRIVER_MAIN({
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)[0]
                     stringByAppendingPathComponent:@"Mavericks iTerm2 Upgrade Fixture Driver"];
    if ([fm fileExistsAtPath:dir]) {
        printf("FAIL: upgrade-fixture: %s exists already; remove it and run again\n", dir.UTF8String);
        return 1;
    }
    DRIVER_EXPECT([[fm applicationSupportDirectory] isEqualToString:dir], "upgrade-fixture: its own support directory");
    DRIVER_EXPECT([[[NSBundle mainBundle] bundleIdentifier] isEqualToString:kDomain], "upgrade-fixture: its own preferences domain");
    [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:kDomain];

    NSDictionary *mapping = @{ @"0x61-0x80000": @{ @"Action": @12, @"Text": @"upgrade fixture" } };
    for (NSArray *p in @[ @[ kGuidA, @"Upgrade Fixture A", @{} ], @[ kGuidB, @"Upgrade Fixture B", mapping ] ]) {
        [[ProfileModel sharedInstance] addBookmark:@{ KEY_GUID: p[0], KEY_NAME: p[1], KEY_COMMAND_LINE: @"",
                                                      KEY_CUSTOM_COMMAND: @"No", KEY_KEYBOARD_MAP: p[2] }];
    }
    [[ProfileModel sharedInstance] flush];
    [iTermPreferences setBool:YES forKey:kPreferenceKeyHotkeyEnabled];
    [iTermPreferences setInt:50 forKey:kPreferenceKeyHotKeyCode];
    [iTermPreferences setInt:'`' forKey:kPreferenceKeyHotkeyCharacter];
    [iTermPreferences setInt:(int)NSAlternateKeyMask forKey:kPreferenceKeyHotkeyModifiers];
    [iTermPreferences setBool:YES forKey:kPreferenceKeyHotKeyTogglesWindow];
    [iTermPreferences setObject:kGuidB forKey:kPreferenceKeyHotkeyProfileGuid];
    [WindowArrangements setArrangement:@[ @{ @"Tabs": @[], @"Window Type": @0 } ] withName:@"upgrade-fixture"];
    [@"3.0.15.17" writeToFile:[fm versionNumberFilename] atomically:NO encoding:NSUTF8StringEncoding error:nil];
    [[NSUserDefaults standardUserDefaults] synchronize];

    NSDictionary *prefs = [[NSUserDefaults standardUserDefaults] persistentDomainForName:kDomain];
    NSArray *guids = [prefs[KEY_NEW_BOOKMARKS] valueForKey:KEY_GUID];
    DRIVER_EXPECT([guids containsObject:kGuidA] && [guids containsObject:kGuidB], "upgrade-fixture: both profiles are saved");
    DRIVER_EXPECT([prefs[@"Hotkey"] boolValue] && [prefs[@"HotKeyBookmark"] isEqual:kGuidB], "upgrade-fixture: the hotkey window's profile is saved");
    DRIVER_EXPECT([WindowArrangements hasWindowArrangement:@"upgrade-fixture"], "upgrade-fixture: the arrangement is saved");

    const char *out = getenv("ITERM_DRIVER_FIXTURE_OUT");
    if (out) {
        NSString *o = [NSString stringWithUTF8String:out];
        [fm createDirectoryAtPath:[o stringByAppendingPathComponent:@"support"] withIntermediateDirectories:YES attributes:nil error:nil];
        NSData *xml = [NSPropertyListSerialization dataWithPropertyList:prefs format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
        DRIVER_EXPECT([xml writeToFile:[o stringByAppendingPathComponent:@"preferences.plist"] atomically:NO], "upgrade-fixture: preferences written");
        DRIVER_EXPECT([fm copyItemAtPath:[fm versionNumberFilename] toPath:[o stringByAppendingPathComponent:@"support/version.txt"] error:nil],
                      "upgrade-fixture: version.txt written");
    }
    [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:kDomain];
    [fm removeItemAtPath:dir error:nil];
})
