#!/bin/bash
# Monta o vídeo para assistir: a tela inteira em cima e a doca ampliada embaixo (o mesmo vídeo, só recortado
# e ampliado; nada é redesenhado). uso: video_doca.sh <gravacao.mp4> <saida.mp4> [legenda]
set -euo pipefail
ENT=$1; SAI=$2; LEG=${3:-Athena OS · máquina virtual 1920×1080 · gravação real da tela}
FONTE=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
[ -f "$FONTE" ] || FONTE=$(fc-match -f '%{file}' 'Inter')
ffmpeg -loglevel error -y -i "$ENT" -filter_complex "
  [0:v]split[a][b];
  [a]scale=1344:756:flags=lanczos[tela];
  [b]crop=900:96:510:980,scale=1920:-2:flags=lanczos[doca];
  color=c=0x101114:s=1920x1080:r=60[fundo];
  [fundo][tela]overlay=288:8:shortest=1[f1];
  [f1][doca]overlay=0:832[f2];
  [f2]drawtext=fontfile=$FONTE:text='$LEG':fontsize=22:fontcolor=0xC8CCD4:x=24:y=776,
      drawtext=fontfile=$FONTE:text='Doca ampliada 2,1× (o mesmo vídeo, recortado)':fontsize=22:fontcolor=0xC8CCD4:x=24:y=1046
" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart -an "$SAI"
