cmake_minimum_required(VERSION 3.22)
project(athena-leitor VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(POPPLER REQUIRED IMPORTED_TARGET poppler-qt6)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-leitor Athena.Leitor main.cpp documento.cpp documento.h pintor.h ../comum/unica.h ../comum/imprimir.h)
target_link_libraries(athena-leitor PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::WindowSystem PkgConfig::POPPLER)

install(TARGETS athena-leitor RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-leitor.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
