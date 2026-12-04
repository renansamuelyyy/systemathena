cmake_minimum_required(VERSION 3.20)
project(athena-decoracao LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(QT_MAJOR_VERSION 6)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs6)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
find_package(Qt6 REQUIRED COMPONENTS Core Gui)
find_package(KF6 REQUIRED COMPONENTS CoreAddons)
find_package(KDecoration3 REQUIRED)

# o KWin recorta os cantos de baixo da janela quando a decoração informa o raio (KDecoration3 recente)
include(CheckCXXSourceCompiles)
set(CMAKE_REQUIRED_LIBRARIES KDecoration3::KDecoration Qt6::Core Qt6::Gui)
set(CMAKE_REQUIRED_FLAGS -fPIC)
check_cxx_source_compiles("
#include <KDecoration3/Decoration>
struct D : KDecoration3::Decoration { void t() { setBorderRadius(KDecoration3::BorderRadius(22)); } };
int main() { return 0; }" ATHENA_TEM_RAIO)

kcoreaddons_add_plugin(org.athena.decoracao SOURCES decoracao.cpp INSTALL_NAMESPACE "org.kde.kdecoration3")
if(ATHENA_TEM_RAIO)
  target_compile_definitions(org.athena.decoracao PRIVATE ATHENA_TEM_RAIO=1)
endif()
target_link_libraries(org.athena.decoracao PRIVATE KDecoration3::KDecoration KF6::CoreAddons Qt6::Gui)

message(STATUS "ATHENA plugindir: ${KDE_INSTALL_PLUGINDIR}")
