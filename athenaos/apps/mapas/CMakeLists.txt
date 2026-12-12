cmake_minimum_required(VERSION 3.22)
project(athena-mapas VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-mapas Athena.Mapas main.cpp)

target_link_libraries(athena-mapas PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick KF6::ConfigCore KF6::WindowSystem)

include(GNUInstallDirs)
install(TARGETS athena-mapas RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-mapas.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
