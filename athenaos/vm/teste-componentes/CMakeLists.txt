# SOMENTE TESTE: janela com os controles do Qt (os mesmos dos apps do KDE) para comparar com o desenho
cmake_minimum_required(VERSION 3.20)
project(athena-componentes LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
find_package(Qt6 REQUIRED COMPONENTS Widgets)
add_executable(athena-componentes main.cpp)
target_link_libraries(athena-componentes PRIVATE Qt6::Widgets)
install(TARGETS athena-componentes RUNTIME DESTINATION bin)
