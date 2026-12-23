espera(25)
r = sh(r"printf '\nTAMANHO=14000000000\nMESMA=0\nSENHA_PEN=pen-senha-2026\nFIM\n' | sudo -S -p '' /usr/libexec/athena/athena-instalar persistencia 2>&1 | tr '\n' ' '", 300)[1]
ok("PCT 100 FIM" in r, "espaço trancado criado no pendrive: " + r[-200:])
