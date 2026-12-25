cmake_minimum_required(VERSION 3.22)
project(athena-loja VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus Network Sql)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(packagekitqt6 REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(FLATPAK REQUIRED IMPORTED_TARGET flatpak)
pkg_check_modules(YAML REQUIRED IMPORTED_TARGET yaml-0.1)
pkg_check_modules(ZLIB REQUIRED IMPORTED_TARGET zlib)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-loja Athena.Loja main.cpp catalogo.cpp catalogo.h motor.cpp motor.h pacotes.h medidas.h ../comum/unica.h)
target_link_libraries(athena-loja PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus Qt6::Network Qt6::Sql KF6::ConfigCore KF6::WindowSystem PK::packagekitqt6 PkgConfig::FLATPAK)

# faz o arquivo do catálogo (programa à parte: roda, grava e sai)
add_executable(athena-loja-indice indice/main.cpp)
target_link_libraries(athena-loja-indice PRIVATE Qt6::Core Qt6::Sql PkgConfig::YAML PkgConfig::ZLIB)

install(TARGETS athena-loja athena-loja-indice RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-loja.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES ../../loja/textos.txt DESTINATION ${CMAKE_INSTALL_DATADIR}/athena/loja)
