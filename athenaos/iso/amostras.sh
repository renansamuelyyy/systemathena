#!/bin/bash
# pendrive de amostras (exFAT, como os do dia a dia), espetado pelo teste com a Athena ligada
A=$(dirname "$(realpath "$0")"); truncate -s 400M /tmp/amostras.img
mkfs.exfat -L "PEN TESTE" /tmp/amostras.img >/dev/null && mkdir -p /mnt/am && L=$(losetup -f --show /tmp/amostras.img) && mount "$L" /mnt/am && cp -r "$A/amostras" "/mnt/am/Amostras" && cp "$A/../shell/doca/pacote/contents/ui/main.qml" /mnt/am/Amostras/.doca-main.qml && echo oi > "/mnt/am/𝓐𝓻𝓺𝓾𝓲𝓿𝓸 ★ 日本 😀.txt"; umount /mnt/am; losetup -d "$L"

blkid /tmp/amostras.img | grep -q PEN || { echo "PENDRIVE DE AMOSTRAS NÃO FOI FEITO"; exit 1; }
