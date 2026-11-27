// A driver that loads the assembled app's nibs makes that app its main bundle, as it is when the app runs, but
// under an identity of its own: the app finds its support directory by CFBundleName and its preferences and
// URL handling by its bundle id, and a driver run on someone's Mac must never reach the shipping app's.
#import <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <stdlib.h>

static NSBundle *DriverApp;
static NSString *DriverIdentity;
static IMP DriverInfoDictionaryOriginal;
static IMP DriverObjectForInfoKeyOriginal;
static IMP DriverBundleIdentifierOriginal;

static NSBundle *DriverMainBundle(id self, SEL _cmd) {
    return DriverApp;
}

static NSDictionary *DriverInfoDictionary(NSBundle *self, SEL _cmd) {
    NSDictionary *info = ((NSDictionary *(*)(id, SEL))DriverInfoDictionaryOriginal)(self, _cmd);
    if (self != DriverApp) {
        return info;
    }
    NSMutableDictionary *own = [[info mutableCopy] autorelease];
    own[(id)kCFBundleNameKey] = DriverIdentity;
    own[(id)kCFBundleIdentifierKey] = [@"dev.mavergreen.iterm2.driver." stringByAppendingString:
                                       [[DriverIdentity componentsSeparatedByString:@" "] lastObject]];
    return own;
}

static id DriverObjectForInfoKey(NSBundle *self, SEL _cmd, NSString *key) {
    if (self == DriverApp && ([key isEqual:(id)kCFBundleNameKey] || [key isEqual:(id)kCFBundleIdentifierKey])) {
        return DriverInfoDictionary(self, @selector(infoDictionary))[key];
    }
    return ((id (*)(id, SEL, NSString *))DriverObjectForInfoKeyOriginal)(self, _cmd, key);
}

static NSString *DriverBundleIdentifier(NSBundle *self, SEL _cmd) {
    if (self == DriverApp) {
        return DriverInfoDictionary(self, @selector(infoDictionary))[(id)kCFBundleIdentifierKey];
    }
    return ((NSString *(*)(id, SEL))DriverBundleIdentifierOriginal)(self, _cmd);
}

static NSString *DriverSupportDirectory;
static void DriverRemoveSupportDirectory(void) {
    [[NSFileManager defaultManager] removeItemAtPath:DriverSupportDirectory error:NULL];
}

// IDENTITY names the driver (for example nib-load): CFBundleName becomes "Mavericks iTerm2 driver <IDENTITY>" and
// the bundle id dev.mavergreen.iterm2.driver.<IDENTITY>. A support directory of that name which the run creates
// is removed when the driver exits; one that was already there is left alone.
static void DriverUseApp(NSString *path, NSString *identity) {
    DriverApp = [[NSBundle bundleWithPath:path] retain];
    DriverIdentity = [[@"Mavericks iTerm2 driver " stringByAppendingString:identity] copy];
    NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    DriverSupportDirectory = [[support stringByAppendingPathComponent:DriverIdentity] copy];
    if (![[NSFileManager defaultManager] fileExistsAtPath:DriverSupportDirectory]) {
        atexit(DriverRemoveSupportDirectory);
    }
    Class c = [NSBundle class];
    DriverInfoDictionaryOriginal = method_setImplementation(class_getInstanceMethod(c, @selector(infoDictionary)), (IMP)DriverInfoDictionary);
    DriverObjectForInfoKeyOriginal = method_setImplementation(class_getInstanceMethod(c, @selector(objectForInfoDictionaryKey:)), (IMP)DriverObjectForInfoKey);
    DriverBundleIdentifierOriginal = method_setImplementation(class_getInstanceMethod(c, @selector(bundleIdentifier)), (IMP)DriverBundleIdentifier);
    method_setImplementation(class_getClassMethod(c, @selector(mainBundle)), (IMP)DriverMainBundle);
}
