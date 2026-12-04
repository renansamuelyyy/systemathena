# Athena OS (nativa)

Sistema operacional da Athena: **Debian 13 + KDE Plasma 6 (Wayland)**, interface nativa em C++/QML.
Nada de HTML/CSS na interface e nada rodando por trás sem necessidade.

Este diretório é separado da Athena System (`os/` e `athena/` continuam sendo a Athena clássica).

## Fases

1. **Base** (atual): Debian 13 + Plasma 6 mínimo, ligado numa máquina virtual em 1920 × 1080,
   com medição de RAM, inicialização e tempo de abertura dos apps.
2. Visual: tema, ícones (Vidro/Plano), papéis de parede, fonte e cores, pixel a pixel com o desenho.
3. Interface: barra do topo, doca, menu de apps, central, gestos.
4. Apps e Configurações.
5. Segurança e extras (criptografia, USBGuard, papéis de parede animados, tela de descanso).
6. Testes no PC real.

## Como o teste roda

`.github/workflows/athenaos-vm.yml` (a cada envio que mexe em `athenaos/`, ou manual):

1. `vm/montar.sh` monta o sistema com `mmdebstrap` (Debian 13, sem pacotes recomendados) e gera um disco virtual.
2. `vm/rodar.sh` liga o disco no QEMU (KVM, 4 núcleos, 4 GB, tela 1920 × 1080).
3. Dentro do sistema, `sistema/athena-medir` mede tudo e avisa pela porta serial quando é hora de tirar print.
4. Os resultados (prints, números e registros) vão para o ramo `athenaos-resultados`.

**Somente para teste:** a máquina virtual entra sozinha no usuário `athena` (senha `athena`) para medir.
O sistema de verdade sempre pede senha e não tem login automático.

Nenhuma ISO é gerada aqui. ISO só quando o Renan pedir.
