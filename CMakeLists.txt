cmake_minimum_required(VERSION 3.25)
# usage: sh build/prepare-inputs.sh "$TMPDIR/mm-build/mavergreen-iterm2-inputs"
#        shipyard-cmake --preset x86_64   (on 10.9 or a modern Mac)
#        shipyard-cmake --build --preset x86_64
# spec: BUILD.md "Inputs" -- the verified inputs are read, and their clang22 selected, before project(), so
#       compiler detection runs only the verified family compiler.
include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/ITermInputs.cmake")
# spec: BUILD.md "Targets" -- the targets table the inputs name says which languages its sources need
# platform: a table that sets no allowed selectors must not read the cache's, left by another table's configure
set(ITERM_COMPAT_ALLOW_SELECTORS "")
include("${ITERM_TARGETS_FILE}")
# spec: BUILD.md "Build evidence" -- record-build.sh hands the table's allowed selectors to the compat guard
set(ITERM_COMPAT_ALLOW_SELECTORS "${ITERM_COMPAT_ALLOW_SELECTORS}" CACHE INTERNAL "post-10.9 selectors the compat guard's list allows")
if(OBJCXX IN_LIST ITERM_LANGUAGES OR CXX IN_LIST ITERM_LANGUAGES)
  get_filename_component(_iterm_cl_dir "${ITERM_CLANG22_COMPILER}" DIRECTORY)
  foreach(_iterm_lang CXX OBJCXX)
    set(CMAKE_${_iterm_lang}_COMPILER "${_iterm_cl_dir}/clang++")
  endforeach()
endif()
project(iTerm2 VERSION ${ITERM_UPSTREAM_VERSION} LANGUAGES ${ITERM_LANGUAGES})
iterm_check_compiler()

find_package(MavericksShipyard REQUIRED)
# platform: the family's clang22 compiles every target: the 3.0.15 sources use Objective-C lightweight
#           generics, which Apple clang on 10.9 cannot parse; BUILD.md "Inputs". Only the
#           AppleClang identity gate is off; the mode, pinned SDK and compatibility gates stay.
set(MAVERICKS_REQUIRE_APPLECLANG OFF)
include(Mavericks)
# spec: BUILD.md "Inputs" -- the inputs name the host they were prepared on (shipyard's build mode: mavericks on
#       10.9, modern elsewhere), and with it their clang22; a configure on the other kind of host is refused
if(NOT MAVERICKS_MODE STREQUAL ITERM_MODE)
  message(FATAL_ERROR "the inputs were prepared for a ${ITERM_MODE} build, but this host is ${MAVERICKS_MODE}: prepare them on this host.")
endif()
include(MavericksSDKMetadata)
include(MavericksXcodeInputs)
include(MavericksSparkle)

include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/ITermTargets.cmake")
iterm_export_lists(_iterm_export_targets _iterm_export_prefixes)
mavericks_export_xcode_sources(ITERM_SOURCES_FILE
  PROJECT "${ITERM_SOURCE_DIR}/iTerm2.xcodeproj"
  TARGETS ${_iterm_export_targets}
  PREFIXES ${_iterm_export_prefixes}
  # spec: BUILD.md "Inputs" -- the export is committed beside the pins, so no host needs the exporter; a
  #       Mac regenerates it with -DMAVERICKS_REGENERATE_XCODE_EXPORT=ON (the release's export-check job)
  COMMITTED "${ITERM_EXPORTS_DIR}/iTerm2.sources.cmake"
  HOST_COMPILER "${ITERM_CLANG22_COMPILER}"
  OUTPUT_DIR "${CMAKE_BINARY_DIR}/xcode-inputs")

include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/ITermUpdaterIdentity.cmake")

mavericks_export_xcode_sources(ITERM_COLORPICKER_SOURCES_FILE
  PROJECT "${ITERM_SOURCE_DIR}/ColorPicker/ColorPicker.xcodeproj"
  TARGETS ColorPicker
  PREFIXES COLORPICKER
  COMMITTED "${ITERM_EXPORTS_DIR}/ColorPicker.sources.cmake"
  HOST_COMPILER "${ITERM_CLANG22_COMPILER}"
  OUTPUT_DIR "${CMAKE_BINARY_DIR}/xcode-inputs")
include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/ITermColorPicker.cmake")
iterm_add_colorpicker(SOURCES_FILE "${ITERM_COLORPICKER_SOURCES_FILE}" SOURCE_DIR "${ITERM_SOURCE_DIR}/ColorPicker"
  SDK "${CMAKE_OSX_SYSROOT}" RECIPES "${ITERM_RECAULK_RECIPES}" METADATA_DIR "${CMAKE_BINARY_DIR}/sdk-metadata")

iterm_add_targets(
  SOURCES_FILE "${ITERM_SOURCES_FILE}"
  SOURCE_DIR "${ITERM_SOURCE_DIR}"
  SDK "${CMAKE_OSX_SYSROOT}"
  RECIPES "${ITERM_RECAULK_RECIPES}"
  METADATA_DIR "${CMAKE_BINARY_DIR}/sdk-metadata"
  UPDATER_BUNDLE_ID "${ITERM_UPDATER_BUNDLE_ID}"
  RELEASES_URL "${ITERM_RELEASES_URL}"
  PRODUCT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/product"
  # spec: BUILD.md "Targets" -- the patches the inputs applied: a candidate's own, never the shipping ones
  PATCH_DIR "${ITERM_PATCHES_DIR}")
