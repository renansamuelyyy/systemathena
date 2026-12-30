cmake_minimum_required(VERSION 3.22)
project(athena-configuracoes VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick DBus Network Multimedia)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6GuiAddons REQUIRED)
find_package(KF6NetworkManagerQt REQUIRED)
find_package(Cups REQUIRED)
find_package(KF6KIO REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)

qt_add_executable(athena-configuracoes main.cpp ajustes.cpp ajustes.h energia.cpp energia.h atalhos.cpp atalhos.h formatos.cpp formatos.h rede.cpp rede.h semfio.cpp semfio.h impressoras.cpp impressoras.h permissoes.cpp permissoes.h conta.cpp conta.h contas.cpp contas.h geral.cpp geral.h janela.cpp janela.h cartoes.h copia.h ../comum/abrir_salvar.h)

set_source_files_properties(qml/Tema.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
# os QML ficam na raiz do módulo (junto do qmldir): assim todos enxergam o mesmo singleton Tema
file(GLOB ARQUIVOS_QML CONFIGURE_DEPENDS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/*.qml)
list(APPEND ARQUIVOS_QML ../comum/qml/Toque.qml ../comum/qml/AvisoCaps.qml ../comum/qml/BotoesJanela.qml)
foreach(f ${ARQUIVOS_QML})
    get_filename_component(n ${f} NAME)
    set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${n})
endforeach()
file(GLOB ICONES CONFIGURE_DEPENDS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} icones/*.svg)
qt_add_qml_module(athena-configuracoes
    URI Athena.Configuracoes
    VERSION 1.0
    QML_FILES ${ARQUIVOS_QML}
    RESOURCES ${ICONES} listas/cidades.json
)

include(GNUInstallDirs)
target_link_libraries(athena-configuracoes PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::DBus
    KF6::ConfigCore KF6::WindowSystem KF6::Service KF6::CoreAddons KF6::GuiAddons KF6::NetworkManagerQt Qt6::Network Cups::Cups KF6::KIOCore)
target_compile_definitions(athena-configuracoes PRIVATE ATHENA_LIB="${CMAKE_INSTALL_FULL_LIBDIR}/athena")

# o primeiro quadro dos vídeos (papéis animados) numa biblioteca à parte: abre sem o Qt Multimedia
add_library(athena-poster MODULE poster.cpp)
target_link_libraries(athena-poster PRIVATE Qt6::Core Qt6::Gui Qt6::Multimedia)
set_target_properties(athena-poster PROPERTIES PREFIX "lib")
install(TARGETS athena-poster LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}/athena)
install(TARGETS athena-configuracoes RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-configuracoes.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES ajustes.txt DESTINATION ${CMAKE_INSTALL_DATADIR}/athena)
install(FILES athena-tema-auto.service athena-tema-auto.timer DESTINATION lib/systemd/user)
install(PROGRAMS athena-tema-auto DESTINATION ${CMAKE_INSTALL_BINDIR})
