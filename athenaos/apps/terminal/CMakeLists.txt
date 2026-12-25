cmake_minimum_required(VERSION 3.22)
project(athena-terminal VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.7 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(VTERM REQUIRED IMPORTED_TARGET vterm)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-terminal Athena.Terminal main.cpp gerente.h tela.cpp tela.h caixas.h ../comum/unica.h)
target_link_libraries(athena-terminal PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::WindowSystem PkgConfig::VTERM util)

install(TARGETS athena-terminal RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-terminal.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
