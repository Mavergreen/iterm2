// spec: candidates/README.md -- on 10.9, which has no LocalAuthentication, opening the password manager
//       unlocks it without asking, as upstream does on systems before 10.11 and as 3.0.15 always did (patch 0020).
#import "driver.h"
#import <AppKit/AppKit.h>
#import "iTermPasswordManagerWindowController.h"
#import "SSKeychain.h"

@interface iTermPasswordManagerWindowController (DriverPrivate)
- (void)requestAuthenticationIfPossible;
- (Class)keychain;
@end

DRIVER_MAIN({
    DRIVER_EXPECT(NSClassFromString(@"LAContext") == nil, "password manager: this system has no LocalAuthentication");
    iTermPasswordManagerWindowController *controller = [[[iTermPasswordManagerWindowController alloc] init] autorelease];
    BOOL threw = NO;
    @try {
        [controller requestAuthenticationIfPossible];
    } @catch (NSException *exception) {
        printf("  %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String);
        threw = YES;
    }
    DRIVER_EXPECT(!threw, "password manager: asking to authenticate does not throw");
    DRIVER_EXPECT(!threw && [controller keychain] == [SSKeychain class],
                  "password manager: unlocked without asking, so it reaches the keychain");
})
