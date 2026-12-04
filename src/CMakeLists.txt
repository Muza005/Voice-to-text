# Logic without UI: settings, storage, OpenAI, platform, springs. Tested in tests/.
add_library(vtcore STATIC
    core/AppSettings.cpp core/AppSettings.h
    infra/Database.cpp infra/Database.h
    infra/KeyChecker.cpp infra/KeyChecker.h
    infra/SecretStore.cpp infra/SecretStore.h
    platform/Autostart.cpp platform/Autostart.h
    platform/SystemInfo.cpp platform/SystemInfo.h
    motion/SpringMath.h
    motion/Spring.cpp motion/Spring.h
    motion/MotionClock.cpp motion/MotionClock.h
    audio/Dsp.cpp audio/Dsp.h
    audio/OggOpusEncoder.cpp audio/OggOpusEncoder.h
    audio/MicCapture.cpp audio/MicCapture.h
    audio/AudioFileReader.cpp audio/AudioFileReader.h
    infra/Transcriber.cpp infra/Transcriber.h
    dictation/ChunkStore.cpp dictation/ChunkStore.h
    dictation/Dictation.cpp dictation/Dictation.h
    platform/Hotkeys.cpp platform/Hotkeys.h
    text/TextTools.cpp text/TextTools.h
    text/TextJob.cpp text/TextJob.h
    infra/TextClient.cpp infra/TextClient.h
    infra/Store.cpp infra/Store.h
    history/History.cpp history/History.h
    history/HistoryModel.cpp history/HistoryModel.h
    update/Updater.cpp update/Updater.h
    files/FileBrowser.cpp files/FileBrowser.h
)
if(WIN32)
    target_sources(vtcore PRIVATE platform/HotkeysWin.cpp)
    target_link_libraries(vtcore PRIVATE user32)
else()
    target_sources(vtcore PRIVATE platform/HotkeysLinux.cpp)
    target_link_libraries(vtcore PUBLIC Qt6::DBus)
endif()
set_target_properties(vtcore PROPERTIES AUTOMOC ON)
target_include_directories(vtcore PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(vtcore PUBLIC Qt6::Core Qt6::Sql Qt6::Network Qt6::Multimedia PRIVATE Qt6Keychain::Qt6Keychain vt_opus)
if(MSVC)
    target_compile_options(vtcore PUBLIC /W4 /utf-8)
else()
    target_compile_options(vtcore PUBLIC -Wall -Wextra -Wpedantic)
endif()

qt_add_executable(voicetotext WIN32
    app/main.cpp
    app/AppController.cpp app/AppController.h
    app/IconProvider.cpp app/IconProvider.h
    app/SingleInstance.cpp app/SingleInstance.h
    app/Overlay.cpp app/Overlay.h
    app/LayerShell.h
    app/EdgeWatch.cpp app/EdgeWatch.h
    app/EdgeController.cpp app/EdgeController.h
    app/AnimIcon.cpp app/AnimIcon.h
    app/GooItem.cpp app/GooItem.h
    app/DustItem.cpp app/DustItem.h
    app/SphereItem.cpp app/SphereItem.h
)
target_compile_definitions(voicetotext PRIVATE VT_VERSION="${PROJECT_VERSION}")
# QML_ELEMENT types in app/ (LineHeight in AnimIcon.h): the generated registration includes them by file name
target_include_directories(voicetotext PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/app)
target_link_libraries(voicetotext PRIVATE vtcore
    Qt6::Gui Qt6::GuiPrivate Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Svg Qt6::Multimedia)


file(GLOB vt_icons RELATIVE ${CMAKE_SOURCE_DIR}/resources ${CMAKE_SOURCE_DIR}/resources/icons/lucide/*.svg)
qt_add_resources(voicetotext assets
    PREFIX /
    BASE ${CMAKE_SOURCE_DIR}/resources
    FILES
        ${CMAKE_SOURCE_DIR}/resources/icons/app.svg
        ${CMAKE_SOURCE_DIR}/resources/icons/app-rec.svg
        ${CMAKE_SOURCE_DIR}/resources/fonts/Onest.ttf
        ${CMAKE_SOURCE_DIR}/resources/sounds/start.wav
        ${CMAKE_SOURCE_DIR}/resources/sounds/stop.wav
        ${CMAKE_SOURCE_DIR}/resources/motion/icons.json
)
foreach(icon IN LISTS vt_icons)
    list(APPEND vt_icon_files ${CMAKE_SOURCE_DIR}/resources/${icon})
endforeach()
qt_add_resources(voicetotext lucide PREFIX / BASE ${CMAKE_SOURCE_DIR}/resources FILES ${vt_icon_files})

set_source_files_properties(ui/qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(voicetotext
    URI VoiceToText
    VERSION 1.0
    QML_FILES
        ui/qml/Main.qml
        ui/qml/Theme.qml
        ui/qml/Icon.qml
        ui/qml/IconButton.qml
        ui/qml/Seg.qml
        ui/qml/ToggleSwitch.qml
        ui/qml/PrimaryButton.qml
        ui/qml/MainPage.qml
        ui/qml/SettingsPage.qml
        ui/qml/SettingRow.qml
        ui/qml/Notice.qml
        ui/qml/VoiceWave.qml
        ui/qml/RecBar.qml
        ui/qml/Dropdown.qml
        ui/qml/Indicator.qml
        ui/qml/HotkeyRow.qml
        ui/qml/ModeBar.qml
        ui/qml/ResultPane.qml
        ui/qml/LangPill.qml
        ui/qml/ThinScrollBar.qml
        ui/qml/TagFold.qml
        ui/qml/HoldButton.qml
        ui/qml/CopyButton.qml
        ui/qml/DateRangePopup.qml
        ui/qml/HistoryPage.qml
        ui/qml/HistoryCard.qml
        ui/qml/TagEditor.qml
        ui/qml/Tick.qml
        ui/qml/SideNav.qml
        ui/qml/KeyField.qml
        ui/qml/UsageCard.qml
        ui/qml/EdgePanel.qml
        ui/qml/EdgeSettings.qml
        ui/qml/UpdateDialog.qml
        ui/qml/DrawCheck.qml
        ui/qml/CopyGlyph.qml
        ui/qml/WaveText.qml
        ui/qml/JellySlider.qml
        ui/qml/FileDrop.qml
        ui/qml/GlassFileDialog.qml
        ui/qml/Toasts.qml
        ui/qml/SpringMenu.qml
        ui/qml/PressBehavior.qml
        ui/qml/RecPulse.qml
        ui/qml/RollText.qml
        ui/qml/EdgeFade.qml
)

qt_add_translations(voicetotext
    TS_FILE_DIR ${CMAKE_SOURCE_DIR}/translations
    TS_FILE_BASE voicetotext
    RESOURCE_PREFIX /i18n
    LUPDATE_OPTIONS -no-obsolete)

install(TARGETS voicetotext BUNDLE DESTINATION . RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
if(UNIX AND NOT APPLE)
    install(FILES ${CMAKE_SOURCE_DIR}/packaging/linux/voicetotext.desktop DESTINATION share/applications)
    install(FILES ${CMAKE_SOURCE_DIR}/resources/icons/app.svg DESTINATION share/icons/hicolor/scalable/apps RENAME voicetotext.svg)
endif()
