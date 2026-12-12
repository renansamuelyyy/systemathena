cmake_minimum_required(VERSION 3.22)
project(athena-gravador VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick Multimedia DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
# o app em si não carrega o Qt Multimedia: ele fica na biblioteca abaixo, aberta depois que a janela aparece
athena_app(athena-gravador Athena.Gravador main.cpp gravador.cpp gravador.h midia.h)
target_compile_definitions(athena-gravador PRIVATE ATHENA_LIB="${CMAKE_INSTALL_FULL_LIBDIR}/athena")
target_link_libraries(athena-gravador PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::WindowSystem)

add_library(athena-gravador-midia MODULE midia.cpp midia.h)
target_link_libraries(athena-gravador-midia PRIVATE Qt6::Core Qt6::Multimedia)
set_target_properties(athena-gravador-midia PROPERTIES PREFIX "lib")

install(TARGETS athena-gravador RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(TARGETS athena-gravador-midia LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}/athena)
install(FILES athena-gravador.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
