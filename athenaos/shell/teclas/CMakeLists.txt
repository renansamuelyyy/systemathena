cmake_minimum_required(VERSION 3.22)
project(athena-teclas VERSION 1.0 LANGUAGES CXX)

# Extensão do KWin: "Teclas lentas" e "Mover o ponteiro com o teclado numérico" (Acessibilidade). O KWin 6.3 já traz as teclas de
# aderência e as repetidas, mas não estas duas. Se a versão do KWin mudar, ele não carrega a extensão antiga (nunca trava).
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(BUILD_SHARED_LIBS ON)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
set(QT_MAJOR_VERSION 6)
include(KDEInstallDirs6)
find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Quick OpenGL)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config WindowSystem)
find_package(KWin REQUIRED)
kcoreaddons_add_plugin(athena_teclas SOURCES teclas.cpp INSTALL_NAMESPACE "kwin/plugins")
target_link_libraries(athena_teclas PRIVATE Qt6::Core Qt6::Gui KF6::ConfigCore KF6::CoreAddons KWin::kwin)
set_target_properties(athena_teclas PROPERTIES PREFIX "" OUTPUT_NAME athena_teclas)
