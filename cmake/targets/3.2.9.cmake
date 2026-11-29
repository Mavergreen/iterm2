# candidates/3.2.9/targets.cmake -- iTerm2 3.2.9's app-target closure (iTerm2, iTerm2Shared, iTerm2SharedARC,
# SSKeychain, image_decoder), one row per target from its Deployment configuration in the v3.2.9
# iTerm2.xcodeproj (target level, else project level).
# spec: BUILD.md "Targets" -- the row keys are documented in cmake/ITermTargets.cmake
# spec: candidates/README.md -- what this table does not yet carry, and which plan adds it:
#   PRODUCT_SOURCES and UPDATER_ID are 3.0.15's, for patch 0019 (0004's port); -lc++, the link order
#   of the two shared libraries and any WEAK_CLASSES are settled when the candidate first links (plan 1,
#   Task 5); NMSSH, Sparkle and ColorPicker are linked or dropped as in 3.0.15 (BUILD.md "Dependency
#   dispositions").
set(ITERM_LANGUAGES C OBJC CXX OBJCXX)
# The targets that include ColorPicker's headers and link it (cmake/ITermColorPicker.cmake): 3.2.9's ARC
# library includes them too.
set(ITERM_COLORPICKER_TARGETS iTerm2Shared iTerm2SharedARC iTerm2)
# The Recaulk SDK-metadata recipes (cmake/ITermMetadata.cmake): 3.0.15's, with the newer versions Recaulk
# made for 3.2.9 in their place, and the new ones (Recaulk 20261123.3), with Recaulk 20261124.2's combined
# AppKit recipes (each over the one it was; they declare getters as properties, the NS_OPTIONS/NS_ENUM types
# and NSView's and NSViewController's designated initializers, as the 10.12+ SDKs do). Each combined recipe contains the
# one it replaces on the same header (foundation-array-v3 the generics recipe, appkit-view-v4
# appkit-view-properties-v2 and NSVisualEffectView, appkit-alert-v2 appkit-alert-style-v1, and so on), since
# two recipes may not edit one header.
# Declarations only, so their uses still need guards on 10.9: appkit-viewcontroller-v3's viewWillAppear and
# viewDidLayout are never sent there; appkit-accessibility-v4's NSAccessibilityElement class is nil there;
# appkit-color-v3's +separatorColor and +unemphasizedSelectedTextColor are 10.14; 10.9 has no accessibility*
# methods, so calling super's or setting one on a plain view or cell needs respondsToSelector: first.
# Recaulk 20261124.5's (and later) appkit-color-v3, appkit-graphicscontext-v2 and foundation-timer-v2 declare, and its
# librecaulk-objc.a provides on 10.9, the +labelColor, +linkColor, +graphicsContextWithCGContext:flipped: and
# NSTimer block methods 3.2.9 sends unguarded.
# spec: INGREDIENTS.md "Deviations" -- post-10.9 selectors the compat guard's list allows: Recaulk provides
# +labelColor on 10.9 (OBJC_PROVIDERS below), and +secondaryLabelColor is sent only under
# @available(macOS 10.14, *). The strict guard, which would see both, cannot yet measure the app.
set(ITERM_COMPAT_ALLOW_SELECTORS labelColor secondaryLabelColor)
set(ITERM_METADATA_IDS
  foundation-array-v3
  foundation-dictionary-v2
  foundation-set-v2
  foundation-orderedset-v2
  foundation-maptable-v2
  foundation-enumerator-v2
  foundation-filemanager-v3
  foundation-objcruntime-v3
  foundation-geometry-v2
  appkit-view-v4
  appkit-control-v3
  appkit-cell-properties-v5
  appkit-textfield-v2
  appkit-windowcontroller-properties-v1
  appkit-event-v3
  appkit-window-v5
  appkit-viewcontroller-v3
  appkit-searchfield-delegate-v1
  appkit-text-v2
  webkit-wkwebview-v1
  launchservices-default-app-v2
  corefoundation-availability-v1
  appkit-graphics-v2
  appkit-alert-v2
  appkit-buttoncell-names-v1
  appkit-accessibility-v4
  foundation-filecoordinator-v2
  foundation-string-v2
  foundation-keyvalueobserving-v2
  appkit-color-v3
  appkit-graphicscontext-v2
  foundation-timer-v2
  appkit-appearance-name-v2
  appkit-menuitem-v2
  foundation-url-v2
  foundation-attributedstring-v2
  foundation-locale-codes-v1
  appkit-tablecolumn-title-v1
  appkit-application-v1
  appkit-tabview-v1
  appkit-tabviewitem-v1
  appkit-nib-v2
  appkit-attributedstring-v1
  appkit-textattachment-v1)
