# põe no pendrive (persistência) o acerto das travadas; a próxima vez que ligar já usa
def raiz(c, l=120): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
preparar(); espera(10)
diz(raiz("mkdir -p /mnt/e; mount -o ro /dev/vda /mnt/e && bash /mnt/e/disco/instalar.sh / && install -m 755 /mnt/e/athena-compactados /usr/bin/athena-compactados; ls -la /etc/udev/rules.d /etc/systemd/user/plasma-workspace.target.wants; umount /mnt/e; sync"))
ok("athena-aquecer.service" in sh("ls /etc/systemd/user/plasma-workspace.target.wants")[1], "acerto do disco instalado no pendrive")
