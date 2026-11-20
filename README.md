# Athena OS

O sistema operacional da Athena: Debian 13 por baixo, a Athena em tela cheia por cima.

## Como baixar
Aba **Releases** → `athena-os.iso` (ou aba **Actions** → última montagem → `athena-os-iso`).

## O pendrive (Rufus no Windows)
Dispositivo: o pendrive · Boot: `athena-os.iso` · Esquema: **GPT** · Destino: **UEFI** · Se perguntar, **modo imagem DD**.

## Ao ligar pelo pendrive
- **Experimentar**: nada no PC muda. Aparece o cartão “Modo experimentar”:
  - **Trazer memória do Windows**: lê (sem mexer) a pasta da Athena no Windows e traz `dados/` e `.env`.
  - **Instalar o Athena OS**: abre o instalador. Ele oferece **apagar o disco** ou **instalar ao lado do Windows**.
    Para instalar em outro pendrive, escolha esse pendrive como disco.
- A memória e as chaves que estiverem no modo Experimentar vão junto para o sistema instalado.

## Segurança
`.env` e `dados/` **nunca** entram neste repositório nem no `.iso` (o build para se achar um `.env`).

## Como é montado
`os/build.sh` (live-build) + `.github/workflows/iso.yml` (GitHub Actions). Cada mudança em `athena/` ou `os/` monta um `.iso` novo.
