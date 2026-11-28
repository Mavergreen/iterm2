// spec: BUILD.md "Resources and the bundle" -- every compiled nib the app ships instantiates on this system:
//       upstream's nibs are compiled by a newer Xcode than this build has, and a nib that names a class or
//       archives an object this system cannot decode would fail only when its window is first opened.
// platform: a nib's custom classes come from the app's own code, which a driver links in full (-ObjC)
#import "driver.h"
#import <AppKit/AppKit.h>
#include <unistd.h>
#include <objc/runtime.h>

#import "driver-app.h"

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

// AppKit decodes a custom class it cannot find as its superclass and only logs it ("Unknown class X in Interface
// Builder file"), so a nib naming a class this build left out loads without its behavior. The driver reads what
// each load logs.
// Inert: upstream compiles iTermWindowShortcutLabelTitlebarAccessoryViewController only under
// ENABLE_SHORTCUT_ACCESSORY, which nothing defines, and never loads its nib (INGREDIENTS.md "Deviations").
#define DriverInertClasses (@[ @"iTermWindowShortcutLabelTitlebarAccessoryViewController" ])
static NSString *DriverLoadLog(NSString *name, NSBundle *app, BOOL *loaded) {
    char path[PATH_MAX];
    snprintf(path, sizeof path, "%s/nib-load-log.XXXXXX", NSTemporaryDirectory().fileSystemRepresentation);
    int log = mkstemp(path);
    fflush(stderr);
    int saved = dup(2);
    dup2(log, 2);
    @try {
        *loaded = DriverLoadNib(name, app);
    } @catch (NSException *exception) {
        printf("  %s: %s: %s\n", name.UTF8String, exception.name.UTF8String, exception.reason.UTF8String);
    } @finally {
        fflush(stderr);
        dup2(saved, 2);
        close(saved);
    }
    close(log);
    NSString *text = [NSString stringWithContentsOfFile:@(path) encoding:NSUTF8StringEncoding error:NULL];
    unlink(path);
    return text ?: @"";
}

static NSArray<NSString *> *DriverUnknownClasses(NSString *log) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *line in [log componentsSeparatedByString:@"\n"]) {
        NSRange r = [line rangeOfString:@"Unknown class '"];
        if (r.location == NSNotFound) {
            continue;
        }
        NSString *rest = [line substringFromIndex:NSMaxRange(r)];
        NSString *cls = [rest componentsSeparatedByString:@"'"].firstObject;
        if (![DriverInertClasses containsObject:cls]) {
            [names addObject:cls];
        }
    }
    return names;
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
    DriverUseApp(@ITERM_DRIVER_APP, @"nib-load");
    NSBundle *app = DriverApp;
    // Never the person's own Mavericks iTerm2: the support directory and preferences go by these
    DRIVER_EXPECT(![[[NSBundle mainBundle] infoDictionary][(id)kCFBundleNameKey] isEqual:@"Mavericks iTerm2"]
                  && ![[NSBundle mainBundle].bundleIdentifier isEqual:@"dev.mavergreen.iterm2.app"],
                  "nib load: the app's name and bundle id are the driver's own, not the shipping app's");
    NSArray<NSString *> *paths = [[app pathsForResourcesOfType:@"nib" inDirectory:nil]
                                  sortedArrayUsingSelector:@selector(compare:)];
    printf("  %lu nibs in %s\n", (unsigned long)paths.count, ITERM_DRIVER_APP);
    DRIVER_EXPECT(paths.count == ITERM_DRIVER_NIB_COUNT,
                  "nib load: the app has every nib the compiled manifest lists");
    printf("  the manifest lists %d\n", ITERM_DRIVER_NIB_COUNT);
    for (NSString *path in paths) {
        NSString *name = path.lastPathComponent.stringByDeletingPathExtension;
        NSString *expectation = [NSString stringWithFormat:@"nib %@", name];
        BOOL loaded = NO;
        NSArray<NSString *> *unknown = DriverUnknownClasses(DriverLoadLog(name, app, &loaded));
        if (unknown.count) {
            printf("  %s names classes this build lacks: %s\n", name.UTF8String, [unknown componentsJoinedByString:@", "].UTF8String);
        }
        DRIVER_EXPECT(loaded && unknown.count == 0, expectation.UTF8String);
    }
})
