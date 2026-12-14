cmake_minimum_required(VERSION 3.22)
project(athena-criptografia VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick Concurrent DBus)
find_package(OpenSSL REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(ARGON2 REQUIRED IMPORTED_TARGET libargon2)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-criptografia Athena.Criptografia main.cpp cofres.cpp cofres.h forte.cpp forte.h pecas.cpp pecas.h fortes.cpp fortes.h vigia.cpp vigia.h rastros.cpp rastros.h teste.cpp)

target_link_libraries(athena-criptografia PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Concurrent Qt6::DBus KF6::ConfigCore KF6::WindowSystem OpenSSL::Crypto PkgConfig::ARGON2)

include(GNUInstallDirs)
install(TARGETS athena-criptografia RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-criptografia.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
