cmake_minimum_required(VERSION 3.22)
project(athena-vidro VERSION 1.0 LANGUAGES CXX)

# Módulo QML org.athena.vidro: o desfoque de vidro atrás de um cartão de cantos redondos, em qualquer janela (o QML não
# alcança o efeito do KWin sozinho). Usado pela troca de janelas, que roda dentro do próprio KWin.
# E o jeito de escrever a hora e a semana, para os widgets e a tela de bloqueio.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Config REQUIRED)
qt_standard_project_setup(REQUIRES 6.6)
qt_add_qml_module(athena_vidro
    URI org.athena.vidro
    VERSION 1.0
    PLUGIN_TARGET athena_vidro
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/org/athena/vidro
    SOURCES vidro.h cartoes.h
    QML_FILES MenuCurto.qml
)
target_sources(athena_vidro PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../barra/temperatura.h)      # (o moc dela)
target_link_options(athena_vidro PRIVATE LINKER:--no-undefined)      # peça faltando aparece aqui, não na área de trabalho
target_link_libraries(athena_vidro PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick KF6::WindowSystem KF6::ConfigCore)
include(GNUInstallDirs)
set(DESTINO ${CMAKE_INSTALL_LIBDIR}/qt6/qml/org/athena/vidro)
install(TARGETS athena_vidro LIBRARY DESTINATION ${DESTINO})
install(FILES ${CMAKE_BINARY_DIR}/org/athena/vidro/qmldir DESTINATION ${DESTINO})
