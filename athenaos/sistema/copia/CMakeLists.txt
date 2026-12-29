cmake_minimum_required(VERSION 3.22)
project(athena-copia LANGUAGES CXX)
# Cópia de segurança (desenho 27): quem copia, guarda as versões e traz de volta. A tela é a página das Configurações; a cópia sozinha é
# chamada pelo systemd do usuário. Por baixo é o restic: só o que mudou ocupa espaço, e pode ficar trancado com senha.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 REQUIRED COMPONENTS Core DBus)
find_package(KF6Config REQUIRED)
include(GNUInstallDirs)
add_executable(athena-copia copia.cpp)
target_link_libraries(athena-copia PRIVATE Qt6::Core Qt6::DBus KF6::ConfigCore)
install(TARGETS athena-copia RUNTIME DESTINATION libexec/athena)
install(FILES athena-copia.service athena-copia.timer DESTINATION lib/systemd/user)
