# spec: BUILD.md "Build evidence" -- driver tests: never part of the app, built only by the drivers target,
#       run by record-build.sh on native builds (CTest label "driver").
add_custom_target(drivers)
# spec: BUILD.md "Targets" -- the targets table names every driver its build runs (ITERM_TABLE_DRIVERS), each
#       tests/drivers/<name>-driver.m; the tmux drivers also take the fake session
if(NOT ITERM_TABLE_DRIVERS)
  message(FATAL_ERROR "${ITERM_TARGETS_FILE} names no ITERM_TABLE_DRIVERS")
endif()
foreach(d IN LISTS ITERM_TABLE_DRIVERS)
  set(extra "")
  if(d STREQUAL "smoke" OR d MATCHES "^tmux-")
    set(extra fake-tmux.m)
  endif()
  iterm_add_driver(${d} ${d}-driver.m ${extra})
endforeach()
# spec: INGREDIENTS.md "Conformance deviations" on-target:gui -- the table's window-server drivers are table
#       drivers, and build/pack-drivers.sh packs their names for the guest (build/run-packed-drivers.sh)
set(_iterm_ws "")
foreach(d IN LISTS ITERM_TABLE_WINDOW_SERVER_DRIVERS)
  if(NOT d IN_LIST ITERM_TABLE_DRIVERS)
    message(FATAL_ERROR "window-server driver ${d} is not a table driver (${ITERM_TARGETS_FILE})")
  endif()
  string(APPEND _iterm_ws "${d}\n")
endforeach()
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/window-server.txt" "${_iterm_ws}")
# spec: BUILD.md "Identity and coexistence" -- the migration driver needs a CFBundleName of its own, which a
#       bare executable reads from its __TEXT,__info_plist section
if(TARGET driver-support-migration)
  target_link_options(driver-support-migration PRIVATE
    "SHELL:-Wl,-sectcreate,__TEXT,__info_plist,${CMAKE_CURRENT_SOURCE_DIR}/support-migration-Info.plist")
endif()
# spec: README.md "Going back to 3.0.15" -- the upgrade drivers save and read settings in preferences domains and support
#       directories of their own, never the app's
# spec: BUILD.md "Acceptance on 10.9" -- driver-upgrade reads 3.0.15's settings from beside itself, here and in
#       the 10.9 guest's pack (build/pack-drivers.sh), which has no source checkout
if(TARGET driver-upgrade)
  file(COPY "${PROJECT_SOURCE_DIR}/tests/fixtures/upgrade-3.0.15" DESTINATION "${CMAKE_CURRENT_BINARY_DIR}")
endif()
foreach(d upgrade-fixture upgrade)
  if(TARGET driver-${d})
    target_link_options(driver-${d} PRIVATE
      "SHELL:-Wl,-sectcreate,__TEXT,__info_plist,${CMAKE_CURRENT_SOURCE_DIR}/${d}-Info.plist")
  endif()
endforeach()
# spec: SECURITY.md "The 3.2.9 candidate" -- the downloader finds its support directory by CFBundleName, so the
#       Python runtime driver has one of its own, never the app's
if(TARGET driver-python-runtime-unavailable)
  target_link_options(driver-python-runtime-unavailable PRIVATE
    "SHELL:-Wl,-sectcreate,__TEXT,__info_plist,${CMAKE_CURRENT_SOURCE_DIR}/python-runtime-unavailable-Info.plist")
endif()
# spec: BUILD.md "Resources and the bundle" -- the nib and view drivers load the nibs of the app this build assembled
foreach(t driver-nib-load driver-view-appearance)
  if(TARGET ${t})
    add_dependencies(${t} iTerm2-app)
    target_compile_definitions(${t} PRIVATE "ITERM_DRIVER_APP=\"${CMAKE_BINARY_DIR}/iTerm2.app\"")
  endif()
endforeach()
if(TARGET driver-nib-load)
  # spec: BUILD.md "Resources and the bundle" -- the app carries every nib the inputs' compiled manifest lists
  file(STRINGS "${ITERM_RESOURCES_DIR}/compiled.tsv" _iterm_compiled REGEX "^[^\t]*\t[^\t]*\.nib\t")
  list(LENGTH _iterm_compiled _iterm_nib_count)
  target_compile_definitions(driver-nib-load PRIVATE "ITERM_DRIVER_NIB_COUNT=${_iterm_nib_count}")
endif()
if(TARGET driver-voiceover)
  # spec: candidates/README.md -- 3.0.15's VoiceOver attribute rows, recorded by this driver on the 3.0.15 build
  target_compile_definitions(driver-voiceover PRIVATE "ITERM_DRIVER_FIXTURE=\"${PROJECT_SOURCE_DIR}/tests/fixtures/voiceover-3.0.15.tsv\"")
endif()
# spec: SMOKE.md check 5 -- a bare executable's main bundle is its own directory, so image_decoder and its
#       sandbox profile go beside the driver, as they sit in the app's Resources
if(TARGET driver-image-decoder)
  add_dependencies(driver-image-decoder image_decoder)
  target_compile_definitions(driver-image-decoder PRIVATE "ITERM_DRIVER_PNG=\"${ITERM_SOURCE_DIR}/images/BigArrow.png\"")
  add_custom_command(TARGET driver-image-decoder POST_BUILD
    COMMAND "${CMAKE_COMMAND}" -E copy "$<TARGET_FILE:image_decoder>" "$<TARGET_FILE_DIR:driver-image-decoder>/image_decoder"
    COMMAND "${CMAKE_COMMAND}" -E copy "${ITERM_SOURCE_DIR}/OtherResources/image_decoder.sb"
            "$<TARGET_FILE_DIR:driver-image-decoder>/image_decoder.sb")
endif()
