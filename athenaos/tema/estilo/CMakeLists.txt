cmake_minimum_required(VERSION 3.20)
project(athena-estilo LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets)

# Estilo dos controles dos apps do KDE (botões, campos, menus, abas, rolagem…) no desenho da Athena.
# Feito sobre o Breeze: o que não está aqui (molduras, listas, ícones das setas…) continua do Breeze.
qt_add_plugin(athena-estilo SHARED CLASS_NAME EstiloPlugin)
target_sources(athena-estilo PRIVATE estilo.cpp estilo.h)
target_link_libraries(athena-estilo PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets)
set_target_properties(athena-estilo PROPERTIES OUTPUT_NAME athena)

# pasta de plugins do Qt 6 do sistema (…/qt6/plugins/styles)
get_target_property(_qmake Qt6::qmake IMPORTED_LOCATION)
execute_process(COMMAND ${_qmake} -query QT_INSTALL_PLUGINS OUTPUT_VARIABLE QT_PLUGINS OUTPUT_STRIP_TRAILING_WHITESPACE)
install(TARGETS athena-estilo LIBRARY DESTINATION ${QT_PLUGINS}/styles)
