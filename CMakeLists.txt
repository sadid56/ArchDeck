cmake_minimum_required(VERSION 3.22)

set(ARCHDECK_VERSION "1.0.6" CACHE STRING "ArchDeck package version")
project(archdeck VERSION ${ARCHDECK_VERSION} LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(ECM 6.0.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMSetupVersion)
include(FeatureSummary)

remove_definitions(
    -DQT_NO_KEYWORDS
    -DQT_NO_CAST_FROM_ASCII
    -DQT_NO_CAST_TO_ASCII
    -DQT_USE_QSTRINGBUILDER
)

find_package(PkgConfig REQUIRED)
pkg_check_modules(TERMINAL REQUIRED IMPORTED_TARGET qtermwidget6)
pkg_check_modules(ALPM REQUIRED IMPORTED_TARGET libalpm)

find_package(Qt6 REQUIRED COMPONENTS
    Core
    Gui
    Quick
    Qml
    QuickControls2
    Widgets
    DBus
    Svg
    Concurrent
    Network
)

find_package(KF6 REQUIRED COMPONENTS
    Kirigami
    CoreAddons
    I18n
    Package
    Auth
    StatusNotifierItem
    WindowSystem
)

qt_add_executable(archdeck src/main.cpp)
qt_add_resources(archdeck "archdeck_icons"
    PREFIX "/icons"
    BASE "assets/icon"
    FILES
        assets/icon/archdeck_icon.svg
        assets/icon/archdeck_icon.png
        assets/icon/archdeck_tray.svg
)
target_compile_definitions(archdeck PRIVATE
    ARCHDECK_VERSION="${PROJECT_VERSION}"
    ARCHDECK_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
)
add_library(archdeck-core STATIC
    src/core/PackageItem.h
    src/core/PackageItem.cpp
    src/core/PackageListModel.h
    src/core/PackageListModel.cpp
    src/core/ShellRunner.h
    src/core/ShellRunner.cpp
    src/core/SettingsManager.h
    src/core/SettingsManager.cpp
    src/core/ErrorLogModel.h
    src/core/ErrorLogModel.cpp
    src/core/AppController.h
    src/core/AppController.cpp
    src/services/AlpmService.h
    src/services/AlpmService.cpp
    src/services/AurService.h
    src/services/AurService.cpp
    src/services/FlatpakService.h
    src/services/FlatpakService.cpp
    src/services/AppImageService.h
    src/services/AppImageService.cpp
    src/services/TarballService.h
    src/services/TarballService.cpp
    src/services/FirmwareService.h
    src/services/FirmwareService.cpp
    src/services/KdeWidgetsService.h
    src/services/KdeWidgetsService.cpp
    src/services/MaintenanceService.h
    src/services/MaintenanceService.cpp
    src/services/SecurityService.h
    src/services/SecurityService.cpp
)

qt_add_qml_module(archdeck
    URI org.archdeck
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml
    QML_FILES
        src/qml/Main.qml
        src/qml/components/PackageCard.qml
        src/qml/components/PackageDetailsDialog.qml
        src/qml/components/RemovalRiskDialog.qml
        src/qml/components/SettingsSection.qml
        src/qml/components/SourceFilterBar.qml
        src/qml/pages/ExplorePage.qml
        src/qml/pages/InstalledPage.qml
        src/qml/pages/UpdatesPage.qml
        src/qml/pages/LocalInstallerPage.qml
        src/qml/pages/WidgetsPage.qml
        src/qml/pages/MaintenancePage.qml
        src/qml/pages/SecurityPage.qml
        src/qml/pages/ErrorLogsPage.qml
        src/qml/pages/SettingsPage.qml
)

target_include_directories(archdeck-core PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src
)

target_link_libraries(archdeck PRIVATE archdeck-core)
target_link_libraries(archdeck-core PUBLIC
    Qt6::Core
    Qt6::Gui
    Qt6::Widgets
    Qt6::Quick
    Qt6::Qml
    Qt6::QuickControls2
    Qt6::DBus
    Qt6::Svg
    Qt6::Concurrent
    Qt6::Network
    KF6::Kirigami
    KF6::CoreAddons
    KF6::I18n
    KF6::Package
    KF6::AuthCore
    KF6::StatusNotifierItem
    KF6::WindowSystem
    PkgConfig::TERMINAL
    PkgConfig::ALPM
)
if(TARGET KF6::I18nQml)
    target_link_libraries(archdeck-core PUBLIC KF6::I18nQml)
endif()

# KAuth Polkit Helper for privileged pacman / maintenance operations
add_executable(archdeck-auth-helper
    src/auth/AuthHelper.h
    src/auth/AuthHelper.cpp
)

target_link_libraries(archdeck-auth-helper PRIVATE
    Qt6::Core
    KF6::AuthCore
)

install(TARGETS archdeck ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(TARGETS archdeck-auth-helper DESTINATION ${KAUTH_HELPER_INSTALL_DIR})
kauth_install_helper_files(archdeck-auth-helper org.archdeck.auth root)
kauth_install_actions(org.archdeck.auth packaging/arch/org.archdeck.auth.actions)

install(FILES packaging/arch/archdeck.desktop DESTINATION ${KDE_INSTALL_APPDIR})
install(FILES assets/icon/archdeck_icon.svg DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor/scalable/apps RENAME archdeck.svg)
install(FILES assets/icon/archdeck_icon.png DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor/256x256/apps RENAME archdeck.png)

feature_summary(WHAT ALL FATAL_ON_MISSING_REQUIRED_PACKAGES)

include(CTest)
if(BUILD_TESTING)
    add_executable(archdeck-safety-test tests/safety.cpp)
    target_link_libraries(archdeck-safety-test PRIVATE archdeck-core)
    add_test(NAME safety COMMAND archdeck-safety-test)
    add_executable(archdeck-pages-test tests/pages.cpp)
    target_link_libraries(archdeck-pages-test PRIVATE archdeck-core)
    add_test(NAME pages COMMAND archdeck-pages-test ${CMAKE_CURRENT_SOURCE_DIR}/src/qml/Main.qml)
    set_tests_properties(safety pages PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
endif()
