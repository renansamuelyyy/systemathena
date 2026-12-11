cmake_minimum_required(VERSION 3.22)
project(athena-mensagens VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick QuickShapes)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6KIO REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-mensagens Athena.Mensagens main.cpp historico.cpp historico.h)

target_link_libraries(athena-mensagens PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickShapes
    KF6::ConfigCore KF6::WindowSystem KF6::Service KF6::KIOGui)

include(GNUInstallDirs)
install(TARGETS athena-mensagens RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-mensagens.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
