# Athena System · Fase 1 — passo a passo

A Athena vira o sistema do PC: ela fica num pendrive com Linux (Debian 13), liga direto em tela cheia,
e o Windows do PC **não é tocado**. Tirou o pendrive, o PC liga no Windows como sempre.

---

## 0. O que separar

| | |
|---|---|
| **Pendrive grande** (128 GB, de preferência USB 3.0, porta azul) | vira a Athena System. **Tudo nele será apagado.** |
| **Pendrive pequeno** (4 GB ou mais) | o instalador. **Tudo nele será apagado.** Depois fica livre de novo. |
| **Internet** | cabo, Wi‑Fi ou o celular roteando (cabo USB) |
| **Tempo** | ~1 hora (a maior parte é esperar) |
| **Tecla do menu de boot** | aparece rapidinho ao ligar o PC. Geralmente: **F12** (Dell, Lenovo, Acer) · **F11** (MSI, ASRock) · **F8** (Asus) · **F9** (HP) · **Esc** |

---

## 1. Baixar o Debian (no Windows)

1. Entre em **https://www.debian.org/distrib/netinst**
2. Em "Pequenos CDs ou pendrives", clique em **amd64**.
3. Vai baixar um arquivo parecido com `debian-13.x.x-amd64-netinst.iso` (~700 MB).

## 2. Preparar o pendrive pequeno (Rufus, no Windows)

