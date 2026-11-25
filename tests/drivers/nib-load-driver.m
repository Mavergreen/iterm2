// spec: BUILD.md "Resources and the bundle" -- every compiled nib the app ships instantiates on this system:
//       upstream's nibs are compiled by a newer Xcode than this build has, and a nib that names a class or
//       archives an object this system cannot decode would fail only when its window is first opened.
// platform: a nib's custom classes come from the app's own code, which a driver links in full (-ObjC)
#import "driver.h"
#import <AppKit/AppKit.h>
#include <unistd.h>
#include <objc/runtime.h>

// platform: a view controller in a nib loads its own nib from the main bundle, which for a bare executable is
//           its directory; the driver makes the assembled app the main bundle, as it is when the app runs
static NSBundle *DriverApp;
static NSBundle *DriverMainBundle(id self, SEL _cmd) {
    return DriverApp;
}

// A nib's File's Owner is the controller that loads it, and the app names them alike (FindView and
// FindViewController, iTermKeyMapping). The driver loads a nib the way the app does: through its view or
// window controller when it has one, else as a plain nib with no owner.
static Class DriverControllerForNib(NSString *name) {
    for (NSString *className in @[ name, [name stringByAppendingString:@"Controller"] ]) {
        Class class = NSClassFromString(className);
        if ([class isSubclassOfClass:[NSViewController class]] || [class isSubclassOfClass:[NSWindowController class]]) {
            return class;
        }
    }
    return Nil;
}

static BOOL DriverLoadNib(NSString *name, NSBundle *app) {
    Class controller = DriverControllerForNib(name);
    if ([controller isSubclassOfClass:[NSViewController class]]) {
        NSViewController *viewController = [[[controller alloc] initWithNibName:name bundle:app] autorelease];
        return viewController.view != nil;
    }
    if ([controller isSubclassOfClass:[NSWindowController class]]) {
        NSWindowController *windowController = [[[controller alloc] initWithWindowNibName:name] autorelease];
        return windowController.window != nil;
    }
    NSArray *objects = nil;
    NSNib *nib = [[[NSNib alloc] initWithNibNamed:name bundle:app] autorelease];
    return [nib instantiateWithOwner:nil topLevelObjects:&objects] && objects.count > 0;
}

DRIVER_MAIN({
    // A nib that stops for a modal or loops forever hangs a driver with no one to answer it: fail instead.
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(120);
    [NSApplication sharedApplication];
    if (!NSApp) {
        printf("skip: nib load: no window server\n");
        return 77;
    }
    NSBundle *app = [NSBundle bundleWithPath:@ITERM_DRIVER_APP];
    DriverApp = app;
    method_setImplementation(class_getClassMethod([NSBundle class], @selector(mainBundle)), (IMP)DriverMainBundle);
    NSArray<NSString *> *paths = [[app pathsForResourcesOfType:@"nib" inDirectory:nil]
                                  sortedArrayUsingSelector:@selector(compare:)];
    printf("  %lu nibs in %s\n", (unsigned long)paths.count, ITERM_DRIVER_APP);
    DRIVER_EXPECT(paths.count > 0, "nib load: the app has nibs");
    for (NSString *path in paths) {
        NSString *name = path.lastPathComponent.stringByDeletingPathExtension;
        NSString *expectation = [NSString stringWithFormat:@"nib %@", name];
        BOOL loaded = NO;
        @try {
            loaded = DriverLoadNib(name, app);
        } @catch (NSException *exception) {
            printf("  %s: %s: %s\n", name.UTF8String, exception.name.UTF8String, exception.reason.UTF8String);
        }
        DRIVER_EXPECT(loaded, expectation.UTF8String);
    }
})
