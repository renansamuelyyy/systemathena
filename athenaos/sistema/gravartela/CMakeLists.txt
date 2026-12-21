cmake_minimum_required(VERSION 3.22)
project(athena-gravar-tela LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui DBus Concurrent)
find_package(KPipeWire REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(AV REQUIRED IMPORTED_TARGET libavformat libavcodec libavutil libswscale)
pkg_check_modules(WL REQUIRED IMPORTED_TARGET wayland-client)
pkg_get_variable(PROTOCOLOS plasma-wayland-protocols pkgdatadir)
find_file(XML_CAST zkde-screencast-unstable-v1.xml PATHS ${PROTOCOLOS} /usr/share/plasma-wayland-protocols PATH_SUFFIXES . protocols REQUIRED)
find_program(SCANNER wayland-scanner REQUIRED)
add_custom_command(OUTPUT zkde-screencast-unstable-v1-client-protocol.h zkde-screencast-unstable-v1-protocol.c
    COMMAND ${SCANNER} client-header ${XML_CAST} zkde-screencast-unstable-v1-client-protocol.h
    COMMAND ${SCANNER} private-code ${XML_CAST} zkde-screencast-unstable-v1-protocol.c
    DEPENDS ${XML_CAST})
add_executable(athena-gravar-tela gravartela.cpp tela.h juntar.h
    ${CMAKE_CURRENT_BINARY_DIR}/zkde-screencast-unstable-v1-client-protocol.h ${CMAKE_CURRENT_BINARY_DIR}/zkde-screencast-unstable-v1-protocol.c)
target_include_directories(athena-gravar-tela PRIVATE ${CMAKE_CURRENT_BINARY_DIR} ${CMAKE_CURRENT_SOURCE_DIR}/../../apps/comum)
target_link_libraries(athena-gravar-tela PRIVATE Qt6::Core Qt6::Gui Qt6::DBus Qt6::Concurrent K::KPipeWireRecord PkgConfig::AV PkgConfig::WL)
install(TARGETS athena-gravar-tela RUNTIME DESTINATION bin)
install(FILES athena-gravar-tela.desktop DESTINATION share/applications)
