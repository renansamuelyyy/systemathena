cmake_minimum_required(VERSION 3.22)
project(athena-notas VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(OpenSSL REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(ARGON2 REQUIRED IMPORTED_TARGET libargon2)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-notas Athena.Notas main.cpp documento.cpp documento.h notas.cpp notas.h desenho.h voz.h ../comum/unica.h ../comum/imprimir.h ../criptografia/forte.cpp ../criptografia/forte.h)
target_compile_definitions(athena-notas PRIVATE ATHENA_LIB="${CMAKE_INSTALL_FULL_LIBDIR}/athena")
target_link_libraries(athena-notas PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::WindowSystem OpenSSL::Crypto PkgConfig::ARGON2)

install(TARGETS athena-notas RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-notas.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
