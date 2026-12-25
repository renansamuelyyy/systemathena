cmake_minimum_required(VERSION 3.22)
project(athena-bloqueio VERSION 1.0 LANGUAGES CXX)

# Módulo QML org.athena.bloqueio: o que a tela de bloqueio e o papel de parede animado precisam e o QML sozinho
# não faz — saber se a sessão está bloqueada e se a tela está acesa, trocar o estado entre a tela de bloqueio e a
# área de trabalho (são programas diferentes), guardar o quadro em que o vídeo parou e o vidro "aceso" do relógio.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus Multimedia Concurrent ShaderTools)
find_package(KF6Config REQUIRED)
find_package(KF6Screen QUIET)   # KF6::ScreenDpms: saber se a tela apagou (protocolo de DPMS do KWin)

qt_standard_project_setup(REQUIRES 6.6)

qt_add_qml_module(athena_bloqueio
    URI org.athena.bloqueio
    VERSION 1.0
    PLUGIN_TARGET athena_bloqueio
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/org/athena/bloqueio
    SOURCES sessao.cpp sessao.h registro.cpp registro.h amostra.h amostrador.cpp amostrador.h despertador.cpp despertador.h avisos_agenda.cpp avisos_agenda.h
    QML_FILES Vidro.qml Fosco.qml Somado.qml
)
qt_add_shaders(athena_bloqueio "vidro"
    PREFIX "/org/athena/bloqueio"
    FILES vidro.frag fosco.frag somar.frag
)
target_link_libraries(athena_bloqueio PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus Qt6::Multimedia Qt6::Concurrent KF6::ConfigCore)
if (KF6Screen_FOUND)
    target_link_libraries(athena_bloqueio PRIVATE KF6::ScreenDpms)
    target_compile_definitions(athena_bloqueio PRIVATE COM_KSCREEN=1)
endif()

include(GNUInstallDirs)
set(DESTINO ${CMAKE_INSTALL_LIBDIR}/qt6/qml/org/athena/bloqueio)
install(TARGETS athena_bloqueio LIBRARY DESTINATION ${DESTINO})
install(FILES ${CMAKE_BINARY_DIR}/org/athena/bloqueio/qmldir DESTINATION ${DESTINO})
