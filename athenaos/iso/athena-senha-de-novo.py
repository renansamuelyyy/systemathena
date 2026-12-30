#!/usr/bin/env python3
# Conserta o pedido de senha da persistência no live-boot: senha errada → pede outra vez, quantas vezes for preciso.
# Uso: athena-senha-de-novo.py <raiz do sistema>. Sai com erro se o arquivo do Debian mudou e o conserto não coube (a ISO não pode sair sem ele).
import pathlib, re, sys
raiz = pathlib.Path(sys.argv[1]); achou = [p for d in ("usr/lib/live/boot", "lib/live/boot") for p in (raiz / d).glob("*misc-helpers.sh")]
if not achou: sys.exit("ERRO: não achei o live-boot em " + str(raiz))
p = achou[0]; s = p.read_text()
if "athena: errou" in s: print("live-boot: já consertado"); sys.exit(0)
# do aviso de erro até o fim do "n = desistir"
bloco = re.compile(r"(\t\tfi\n)\n\t\techo >&6\n\t\tretryprompt=.*?\n\t\t\treturn 2\n\t\tfi\n(\tdone\n)", re.S)
novo, n = bloco.subn(lambda m: m[1] + "\n\t\t# athena: errou a senha, pergunta de novo (a tela mostra \"Senha errada. Tente de novo\")\n\t\tsleep 0.2\n" + m[2], s)
if n != 1: sys.exit(f"ERRO: o live-boot mudou e o conserto da senha não coube ({n} lugares)")
# abriu: a tela para de dizer "Conferindo a senha…"
a = "\t\tif [ 0 -eq ${?} ]\n\t\tthen\n\t\t\tluks_device="
if a not in novo: sys.exit("ERRO: não achei onde o live-boot confere a senha")
novo = novo.replace(a, "\t\tif [ 0 -eq ${?} ]\n\t\tthen\n\t\t\t[ \"${_PLYMOUTH}\" = true ] && plymouth message --text=\"athena: set up successfully\" >/dev/null 2>&1\n\t\t\tluks_device=", 1)
p.write_text(novo); print("live-boot: senha errada pede de novo, sem limite")
