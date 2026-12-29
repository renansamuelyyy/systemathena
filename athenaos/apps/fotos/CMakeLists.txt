cmake_minimum_required(VERSION 3.22)
project(athena-fotos VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus Concurrent)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(AV REQUIRED IMPORTED_TARGET libavformat libavcodec libavutil libswscale)
include(GNUInstallDirs)

qt_standard_project_setup(REQUIRES 6.6)
include(${CMAKE_CURRENT_SOURCE_DIR}/../comum/athena-app.cmake)
athena_app(athena-fotos Athena.Fotos main.cpp foto.h exif.cpp exif.h biblioteca.cpp biblioteca.h grade.cpp grade.h
    imagens.cpp imagens.h receita.cpp receita.h editor.cpp editor.h video.h ../comum/imprimir.h)
target_compile_definitions(athena-fotos PRIVATE ATHENA_LIB="${CMAKE_INSTALL_FULL_LIBDIR}/athena")
target_compile_options(athena-fotos PRIVATE -O3)
target_link_libraries(athena-fotos PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus Qt6::Concurrent KF6::ConfigCore KF6::WindowSystem)

# vídeos (tamanho, duração, data e um quadro para a miniatura): as bibliotecas do FFmpeg só entram na memória
# quando há um vídeo novo para ler
add_library(athena-fotos-video MODULE video.cpp video.h)
target_link_libraries(athena-fotos-video PRIVATE Qt6::Core Qt6::Gui PkgConfig::AV)
set_target_properties(athena-fotos-video PROPERTIES PREFIX "lib")

install(TARGETS athena-fotos RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(TARGETS athena-fotos-video LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}/athena)
install(FILES athena-fotos.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
