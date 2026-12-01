# Project-level configuration.
cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "unvisited")
# The unique GTK application identifier for this application. See:
# https://wiki.gnome.org/HowDoI/ChooseApplicationID
set(APPLICATION_ID "gianfrid.unvisited")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(SET CMP0063 NEW)

# Load bundled libraries from the lib/ directory relative to the binary.
set(CMAKE_INSTALL_RPATH "$ORIGIN/lib")

# Root filesystem for cross-building.
if(FLUTTER_TARGET_PLATFORM_SYSROOT)
  set(CMAKE_SYSROOT ${FLUTTER_TARGET_PLATFORM_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
  set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
endif()

# Define build configuration options.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE "Debug" CACHE
    STRING "Flutter build mode" FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
    "Debug" "Profile" "Release")
endif()

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_14)
  target_compile_options(${TARGET} PRIVATE -Wall -Werror)
  target_compile_options(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
  target_compile_definitions(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:NDEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# System-level dependencies.
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK REQUIRED IMPORTED_TARGET gtk+-3.0)

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# Only the install-generated bundle's copy of the executable will launch
# correctly, since the resources must in the right relative locations. To avoid
# people trying to run the unbundled copy, put it in a subdirectory instead of
# the default top-level location.
set_target_properties(${BINARY_NAME}
  PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/intermediates_do_not_run"
)


# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)


# === Installation ===
# By default, "installing" just makes a relocatable bundle in the build
# directory.
set(BUILD_BUNDLE_DIR "${PROJECT_BINARY_DIR}/bundle")
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

# Start with a clean build bundle directory every time.
install(CODE "
  file(REMOVE_RECURSE \"${BUILD_BUNDLE_DIR}/\")
  " COMPONENT Runtime)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}/lib")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

foreach(bundled_library ${PLUGIN_BUNDLED_LIBRARIES})
  install(FILES "${bundled_library}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endforeach(bundled_library)

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/linux/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Window/taskbar icon: the runner loads it from data/icons/ next to the
# bundle (see my_application.cc). Generated from assets/icon/icon.svg by
# `dart tool/make_icons.dart`.
install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/icons/"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}/icons"
  COMPONENT Runtime)

# Freedesktop identity: the session resolves the running window's icon by
# matching the application id (gianfrid.unvisited, see my_application.cc)
# against a .desktop file. There is no per-window mechanism on Wayland at
# all (GTK's backend ignores the GTK window icon there), so the entry is
# what the dash and taskbar resolve this app by. It lands in the user's
# XDG dirs — a dev checkout has no system install of its own — and is
# refreshed with every bundle install so the entry tracks the bundle.
# Exec must resolve to an existing program: GLib refuses to load a
# desktop entry whose Exec does not (a bare name off PATH reads as
# dead), and GNOME then shows no icon at all — so the install rewrites
# the entry's placeholder Exec to the built bundle binary.
# Opt out (CI, package builds): -DINSTALL_DESKTOP_FILES=OFF.
option(INSTALL_DESKTOP_FILES
  "Install the desktop entry and hicolor icon into the user's XDG data dirs" ON)
if(INSTALL_DESKTOP_FILES AND DEFINED ENV{HOME})
  install(CODE "
    file(READ \"${CMAKE_CURRENT_SOURCE_DIR}/gianfrid.unvisited.desktop\" _entry)
    string(REPLACE \"Exec=unvisited\" \"Exec=${BUILD_BUNDLE_DIR}/unvisited\" _entry \"\${_entry}\")
    string(FIND \"\${_entry}\" \"${BUILD_BUNDLE_DIR}/unvisited\" _exec_at)
    if(_exec_at LESS 0)
      message(FATAL_ERROR \"gianfrid.unvisited.desktop: the Exec placeholder is gone - update the install rewrite\")
    endif()
    file(WRITE \"\$ENV{HOME}/.local/share/applications/gianfrid.unvisited.desktop\" \"\${_entry}\")
    # file(WRITE) truncates an existing file without touching its mode,
    # so normalize: a stale 0600 entry from an older install reads 644.
    file(CHMOD \"\$ENV{HOME}/.local/share/applications/gianfrid.unvisited.desktop\"
      FILE_PERMISSIONS OWNER_READ OWNER_WRITE GROUP_READ WORLD_READ)
    set(_hicolor \"\$ENV{HOME}/.local/share/icons/hicolor/256x256/apps\")
    file(COPY \"${CMAKE_CURRENT_SOURCE_DIR}/icons/256x256.png\" DESTINATION \"\${_hicolor}\")
    file(RENAME \"\${_hicolor}/256x256.png\" \"\${_hicolor}/unvisited.png\")
  " COMPONENT Runtime)
endif()

# Install the AOT library on non-Debug builds only.
if(NOT CMAKE_BUILD_TYPE MATCHES "Debug")
  install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()
