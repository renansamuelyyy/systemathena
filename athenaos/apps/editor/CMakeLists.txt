cmake_minimum_required(VERSION 3.22)
project(athena-editor VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6SyntaxHighlighting REQUIRED)
find_package(KF6Sonnet REQUIRED)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-editor Athena.Editor main.cpp editor.cpp editor.h ../comum/unica.h ../comum/imprimir.h)
target_link_libraries(athena-editor PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::WindowSystem KF6::SyntaxHighlighting KF6::SonnetCore)

install(TARGETS athena-editor RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-editor.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