# spec: BUILD.md "Targets" -- the table names the targets that include ColorPicker's headers
if(NOT ITERM_COLORPICKER_TARGETS)
  message(FATAL_ERROR "${ITERM_TARGETS_FILE} sets no ITERM_COLORPICKER_TARGETS")
endif()
iterm_link_colorpicker(${ITERM_COLORPICKER_TARGETS})

# spec: BUILD.md "Build evidence" -- driver tests check behavior against the built sources; record-build.sh runs
#       them on native builds
option(ITERM_DRIVERS "build the driver tests (target drivers, CTest label driver)" ON)
if(ITERM_DRIVERS)
  enable_testing()
  add_subdirectory(tests/drivers)
endif()

# spec: BUILD.md "Resources and the bundle" -- the first historical version is
#       <upstream>-mavericks.N, resolved from UPSTREAM_VERSION and the shipped tags.
include(MavericksVersion)
mavericks_resolve_version(ITERM_PRODUCT_VERSION)
# spec: BUILD.md "Identity and coexistence" -- a candidate build is its own app: bundle id
#       dev.mavergreen.iterm2.candidate and version <upstream>-candidate.<commit>, so running one never touches
#       the installed app's preferences, support directory or Crash Reporter identity
set(ITERM_APP_BUNDLE_ID dev.mavergreen.iterm2.app)
set(ITERM_CANDIDATE_VERSION "")
if(NOT "${ITERM_CANDIDATE}" STREQUAL "")
  execute_process(COMMAND git -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse --short=12 HEAD
    OUTPUT_VARIABLE _iterm_head OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE _iterm_rc)
  if(NOT _iterm_rc EQUAL 0 OR NOT _iterm_head MATCHES "^[0-9a-f]+$")
    message(FATAL_ERROR "candidate ${ITERM_CANDIDATE}: no commit to name its version (git rev-parse failed)")
  endif()
  string(SUBSTRING "${_iterm_head}0000000000000" 0 12 _iterm_head)
  set(ITERM_CANDIDATE_VERSION "${ITERM_CANDIDATE}-candidate.${_iterm_head}")
  set(ITERM_APP_BUNDLE_ID dev.mavergreen.iterm2.candidate)
endif()

# spec: BUILD.md "Updates" -- the family updater's post-update helper, shipped in the app's MacOS/.
add_executable(restart-for-update "${CMAKE_CURRENT_SOURCE_DIR}/product/restart-for-update.m")
target_link_libraries(restart-for-update PRIVATE "-framework Cocoa")
target_compile_options(restart-for-update PRIVATE -Os)
target_compile_definitions(restart-for-update PRIVATE "ITERM_APP_BUNDLE_ID=@\"${ITERM_APP_BUNDLE_ID}\"")

include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/ITermResources.cmake")
iterm_add_bundle(
  SOURCE_DIR "${ITERM_SOURCE_DIR}"
  RESOURCES_DIR "${ITERM_RESOURCES_DIR}"
  ZIP "${ITERM_RESOURCES_ZIP}"
  ZIP_SHA256 "${ITERM_RESOURCES_SHA256}"
  UPSTREAM_VERSION "${ITERM_UPSTREAM_VERSION}"
  VERSION "${ITERM_PRODUCT_VERSION}"
  CANDIDATE_VERSION "${ITERM_CANDIDATE_VERSION}"
  OUTPUT_DIR "${CMAKE_BINARY_DIR}/resource-inputs")
# spec: BUILD.md "Updates" -- the family updater, with upstream's icon (maintainer, 2026-11-08): its prebuilt
#       AppIcon.icns, which iterm_add_bundle has just extracted (INGREDIENTS.md "Deviations"); it restarts a
#       running iTerm2 through its post-update helper once a new version is installed.
mavericks_add_updater_app(
  PRODUCT iterm2
  PRODUCT_NAME "Mavericks iTerm2"
  ICON "${ITERM_COMPILED_RESOURCES_DIR}/AppIcon.icns"
  VERSION "${ITERM_PRODUCT_VERSION}"
  CONFIRM_TITLE "Mavericks iTerm2 is up to date"
  CONFIRM_BODY "iTerm2 restarts now; sessions that can be restored come back."
  POST_UPDATE_HELPER "/Applications/Mavericks iTerm2.app/Contents/MacOS/restart-for-update")
if(NOT MAVERICKS_UPDATER_BUNDLE_ID STREQUAL ITERM_UPDATER_BUNDLE_ID)
  message(FATAL_ERROR "the updater is ${MAVERICKS_UPDATER_BUNDLE_ID} but patch 0019 launches ${ITERM_UPDATER_BUNDLE_ID}")
endif()
# spec: BUILD.md "Updates" -- the updater ships with the app, so building the app builds it
add_dependencies(iTerm2-app ${MAVERICKS_UPDATER_TARGET})
