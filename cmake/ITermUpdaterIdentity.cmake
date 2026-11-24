# ITermUpdaterIdentity.cmake -- ITERM_UPDATER_BUNDLE_ID and ITERM_RELEASES_URL, from shipyard's product registry,
# for the product build and the census alike. Include it after find_package(MavericksShipyard) and include(Mavericks).
# spec: BUILD.md "Updates" -- Check for Updates launches the family updater; its bundle id is derived only by
#       shipyard's registry, never written here.
execute_process(COMMAND sh "${MAVERICKS_SHARED_DIR}/scripts/product-name.sh" updater-bundle-id iterm2
  OUTPUT_VARIABLE ITERM_UPDATER_BUNDLE_ID OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE _iterm_rc)
if(NOT _iterm_rc EQUAL 0)
  message(FATAL_ERROR "shipyard's registry does not answer for iterm2 (product-name.sh exited ${_iterm_rc}): install a shipyard that registers it")
endif()
execute_process(COMMAND sh "${MAVERICKS_SHARED_DIR}/scripts/product-name.sh" repo iterm2
  OUTPUT_VARIABLE _iterm_repo OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE _iterm_rc)
if(NOT _iterm_rc EQUAL 0)
  message(FATAL_ERROR "shipyard's registry names no repository for iterm2 (product-name.sh exited ${_iterm_rc})")
endif()
set(ITERM_RELEASES_URL "https://github.com/Mavergreen/${_iterm_repo}/releases")
