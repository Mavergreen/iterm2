// spec: README.md "Going back to 3.0.15" -- a new version copies the settings before it migrates them. A copy
//       that fails stops the app with nothing changed. Seeded with the settings 3.0.15
//       saved (tests/fixtures/upgrade-3.0.15, beside the driver), the first launch of a new upstream copies the preferences and the
//       support directory to Backups/<old version> before 3.2.9 migrates them (patch 0026), and the profiles, key
//       mapping, hotkey window and arrangement survive the migration. A backup that cannot be written changes
//       nothing; one already made, or the same upstream, makes none.
// platform: Foundation finds Application Support from the password database, not $HOME, so the driver uses a
//           directory and a domain named for itself (upgrade-Info.plist).
#import "driver.h"
#import <objc/message.h>
#import "ITAddressBookMgr.h"
#import "ProfileModel.h"
#import "WindowArrangements.h"
#import "NSFileManager+iTerm.h"
#include <sys/stat.h>

static NSString *const kDomain = @"dev.mavergreen.iterm2.driver.upgrade";
typedef BOOL (*BackupFn)(id, SEL, NSString *, NSString *, NSString *, NSString **, NSError **);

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
    SEL sel = NSSelectorFromString(@"it_backUpBeforeUpgradeOfSupportDirectory:preferencesDomain:currentVersion:backupPath:error:");
    DRIVER_EXPECT([fm respondsToSelector:sel], "upgrade: the app backs up before an upgrade");
    if (![fm respondsToSelector:sel]) {
        [fm removeItemAtPath:dir error:nil];
        return 1;
    }
    BackupFn backup = (BackupFn)objc_msgSend;
    NSString *path = nil;
    NSError *error = nil;
    NSDictionary *fixture = [NSDictionary dictionaryWithContentsOfFile:Fixture(@"preferences.plist")];
    NSString *oldVersion = [NSString stringWithContentsOfFile:Fixture(@"support/version.txt") encoding:NSUTF8StringEncoding error:nil];

    // An unwritable Backups directory: nothing is migrated or changed, and the error names the path
    Seed(dir, oldVersion);
    NSString *backups = [dir stringByAppendingPathComponent:@"Backups"];
    [fm createDirectoryAtPath:backups withIntermediateDirectories:NO attributes:@{ NSFilePosixPermissions: @0500 } error:nil];
    BOOL ok = backup(fm, sel, dir, kDomain, @"3.2.9.1", &path, &error);
    DRIVER_EXPECT(!ok && error, "upgrade, unwritable: the backup fails with an error");
    DRIVER_EXPECT([error.localizedDescription rangeOfString:backups].location != NSNotFound, "upgrade, unwritable: the error names the backup path");
    DRIVER_EXPECT(![fm fileExistsAtPath:[backups stringByAppendingPathComponent:oldVersion]], "upgrade, unwritable: no partial backup is left");
    DRIVER_EXPECT([[[NSUserDefaults standardUserDefaults] persistentDomainForName:kDomain] isEqual:fixture], "upgrade, unwritable: the preferences are unchanged");
    chmod(backups.fileSystemRepresentation, 0700);

    // The same upstream makes no backup
    Seed(dir, @"3.2.9.1");
    path = nil; error = nil;
    ok = backup(fm, sel, dir, kDomain, @"3.2.9.2", &path, &error);
    DRIVER_EXPECT(ok && !path && ![fm fileExistsAtPath:backups], "upgrade, same upstream: no backup");

    // 3.0.15's settings: backed up first, then migrated by 3.2.9
    Seed(dir, oldVersion);
    path = nil; error = nil;
    ok = backup(fm, sel, dir, kDomain, @"3.2.9.1", &path, &error);
    NSString *want = [backups stringByAppendingPathComponent:oldVersion];
    DRIVER_EXPECT(ok && [path isEqualToString:want], "upgrade: the backup is Backups/<old version>");
    DRIVER_EXPECT([[NSDictionary dictionaryWithContentsOfFile:[want stringByAppendingPathComponent:@"preferences.plist"]] isEqual:fixture],
                  "upgrade: the backed-up preferences are 3.0.15's");
    DRIVER_EXPECT([fm contentsEqualAtPath:[want stringByAppendingPathComponent:@"support/version.txt"] andPath:Fixture(@"support/version.txt")],
                  "upgrade: the backed-up support directory is 3.0.15's");
    DRIVER_EXPECT(![fm fileExistsAtPath:[want stringByAppendingPathComponent:@"support/Backups"]], "upgrade: the backup does not contain Backups");
    path = nil;
    DRIVER_EXPECT(backup(fm, sel, dir, kDomain, @"3.2.9.1", &path, &error) && !path, "upgrade: a backup already made is not made again");

    [ITAddressBookMgr sharedInstance];  // loads the profiles and migrates the single hotkey into its profile
    Profile *a = [[ProfileModel sharedInstance] bookmarkWithGuid:@"UPGRADE-FIXTURE-A"];
    Profile *b = [[ProfileModel sharedInstance] bookmarkWithGuid:@"UPGRADE-FIXTURE-B"];
    DRIVER_EXPECT([a[KEY_NAME] isEqual:@"Upgrade Fixture A"] && [b[KEY_NAME] isEqual:@"Upgrade Fixture B"], "upgrade: both profiles survive");
    DRIVER_EXPECT([b[KEY_KEYBOARD_MAP][@"0x61-0x80000"][@"Text"] isEqual:@"upgrade fixture"], "upgrade: the key mapping survives");
    DRIVER_EXPECT([b[KEY_HAS_HOTKEY] boolValue] && [b[KEY_HOTKEY_KEY_CODE] intValue] == 50, "upgrade: the hotkey window is now its profile's hotkey");
    DRIVER_EXPECT([[WindowArrangements arrangementWithName:@"upgrade-fixture"] count] == 1, "upgrade: the arrangement survives, with its one window");
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:[want stringByAppendingPathComponent:@"preferences.plist"]];
    DRIVER_EXPECT([saved[@"Hotkey"] boolValue], "upgrade: the backup keeps 3.0.15's hotkey after the migration erased it");

    [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:kDomain];
    [fm removeItemAtPath:dir error:nil];
})
