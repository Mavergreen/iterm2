#import "fake-tmux.h"
#import "TmuxController.h"
#import "VT100GridTypes.h"
#import "ITAddressBookMgr.h"

@implementation FakeTmuxSession

- (instancetype)init {
    self = [super init];
    if (self) {
        _written = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_written release];
    [super dealloc];
}

- (TmuxController *)tmuxController { return _controller; }
- (void)tmuxWriteString:(NSString *)string { [_written addObject:string]; }
- (void)tmuxUpdateLayoutForWindow:(int)windowId layout:(NSString *)layout zoomed:(NSNumber *)zoomed { }
- (void)tmuxWindowAddedWithId:(int)windowId { }
- (void)tmuxWindowClosedWithId:(int)windowId { }
- (void)tmuxWindowRenamedWithId:(int)windowId to:(NSString *)newName { }
- (void)tmuxHostDisconnected { }
- (void)tmuxReadTask:(NSData *)data { }
// As PTYSession does: the gateway's parsed %session-changed goes to the controller.
- (void)tmuxSessionChanged:(NSString *)sessionName sessionId:(int)sessionId {
    [_controller sessionChangedTo:sessionName sessionId:sessionId];
}
- (void)tmuxSessionsChanged { }
- (void)tmuxWindowsDidChange { }
- (void)tmuxSession:(int)sessionId renamed:(NSString *)newName { }
- (NSSize)tmuxBookmarkSize { return NSMakeSize(80, 25); }
- (NSInteger)tmuxNumHistoryLinesInBookmark { return 1000; }
- (void)tmuxSetSecureLogging:(BOOL)secureLogging { }
- (void)tmuxPrintLine:(NSString *)line { }
- (NSWindowController<iTermWindowController> *)tmuxGatewayWindow { return nil; }
- (void)tmuxInitialCommandDidCompleteSuccessfully { }
- (void)tmuxInitialCommandDidFailWithError:(NSString *)error { }
- (void)tmuxDidOpenInitialWindows { }
// platform: 3.2.9's TmuxGatewayDelegate renamed and added these
- (void)tmuxHostDisconnected:(NSString *)dcsID { }
- (VT100GridSize)tmuxClientSize { return VT100GridSizeMake(80, 25); }
- (NSInteger)tmuxNumberOfLinesOfScrollbackHistory { return 1000; }
- (void)tmuxCannotSendCharactersInSupplementaryPlanes:(NSString *)string windowPane:(int)windowPane { }

@end

TmuxGateway *FakeTmuxGateway(FakeTmuxSession *session) {
#if ITERM_DRIVER_UPSTREAM >= 30200
    // platform: 3.2.9's gateway takes the DCS identifier of the session it came from
    return [[[TmuxGateway alloc] initWithDelegate:session dcsID:@"driver"] autorelease];
#else
    return [[[TmuxGateway alloc] initWithDelegate:session] autorelease];
#endif
}

TmuxController *FakeTmuxController(TmuxGateway *gateway) {
#if ITERM_DRIVER_UPSTREAM >= 30200
    // platform: 3.2.9's controller takes the profile its windows open with, and reads its fonts and spacing
    //           at once; a bare driver registers no defaults, so the profile names them
    NSDictionary *profile = @{ KEY_NORMAL_FONT: @"Monaco 12", KEY_NON_ASCII_FONT: @"Monaco 12",
                               KEY_HORIZONTAL_SPACING: @1, KEY_VERTICAL_SPACING: @1 };
    return [[[TmuxController alloc] initWithGateway:gateway clientName:@"driver" profile:profile profileModel:nil] autorelease];
#else
    return [[[TmuxController alloc] initWithGateway:gateway clientName:@"driver"] autorelease];
#endif
}