# The driver tests this build runs, each tests/drivers/<name>-driver.m (tests/drivers/CMakeLists.txt).
set(ITERM_TABLE_DRIVERS smoke tmux-control-c scp-failure restart-for-update
  updater-preferences image-decoder metal-unavailable support-directory
  support-migration tmux-injection url-command nib-load view-appearance
  password-manager-auth tab-bar-accessibility voiceover python-runtime-unavailable upgrade
  hotkey-taken crash-report)
# spec: INGREDIENTS.md "Conformance deviations" on-target:gui -- these need a window server, which the 10.9 guest
#       lacks: record-build runs them, the guest names them NOT RUN (build/run-packed-drivers.sh)
# crash-report puts its report on a pasteboard, which the guest's SSH session cannot reach
set(ITERM_TABLE_WINDOW_SERVER_DRIVERS nib-load view-appearance tab-bar-accessibility voiceover crash-report)
set(ITERM_TARGETS iTerm2 iTerm2Shared iTerm2SharedARC SSKeychain image_decoder)
set(ITERM_ROW_iTerm2
  KIND executable  EXPORT_PREFIX ITERM2  ARC OFF  PREFIX_HEADER ""
  C_STANDARD 99  C_EXTENSIONS OFF  OPTIMIZATION 3  INCLUDES sources/proto . ThirdParty
  LINK iTerm2Shared iTerm2SharedARC
  FRAMEWORKS IOKit OpenDirectory Security ScriptingBridge AppKit Carbon Quartz
  SDK_LIBS aprutil-1 icucore ncurses  LINK_OPTIONS -ObjC  DEPENDS image_decoder  METADATA ON  OBJC_WEAK ON
  # spec: INGREDIENTS.md "Deviations" -- 10.10 classes 3.2.9 subclasses or names, each use guarded
  WEAK_CLASSES NSTitlebarAccessoryViewController NSVisualEffectView
    WKWebView WKWebViewConfiguration WKWebsiteDataStore WKUserContentController WKProcessPool WKPreferences
  # spec: INGREDIENTS.md "Deviations" -- the tab bar's NSAccessibilityElement is Recaulk's (patch 0024)
  STAND_INS RecaulkAppKit
  # Recaulk's 10.9 implementations of the methods its recipes declare (NSTimer's block methods,
  # +labelColor, +linkColor, +graphicsContextWithCGContext:flipped:, -titlebarAppearsTransparent, ...)
  OBJC_PROVIDERS ALL
  DEFINES ITERM_NO_METAL ITERM_NO_TOUCH_BAR ITERM_NO_LOCAL_AUTHENTICATION
  PRODUCT_SOURCES SUUpdater.m iTermFamilyVersion.m)
set(ITERM_ROW_iTerm2Shared
  KIND static  EXPORT_PREFIX ITERM2_SHARED  ARC OFF  PREFIX_HEADER sources/iTerm2.pch
  C_STANDARD 99  C_EXTENSIONS ON  OPTIMIZATION s  INCLUDES sources/proto ThirdParty sources/Metal/Support
  LINK SSKeychain  FRAMEWORKS Cocoa  METADATA ON  OBJC_WEAK ON  CXX_STANDARD gnu++11  UPDATER_ID ON
  DEFINES ITERM_NO_METAL ITERM_NO_TOUCH_BAR ITERM_NO_LOCAL_AUTHENTICATION
  PRODUCT_SOURCES iTermFamilyUpdaterPreferences.m)
