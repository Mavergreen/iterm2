// spec: SECURITY.md "Crash reports" -- a crash report goes to this product's issues page, never to upstream's
//       form: filing one puts the report on the clipboard, opens a new issue in the repository the releases
//       page names (ITERM_RELEASES_URL), and makes no network request.
#import "driver.h"
#import <AppKit/AppKit.h>
#import "UKCrashReporter.h"

static NSMutableArray *gRequests;

// Sees every URL request this process makes, and handles none
@interface CrashReportDriverRecorder : NSURLProtocol
@end
@implementation CrashReportDriverRecorder
+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    [gRequests addObject:request.URL.absoluteString ?: @"(no URL)"];
    return NO;
}
@end

DRIVER_MAIN({
    gRequests = [[NSMutableArray alloc] init];
    [NSURLProtocol registerClass:[CrashReportDriverRecorder class]];
    NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
    NSString *report = @"Model: driver\n==========\nthe crash log";
    __block NSURL *opened = nil;
    UKCrashReporterFileReport(@"Crash report", report, pasteboard, ^(NSURL *url) { opened = [url retain]; });
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];

    DRIVER_EXPECT([[pasteboard stringForType:NSPasteboardTypeString] isEqualToString:report],
                  "crash: the report is on the clipboard");
    printf("opened: %s\n", opened.absoluteString.UTF8String ?: "(nothing)");
    NSURL *releases = [NSURL URLWithString:@ITERM_RELEASES_URL];
    NSString *issues = [[[releases URLByDeletingLastPathComponent] URLByAppendingPathComponent:@"issues/new"] absoluteString];
    DRIVER_EXPECT([issues hasPrefix:@"https://github.com/Mavergreen/"], "crash: the product's repository is Mavergreen's");
    DRIVER_EXPECT([opened.absoluteString hasPrefix:[issues stringByAppendingString:@"?"]],
                  "crash: filing opens a new issue in the product's repository");
    NSString *query = opened.query.stringByRemovingPercentEncoding ?: @"";
    DRIVER_EXPECT([query rangeOfString:@"title=Crash report"].location != NSNotFound, "crash: the new issue is titled");
    DRIVER_EXPECT([query rangeOfString:@"clipboard"].location != NSNotFound, "crash: the new issue says the report is on the clipboard");
    DRIVER_EXPECT([query rangeOfString:@"the crash log"].location == NSNotFound,
                  "crash: the report itself is not in the address, which has a length limit");
    DRIVER_EXPECT(gRequests.count == 0, "crash: filing makes no network request");
    for (NSString *r in gRequests) {
        printf("request: %s\n", r.UTF8String);
    }
    [pasteboard releaseGlobally];
    [opened release];
});
