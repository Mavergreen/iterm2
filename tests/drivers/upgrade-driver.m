// spec: BUILD.md "Updates" -- the first launch after an update from 3.0.15 migrates its settings forward.
//       Seeded with the settings 3.0.15 saved (tests/fixtures/upgrade-3.0.15, beside the driver), 3.2.9's
//       migration keeps both profiles, the key mapping, the hotkey window (now its profile's hotkey) and the
//       arrangement.
// platform: Foundation finds Application Support from the password database, not $HOME, so the driver uses a
//           directory and a domain named for itself (upgrade-Info.plist).
#import "driver.h"
#import "ITAddressBookMgr.h"
#import "ProfileModel.h"
#import "WindowArrangements.h"
#import "NSFileManager+iTerm.h"

static NSString *const kDomain = @"dev.mavergreen.iterm2.driver.upgrade";

static NSString *Fixture(NSString *name) {
    NSString *here = [[[NSBundle mainBundle] executablePath] stringByDeletingLastPathComponent];
    return [[here stringByAppendingPathComponent:@"upgrade-3.0.15"] stringByAppendingPathComponent:name];
}

static void Seed(NSString *dir, NSString *version) {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:dir error:nil];
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    [version writeToFile:[dir stringByAppendingPathComponent:@"version.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
    [[NSUserDefaults standardUserDefaults] setPersistentDomain:[NSDictionary dictionaryWithContentsOfFile:Fixture(@"preferences.plist")]
                                                       forName:kDomain];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

DRIVER_MAIN({
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(30);
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)[0]
                     stringByAppendingPathComponent:@"Mavericks iTerm2 Upgrade Driver"];
    if ([fm fileExistsAtPath:dir]) {
        printf("FAIL: upgrade: %s exists already; remove it and run again\n", dir.UTF8String);
        return 1;
    }
    DRIVER_EXPECT([[fm applicationSupportDirectory] isEqualToString:dir], "upgrade: its own support directory");
    DRIVER_EXPECT([[[NSBundle mainBundle] bundleIdentifier] isEqualToString:kDomain], "upgrade: its own preferences domain");
    NSString *oldVersion = [NSString stringWithContentsOfFile:Fixture(@"support/version.txt") encoding:NSUTF8StringEncoding error:nil];
    Seed(dir, oldVersion);

    [ITAddressBookMgr sharedInstance];  // loads the profiles and migrates the single hotkey into its profile
    Profile *a = [[ProfileModel sharedInstance] bookmarkWithGuid:@"UPGRADE-FIXTURE-A"];
    Profile *b = [[ProfileModel sharedInstance] bookmarkWithGuid:@"UPGRADE-FIXTURE-B"];
    DRIVER_EXPECT([a[KEY_NAME] isEqual:@"Upgrade Fixture A"] && [b[KEY_NAME] isEqual:@"Upgrade Fixture B"], "upgrade: both profiles survive");
    DRIVER_EXPECT([b[KEY_KEYBOARD_MAP][@"0x61-0x80000"][@"Text"] isEqual:@"upgrade fixture"], "upgrade: the key mapping survives");
    DRIVER_EXPECT([b[KEY_HAS_HOTKEY] boolValue] && [b[KEY_HOTKEY_KEY_CODE] intValue] == 50, "upgrade: the hotkey window is now its profile's hotkey");
    DRIVER_EXPECT([[WindowArrangements arrangementWithName:@"upgrade-fixture"] count] == 1, "upgrade: the arrangement survives, with its one window");

    [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:kDomain];
    [fm removeItemAtPath:dir error:nil];
})
