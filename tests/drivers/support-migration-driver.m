// spec: BUILD.md "Identity and coexistence" -- the app's support directory and its legacy one are the same
//       directory (patch 0006), so 3.2.9's launch-time migration from the legacy directory must leave it as it
//       is: never delete it, empty it, or replace it with a link to itself.
// platform: Foundation finds Application Support from the user's home in the password database, not $HOME,
//           so the driver uses a directory named for itself (support-migration-Info.plist) and removes it after.
#import "driver.h"
#import "NSFileManager+iTerm.h"
#import "iTermMigrationHelper.h"
#include <unistd.h>

static NSString *DriverDirectory(void) {
    return [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)[0]
            stringByAppendingPathComponent:@"Mavericks iTerm2 Migration Driver"];
}

static BOOL IsRealDirectory(NSString *path) {
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    return [attributes[NSFileType] isEqual:NSFileTypeDirectory];
}

static void Migrate(NSString *caseName, NSArray<NSString *> *files) {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *dir = DriverDirectory();
    [fileManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSString *file in files) {
        [@"kept" writeToFile:[dir stringByAppendingPathComponent:file] atomically:NO encoding:NSUTF8StringEncoding error:nil];
    }
    [iTermMigrationHelper migrateApplicationSupportDirectoryIfNeeded];
    NSString *stillDirectory = [NSString stringWithFormat:@"migration, %@: the directory is still a directory", caseName];
    DRIVER_EXPECT(IsRealDirectory(dir), stillDirectory.UTF8String);
    BOOL allKept = YES;
    for (NSString *file in files) {
        allKept = allKept && [fileManager fileExistsAtPath:[dir stringByAppendingPathComponent:file]];
    }
    NSString *everyFileKept = [NSString stringWithFormat:@"migration, %@: every file is kept", caseName];
    DRIVER_EXPECT(allKept, everyFileKept.UTF8String);
    [fileManager removeItemAtPath:dir error:nil];
}

DRIVER_MAIN({
    // A migration that stops for a modal alert hangs a driver with no one to answer it: fail instead.
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(30);
    NSString *dir = DriverDirectory();
    if ([[NSFileManager defaultManager] fileExistsAtPath:dir]) {
        printf("FAIL: migration: %s exists already; remove it and run again\n", dir.UTF8String);
        return 1;
    }
    const BOOL bothOwn = [[[NSFileManager defaultManager] applicationSupportDirectory] isEqual:dir] &&
                         [[[NSFileManager defaultManager] legacyApplicationSupportDirectory] isEqual:dir];
    DRIVER_EXPECT(bothOwn, "migration: support and legacy directories are both the app's own");
    if (!bothOwn) {
        // Never run the migration against another app's directories, such as upstream's ~/.../iTerm.
        [[NSFileManager defaultManager] removeItemAtPath:dir error:nil];
        return 1;
    }
    Migrate(@"only version.txt", @[ @"version.txt" ]);
    Migrate(@"notes", @[ @"version.txt", @"notes.rtfd" ]);
    Migrate(@"empty", @[]);
})