set(ITERM_ROW_iTerm2SharedARC
  KIND static  EXPORT_PREFIX ITERM2_SHARED_ARC  ARC ON  PREFIX_HEADER sources/iTerm2.pch
  C_STANDARD 99  C_EXTENSIONS ON  OPTIMIZATION s  INCLUDES sources/proto ThirdParty
  METADATA ON  CXX_STANDARD gnu++11
  DEFINES ITERM_NO_METAL ITERM_NO_TOUCH_BAR ITERM_NO_LOCAL_AUTHENTICATION
  # platform: 10.9 has no Metal; the renderer is left out and the legacy renderer always draws (patch 0013)
  EXCLUDE_SOURCES
    sources/Metal/Infrastructure/iTermASCIITexture.m
    sources/Metal/Infrastructure/iTermCharacterBitmap.m
    sources/Metal/Infrastructure/iTermCharacterParts.m
    sources/Metal/Infrastructure/iTermData.m
    sources/Metal/Infrastructure/iTermMetalCellRenderer.m
    sources/Metal/Infrastructure/iTermMetalDebugInfo.m
    sources/Metal/Infrastructure/iTermMetalRenderer.m
    sources/Metal/Infrastructure/iTermMetalRowData.m
    sources/Metal/Infrastructure/iTermSubpixelModelBuilder.mm
    sources/Metal/Infrastructure/iTermTexture.m
    sources/Metal/Infrastructure/iTermTextureArray.m
    sources/Metal/Infrastructure/iTermTexturePool.m
    sources/Metal/Renderers/iTermBackgroundColorRenderer.mm
    sources/Metal/Renderers/iTermBackgroundImageRenderer.m
    sources/Metal/Renderers/iTermBadgeRenderer.m
    sources/Metal/Renderers/iTermBroadcastStripesRenderer.m
    sources/Metal/Renderers/iTermCopyBackgroundRenderer.m
    sources/Metal/Renderers/iTermCursorGuideRenderer.m
    sources/Metal/Renderers/iTermCursorRenderer.m
    sources/Metal/Renderers/iTermFullScreenFlashRenderer.m
    sources/Metal/Renderers/iTermHighlightRowRenderer.mm
    sources/Metal/Renderers/iTermImageRenderer.m
    sources/Metal/Renderers/iTermIndicatorRenderer.m
    sources/Metal/Renderers/iTermMarginRenderer.m
    sources/Metal/Renderers/iTermMarkRenderer.m
    sources/Metal/Renderers/iTermTextRenderer.mm
    sources/Metal/Renderers/iTermTextRendererTransientState.mm
    sources/Metal/Renderers/iTermTexturePageCollection.mm
    sources/Metal/Renderers/iTermTimestampsRenderer.m
    sources/Metal/Support/iTermCharacterSource.m
    sources/Metal/iTermMetalDriver.m
    sources/iTermMetalBufferPool.m
    sources/iTermMetalFrameData.m
    sources/iTermMetalGlue.m
    sources/iTermMetalPerFrameState.m
    sources/iTermMetalPerFrameStateConfiguration.m
    sources/iTermMetalPerFrameStateRow.m
)
set(ITERM_ROW_SSKeychain
  KIND static  EXPORT_PREFIX SSKEYCHAIN  ARC ON  PREFIX_HEADER ThirdParty/SSKeychain/SSKeychain-Prefix.pch
  C_STANDARD 99  C_EXTENSIONS ON  OPTIMIZATION s  FRAMEWORKS Cocoa  METADATA OFF  CXX_STANDARD gnu++11)
set(ITERM_ROW_image_decoder
  KIND executable  EXPORT_PREFIX IMAGE_DECODER  ARC ON  PREFIX_HEADER ""
  C_STANDARD 99  C_EXTENSIONS ON  OPTIMIZATION s  FRAMEWORKS Cocoa ApplicationServices
  SDK_LIBS aprutil-1  METADATA ON  CXX_STANDARD gnu++11)
