// spec: candidates/README.md "3.2.9" -- patch 0028, no regression from 3.0.15: when the system refuses a hotkey (another
//       app holds the combination, or there is no window server), 3.0.15 goes on without it; 3.2.9 aborted at
//       launch inserting the refused hotkey into its list.
#import <Carbon/Carbon.h>
#import "driver.h"
#import "iTermBaseHotKey.h"
#import "iTermShortcut.h"

DRIVER_MAIN({
    // Control-Option-Shift-F19, a combination nothing else is likely to want; taken here first, so iTerm2's
    // own registration of it is refused
    UInt32 keyCode = kVK_F19;
    EventHotKeyID taker = { 'mvgT', 1 };
    EventHotKeyRef held = NULL;
    OSStatus took = RegisterEventHotKey(keyCode, controlKey | optionKey | shiftKey, taker,
                                        GetEventDispatcherTarget(), 0, &held);
    printf("taking the combination first: %d\n", (int)took);
    iTermShortcut *shortcut =
        [[[iTermShortcut alloc] initWithKeyCode:keyCode
                                      modifiers:(NSControlKeyMask | NSAlternateKeyMask | NSShiftKeyMask)
                                     characters:@""
                    charactersIgnoringModifiers:@""] autorelease];
    iTermBaseHotKey *hotKey = [[[iTermBaseHotKey alloc] initWithShortcuts:@[ shortcut ]
                                                    hasModifierActivation:NO
                                                       modifierActivation:0] autorelease];
    [hotKey register];
    DRIVER_EXPECT(YES, "hotkey: a refused hotkey does not stop the app");
    [hotKey register];
    DRIVER_EXPECT(YES, "hotkey: registering a refused hotkey again does not stop the app");
    [hotKey unregister];
    DRIVER_EXPECT(YES, "hotkey: unregistering after a refusal does not stop the app");
    if (held) {
        UnregisterEventHotKey(held);
    }
});
