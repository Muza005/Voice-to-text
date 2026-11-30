cmake_minimum_required(VERSION 3.25)

project(VoiceToText VERSION 0.1.0 DESCRIPTION "Voice to text" LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

option(VT_BUILD_TESTS "Build unit tests" ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 Sql Network Svg LinguistTools)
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

include(GNUInstallDirs)
add_subdirectory(src)

if(VT_BUILD_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()
