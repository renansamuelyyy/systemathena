cmake_minimum_required(VERSION 3.22)
project(athena-musica VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(MPV REQUIRED IMPORTED_TARGET mpv)
pkg_check_modules(TAGLIB REQUIRED IMPORTED_TARGET taglib)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-musica Athena.Musica main.cpp acervo.cpp acervo.h tocador.cpp tocador.h capas.cpp capas.h mpris.h ../comum/unica.h)
target_link_libraries(athena-musica PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::WindowSystem PkgConfig::MPV PkgConfig::TAGLIB)

install(TARGETS athena-musica RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-musica.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
