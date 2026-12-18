cmake_minimum_required(VERSION 3.20)
project(superscroll CXX)
set(CMAKE_CXX_STANDARD 23)
find_package(ECM REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Quick DBus)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config WindowSystem)
include(KDEInstallDirs)
include(KDECMakeSettings)
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
# Not find_package(KWin): its config demands Vulkan headers that this plugin
# never uses. Link the library directly instead.
kcoreaddons_add_plugin(superscroll SOURCES superscroll.cpp INSTALL_NAMESPACE "kwin/effects/plugins")
find_path(KWIN_INCLUDE_DIR effect/effect.h PATH_SUFFIXES kwin REQUIRED)
find_library(KWIN_LIBRARY kwin REQUIRED)
target_include_directories(superscroll PRIVATE ${KWIN_INCLUDE_DIR})
target_link_libraries(superscroll ${KWIN_LIBRARY} Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Quick Qt6::DBus
                      KF6::CoreAddons KF6::ConfigCore KF6::WindowSystem)
