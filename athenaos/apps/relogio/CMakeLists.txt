cmake_minimum_required(VERSION 3.22)
project(athena-relogio VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick Multimedia)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
include(GNUInstallDirs)
athena_app(athena-relogio Athena.Relogio main.cpp relogio.cpp relogio.h)
target_compile_definitions(athena-relogio PRIVATE ATHENA_LIB="${CMAKE_INSTALL_FULL_LIBDIR}/athena")
target_link_libraries(athena-relogio PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick KF6::ConfigCore KF6::WindowSystem)

# o som do alarme numa biblioteca à parte: o Relógio abre sem o Qt Multimedia
add_library(athena-relogio-toque MODULE toque.cpp)
target_link_libraries(athena-relogio-toque PRIVATE Qt6::Core Qt6::Multimedia)
set_target_properties(athena-relogio-toque PROPERTIES PREFIX "lib")

install(TARGETS athena-relogio RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(TARGETS athena-relogio-toque LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}/athena)
install(FILES athena-relogio.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