1. Espete **só o pendrive pequeno** e abra o **Rufus** (https://rufus.ie).
2. **Dispositivo:** o pendrive pequeno. Confira o tamanho!
3. **Seleção de boot:** clique em SELECIONAR e escolha o `debian-13…netinst.iso`.
4. **Rótulo do volume:** apague o que estiver lá e escreva **`ATHENA`**.
5. Clique em **INICIAR**. Se perguntar o modo, escolha **"Gravar em modo Imagem ISO (Recomendado)"**. Confirme.
6. Quando terminar, **copie o arquivo `athena\sistema\instalar.sh` para dentro do pendrive pequeno** (na raiz, junto
   com as pastas do Debian).

> O instalador acha a pasta da Athena sozinho no disco do Windows (só lendo, sem mudar nada).
> **Se o Windows usar BitLocker** (disco criptografado), ele não consegue ler: aí copie também a pasta `athena`
> inteira para o pendrive pequeno, **sem a pasta `.venv`** (ela não serve no Linux).

## 3. Ligar pelo pendrive pequeno

1. Desligue o PC. Espete **os dois pendrives**.
2. Ligue e aperte a **tecla do menu de boot** várias vezes.
3. Escolha o pendrive pequeno (às vezes aparece como "UEFI: nome do pendrive").
4. No menu do Debian, escolha **Graphical install**.

## 4. Instalar o Debian no pendrive grande

Vá respondendo assim:

| Tela | Resposta |
|---|---|
| Idioma / país / teclado | **Português do Brasil** · **Brasil** · **Português Brasileiro** |
| Rede | Wi‑Fi: escolha a sua e digite a senha. Cabo: nada a fazer. |
| Nome da máquina | `athena` · domínio: deixe em branco |
| **Senha do root** | **deixe EM BRANCO, as duas vezes** (assim o seu usuário pode usar `sudo`) |
| Nome completo / usuário | o seu nome · usuário, por exemplo, `renan` |
| Senha do usuário | uma senha que o Senhor lembre (é ela que destrava o sistema) |

### ⚠️ A tela mais importante: o disco

1. **Método de particionamento:** "Assistido – usar o disco inteiro".
2. **Escolha o disco de ~128 GB** (aparece algo como `sdb – 123.0 GB SanDisk…`).
   - **NUNCA** o disco do Windows (o HD/SSD do PC: tamanhos como 240, 500, 1000 GB, ou nomes `nvme…`).
   - **NUNCA** o pendrive pequeno (é o instalador).
   - **Na dúvida, pare e me mande uma foto da tela.**
3. "Todos os arquivos em uma partição" → **Finalizar o particionamento**.
4. Na confirmação, confira se **só o disco de 128 GB** aparece na lista do que vai ser formatado. Aí sim: **Sim**.

| Tela | Resposta |
|---|---|
| Espelho do Debian | **Brasil** → `deb.debian.org` · proxy: em branco |
| Pesquisa de popularidade | Não |
| **Seleção de software** | **desmarque** "Ambiente de trabalho Debian" e "GNOME" (e qualquer outro ambiente). Deixe **só** "utilitários de sistema padrão". |
| "Instalar o GRUB no disco primário?" *(só em PC antigo, BIOS)* | **Não** → escolha o pendrive de **128 GB** (`/dev/sdX` com o tamanho certo). **Nunca** o disco do Windows. |
| "Forçar instalação extra no caminho removível?" *(se aparecer)* | **Sim** |

No fim ele pede para tirar a mídia e reinicia: **tire o pendrive pequeno** (guarde, vamos usar já já), aperte a tecla
do menu de boot e escolha o **pendrive de 128 GB**.

## 5. Transformar em Athena System

1. Vai aparecer uma tela preta com letras: `athena login:`. Digite o usuário, Enter, a senha, Enter.
2. Espete o **pendrive pequeno** de novo e digite (com cuidado, é uma linha só):

   ```
   sudo mount -L ATHENA /mnt && sudo bash /mnt/instalar.sh
   ```

   Ele pede a sua senha (as letras não aparecem enquanto digita; é normal).

3. Espere. Ele mostra cada passo (1/10 a 10/10). Se perguntar algo, a resposta padrão (só Enter) é a certa.
4. No fim: **"Reiniciar agora?"** → Enter. Pode tirar o pendrive pequeno.

> **"can't find LABEL=ATHENA"?** Digite `lsblk -f`, ache a linha do pendrive pequeno (`vfat`, ~4 GB) e use o nome dela:
> `sudo mount /dev/sdc1 /mnt && sudo bash /mnt/instalar.sh` (troque `sdc1` pelo que aparecer).

---

## Usando

- **Ligar a Athena System:** pendrive espetado → tecla do menu de boot → pendrive. (Dá para colocar o pendrive como
  primeiro na BIOS; sem ele, o PC liga o Windows sozinho.)
- **Atalhos:** `Super+A` volta para a Athena · `Super+B` Firefox · `Super+T` terminal · `Super+E` arquivos ·
  `Super+V` som · `Alt+Tab` troca de janela. (Super = a tecla do Windows.)
- **Sites** que a Athena abre vão para o Firefox, numa janela ao lado. `Super+A` volta para ela.
- **Desligar/reiniciar:** "Athena, desliga o PC", "reinicia daqui a 20 minutos", o botão nas **Configurações** ou o
  botão de ligar do próprio PC. Antes de desligar ela mostra uma contagem de 10 s com **Cancelar** (ou Esc).
- **Voltar ao Windows:** desligue, tire o pendrive e ligue.
- **Atualizar a Athena:** por enquanto, extraia o zip novo no Windows por cima da pasta de sempre, ligue a Athena System
  e rode o instalador de novo (opção **1 – atualizar só o código**). A memória da Athena System fica intacta.

## Se algo der errado

| Problema | O que fazer |
|---|---|
| Tela preta depois de ligar | `Ctrl+Alt+F2`, entre com usuário e senha e veja `cat ~/.cache/athena.log`. Me mande uma foto. |
| Quero só o terminal (manutenção) | `touch ~/.athena-sem-tela` e reinicie. Para voltar: `rm ~/.athena-sem-tela`. |
| Sem som | `Super+V` (ajuste a saída) |
| Wi‑Fi | no terminal: `nmtui` |
| O PC não mostra o pendrive no menu de boot | na BIOS, deixe "Secure Boot" como está e confira se "USB Boot" está ligado |
| Registro do instalador | `/var/log/athena-system-instalar.log` |

## O que o instalador faz (e o que ele não faz)

- **Faz:** instala a tela (Xorg + Openbox), Google Chrome (mostra a Athena: Spotify e voz do Google funcionam;
  vem do site oficial do Google), Firefox, Tor e Tor Browser, som, Wi‑Fi,
  fontes; copia a Athena com a memória e o `.env`; prepara o Python; liga sozinho em tela cheia; deixa o boot só no
  pendrive; reduz a escrita no pendrive (noatime, memória comprimida, registro limitado).
- **Não faz:** não escreve nada no disco do Windows (ele é aberto **só para leitura**, para copiar a pasta da Athena),
  não muda a ordem de boot da placa-mãe e não instala área de trabalho nenhuma.
