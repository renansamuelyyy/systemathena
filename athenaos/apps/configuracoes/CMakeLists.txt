cmake_minimum_required(VERSION 3.22)
project(athena-configuracoes VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)

qt_add_executable(athena-configuracoes main.cpp ajustes.cpp ajustes.h janela.cpp janela.h)

set_source_files_properties(qml/Tema.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
# os QML ficam na raiz do módulo (junto do qmldir): assim todos enxergam o mesmo singleton Tema
file(GLOB ARQUIVOS_QML RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/*.qml)
foreach(f ${ARQUIVOS_QML})
    get_filename_component(n ${f} NAME)
    set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${n})
endforeach()
file(GLOB ICONES RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} icones/*.svg)
qt_add_qml_module(athena-configuracoes
    URI Athena.Configuracoes
    VERSION 1.0
    QML_FILES
        qml/Main.qml
        qml/Tema.qml
        qml/Lateral.qml
        qml/ItemLateral.qml
        qml/Simbolo.qml
        qml/Cartao.qml
        qml/Linha.qml
        qml/Titulo.qml
        qml/Chave.qml
        qml/Segmentos.qml
        qml/Botao.qml
        qml/Deslizante.qml
        qml/Escolha.qml
        qml/PaginaAparencia.qml
        qml/PaginaDoca.qml
        qml/PaginaMultitarefa.qml
        qml/PaginaTelas.qml
        qml/PaginaSom.qml
        qml/IconesDosApps.qml
        qml/Miniatura.qml
        qml/PaginaPapel.qml
        qml/PaginaKde.qml
        qml/Texto.qml
    RESOURCES ${ICONES}
)

target_link_libraries(athena-configuracoes PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::DBus
    KF6::ConfigCore KF6::WindowSystem)

include(GNUInstallDirs)
install(TARGETS athena-configuracoes RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-configuracoes.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES athena-tema-auto.service athena-tema-auto.timer DESTINATION lib/systemd/user)
install(PROGRAMS athena-tema-auto DESTINATION ${CMAKE_INSTALL_BINDIR})
