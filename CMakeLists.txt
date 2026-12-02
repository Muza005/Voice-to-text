cmake_minimum_required(VERSION 3.25)

# The release workflow passes the version from the git tag (v0.2.0 -> 0.2.0); local builds use the default.
set(VT_RELEASE_VERSION "" CACHE STRING "App version from the release tag")
if(VT_RELEASE_VERSION)
    set(VT_APP_VERSION ${VT_RELEASE_VERSION})
else()
    set(VT_APP_VERSION 0.1.0)
endif()
project(VoiceToText VERSION ${VT_APP_VERSION} DESCRIPTION "Voice to text" LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

option(VT_BUILD_TESTS "Build unit tests" ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 Sql Network Svg Multimedia LinguistTools)
if(UNIX AND NOT APPLE)
    find_package(Qt6 REQUIRED COMPONENTS DBus)
endif()
# Qt 6.9+ ships private modules as separate packages; 6.8 defines Qt6::GuiPrivate with Gui.
if(NOT TARGET Qt6::GuiPrivate)
    find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)
endif()
qt_standard_project_setup(REQUIRES 6.8 I18N_TRANSLATED_LANGUAGES ru)

# Secret storage: QtKeychain covers Windows Credential Manager, KWallet and libsecret.
find_package(Qt6Keychain QUIET)
if(NOT Qt6Keychain_FOUND)
    include(FetchContent)
    set(BUILD_WITH_QT6 ON CACHE BOOL "" FORCE)
    set(BUILD_TRANSLATIONS OFF CACHE BOOL "" FORCE)
    set(BUILD_TEST_APPLICATION OFF CACHE BOOL "" FORCE)
    set(BUILD_SHARED_LIBS_SAVED ${BUILD_SHARED_LIBS})
    set(BUILD_SHARED_LIBS OFF)
    FetchContent_Declare(qtkeychain
        GIT_REPOSITORY https://github.com/frankosterfeld/qtkeychain.git
        GIT_TAG 0.15.0)
    # Its own tests need a running password store, which build machines lack.
    set(BUILD_TESTING OFF)
    FetchContent_MakeAvailable(qtkeychain)
    unset(BUILD_TESTING)
    set(BUILD_SHARED_LIBS ${BUILD_SHARED_LIBS_SAVED})
    add_library(Qt6Keychain::Qt6Keychain ALIAS qt6keychain)
endif()

# Opus compresses speech about 30 times against WAV (SPEC 5). System library when there is one.
find_package(PkgConfig QUIET)
if(PkgConfig_FOUND)
    pkg_check_modules(OPUS IMPORTED_TARGET opus)
endif()
if(OPUS_FOUND)
    add_library(vt_opus ALIAS PkgConfig::OPUS)
else()
    include(FetchContent)
    set(OPUS_BUILD_TESTING OFF CACHE BOOL "" FORCE)
    set(OPUS_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
    set(OPUS_INSTALL_PKG_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
    set(OPUS_INSTALL_CMAKE_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
    set(BUILD_SHARED_LIBS_SAVED ${BUILD_SHARED_LIBS})
    set(BUILD_SHARED_LIBS OFF)
    FetchContent_Declare(opus
        GIT_REPOSITORY https://github.com/xiph/opus.git
        GIT_TAG v1.5.2)
    FetchContent_MakeAvailable(opus)
    set(BUILD_SHARED_LIBS ${BUILD_SHARED_LIBS_SAVED})
    add_library(vt_opus ALIAS opus)
endif()

include(GNUInstallDirs)
add_subdirectory(src)

if(VT_BUILD_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()
