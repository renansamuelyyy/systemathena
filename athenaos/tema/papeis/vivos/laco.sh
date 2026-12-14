#!/bin/bash
# laco.sh entrada saida : loop sem emenda (fusão suave de 150 quadros, 2,5 s), 60 fps, sem som
in=$1; out=$2; extra=$3
N=$(ffmpeg -v error -i "$in" -an -vf fps=60 -f framemd5 - | grep -vc "^#"); D=150; E=$((N-D))
W="st(0,min((N+1)/$D,1));ld(0)*ld(0)*(3-2*ld(0))"
ffmpeg -v error -y -i "$in" -an -filter_complex "[0:v]fps=60,format=yuv420p,split=3[x][y][z];[x]trim=start_frame=$D:end_frame=$E,setpts=PTS-STARTPTS[a];[y]trim=start_frame=$E:end_frame=$N,setpts=PTS-STARTPTS[t];[z]trim=end_frame=$D,setpts=PTS-STARTPTS[h];[t][h]blend=all_expr='A*(1-($W))+B*($W)+0.5'[c];[a][c]concat=n=2:v=1$extra[v]" -map "[v]" -c:v libx264 -preset "${PRESET:-veryfast}" -crf "${CRF:-20}" -tune film -g 60 -keyint_min 60 -movflags +faststart "$out"
