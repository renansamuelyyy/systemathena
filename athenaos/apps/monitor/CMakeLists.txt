cmake_minimum_required(VERSION 3.22)
project(athena-monitor VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6WindowSystem REQUIRED)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-monitor Athena.Monitor main.cpp monitor.cpp monitor.h coletor.cpp coletor.h ../comum/unica.h)
target_link_libraries(athena-monitor PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::ConfigCore KF6::Service KF6::WindowSystem)

install(TARGETS athena-monitor RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-monitor.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
