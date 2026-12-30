#!/bin/bash
# Guardar no pendrive (como o Renan vai usar): cria o espaço trancado, liga guardando, instala e fixa, desliga, liga de novo e confere.
ISO=$1; OUT=$2; A=$(dirname "$(realpath "$0")"); export PEN=/tmp/pen-guardar.img; rm -f "$PEN"
SEM_GUARDAR=1 "$A/ao-vivo.sh" "$ISO" "$A/roteiro-guardar-1.py" "$OUT/1-criar"
export SENHA_PEN=pen/praça-2026 SENHAS_ERRADAS="nada-disso pen/praca"        # (erra duas vezes antes: a certa, que tem um "n", precisa abrir o que foi guardado)
SEM_GUARDAR= "$A/ao-vivo.sh" "$ISO" "$A/roteiro-guardar-2.py" "$OUT/2-usar"
SEM_GUARDAR= "$A/ao-vivo.sh" "$ISO" "$A/roteiro-guardar-3.py" "$OUT/3-de-novo"
rm -f "$PEN"
