// spec: SECURITY.md "The 3.2.9 candidate" ITERM2-PYTHON-API -- the Python runtime iTerm2 downloads is unavailable
//       on this product: asking for it says why, reaches no network and starts no download, and nothing
//       claims the runtime is installed.
#import "driver.h"
#import "iTermPythonRuntimeDownloader.h"
#import "NSFileManager+iTerm.h"

DRIVER_MAIN({
    // Its own support directory (CFBundleName from its __info_plist), removed afterwards if this run made it
    NSString *mine = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject
                      stringByAppendingPathComponent:@"Mavericks iTerm2 Python Runtime Driver"];
    BOOL existed = [[NSFileManager defaultManager] fileExistsAtPath:mine];  // before anything creates it
    DRIVER_EXPECT([[[NSFileManager defaultManager] applicationSupportDirectory] isEqualToString:mine],
                  "python: the driver uses its own support directory");
    iTermPythonRuntimeDownloader *d = [iTermPythonRuntimeDownloader sharedInstance];
    SEL why = NSSelectorFromString(@"runtimeUnavailableReason");
    DRIVER_EXPECT([d respondsToSelector:why], "python: the downloader says why its runtime is unavailable");
    if ([d respondsToSelector:why]) {
        NSString *reason = [d performSelector:why];
        printf("reason: %s\n", reason.UTF8String ?: "(nil)");
        DRIVER_EXPECT([reason rangeOfString:@"10.9"].location != NSNotFound, "python: the reason names OS X 10.9");
        __block BOOL completed = NO;
        [d downloadOptionalComponentsIfNeededWithCompletion:^{ completed = YES; }];
        [d upgradeIfPossible];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        DRIVER_EXPECT([d valueForKey:@"_downloadController"] == nil, "python: no download was started");
        DRIVER_EXPECT(!completed, "python: a caller waiting for the runtime is not told it arrived");
        DRIVER_EXPECT(!d.isPythonRuntimeInstalled, "python: the runtime is not reported installed");
    }
    if (!existed) {
        [[NSFileManager defaultManager] removeItemAtPath:mine error:NULL];
    }
});
