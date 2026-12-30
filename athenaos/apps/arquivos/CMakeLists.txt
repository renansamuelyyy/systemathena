cmake_minimum_required(VERSION 3.22)
project(athena-arquivos VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick DBus Concurrent)
find_package(KF6Config REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6KIO REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6Solid REQUIRED)
find_package(KF6CoreAddons REQUIRED)

qt_standard_project_setup(REQUIRES 6.6)

# a janela sem barra de título (sombra do desenho) é a mesma das Configurações
set(COMUM ${CMAKE_CURRENT_SOURCE_DIR}/../configuracoes)
qt_add_executable(athena-arquivos main.cpp icone_exe.h pasta.cpp pasta.h sistema.cpp sistema.h etiquetas.cpp etiquetas.h detalhes.cpp detalhes.h midia.cpp midia.h ../fotos/exif.cpp
    ${COMUM}/janela.cpp ${COMUM}/janela.h ../comum/abrir_salvar.h)
target_include_directories(athena-arquivos PRIVATE ${COMUM})

set_source_files_properties(qml/Tema.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
# os QML ficam na raiz do módulo (junto do qmldir): assim todos enxergam o mesmo singleton Tema
file(GLOB ARQUIVOS_QML CONFIGURE_DEPENDS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/*.qml)
list(APPEND ARQUIVOS_QML ../comum/qml/Zoom.qml ../comum/qml/Toque.qml ../comum/qml/AvisoCaps.qml ../comum/qml/BotoesJanela.qml)
foreach(f ${ARQUIVOS_QML})
    get_filename_component(n ${f} NAME)
    set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${n})
endforeach()
file(GLOB PASTA_MOTION RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/athena-pasta/*.png)
foreach(f ${PASTA_MOTION})
    get_filename_component(n ${f} NAME)
    set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS athena-pasta/${n})
endforeach()
file(GLOB ICONES CONFIGURE_DEPENDS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} icones/*.svg)
qt_add_qml_module(athena-arquivos
    URI Athena.Arquivos
    VERSION 1.0
    QML_FILES ${ARQUIVOS_QML}
    RESOURCES ${ICONES} ${PASTA_MOTION}
)

target_link_libraries(athena-arquivos PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::DBus Qt6::Concurrent
    KF6::ConfigCore KF6::WindowSystem KF6::KIOCore KF6::KIOGui KF6::KIOWidgets KF6::Service KF6::Solid KF6::CoreAddons)

include(GNUInstallDirs)
# tamanho, duração e um quadro dos vídeos: a biblioteca do Fotos, aberta só quando aparece um vídeo
target_compile_definitions(athena-arquivos PRIVATE ATHENA_LIB="${CMAKE_INSTALL_FULL_LIBDIR}/athena")
install(TARGETS athena-arquivos RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES athena-arquivos.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES org.athena.Arquivos.FileManager1.service DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
