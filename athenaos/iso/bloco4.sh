#!/bin/bash
PATH=$PATH:/usr/sbin:/sbin      # (o lpadmin fica lá)
# SOMENTE TESTE: o que o bloco 4 muda no sistema tem que continuar depois de desligar. bloco4.sh guardar | conferir   (na sessão da pessoa)
S=${S:-}; ok(){ if eval "$1"; then echo "OK   $2"; else echo "FALHA $2"; fi; }        # S = como virar administrador (vazio: a própria pessoa pode)
PS="busctl --user call org.freedesktop.impl.portal.PermissionStore /org/freedesktop/impl/portal/PermissionStore org.freedesktop.impl.portal.PermissionStore"
KG="busctl --user call org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel"
if [ "$1" = guardar ]; then
  kwriteconfig6 --file athenarc --group Partilha --group com.teste.App --key chave abc123
  $PS SetPermission sbssas location true location com.teste.App 2 EXACT 0 >/dev/null
  $S lpadmin -p TesteFica -E -v ipp://10.1.1.1/ipp/print -m drv:///sample.drv/generic.ppd -o PageSize=A4; $S lpadmin -d TesteFica
  $S nmcli con add type wireguard con-name VpnFica ifname wgfica autoconnect no wireguard.private-key "$(head -c 32 /dev/urandom | base64)" ipv4.method manual ipv4.addresses 10.9.9.2/32 >/dev/null
  $S nmcli con add type ethernet con-name CaboFica ifname nada0 autoconnect no ipv4.method manual ipv4.addresses 10.1.2.3/24 ipv4.gateway 10.1.2.1 ipv4.dns 1.1.1.1 connection.metered yes >/dev/null
  # atalho pela mesma porta das Configurações (Meta+Y abre a Loja)
  $KG doRegister as 4 athena-loja.desktop _launch Loja Loja >/dev/null; $KG setForeignShortcutKeys "asa(ai)" 4 athena-loja.desktop _launch Loja Loja 1 4 268435545 0 0 0 >/dev/null
  mkdir -p ~/.config/environment.d; echo 'ATHENA_TESTE_PROXY=fica' > ~/.config/environment.d/60-athena-proxy.conf
  kwriteconfig6 --file plasma-localerc --group Formats --key LC_MONETARY en_US.UTF-8
  echo 'papel do teste' > ~/informacoes.txt; chmod 600 ~/informacoes.txt; sync; sleep 3
  ok '$S lpstat -v TesteFica | grep -q 10.1.1.1 && $S nmcli -g NAME con | grep -c Fica | grep -q 2 && grep -q "^_launch=Meta+Y" ~/.config/kglobalshortcutsrc' "bloco 4: impressora, redes e atalho gravados"
else
  V="depois de reiniciar"
  ok 'grep -A1 "Partilha..com.teste.App" ~/.config/athenarc | grep -q abc123' "$V: a escolha de compartilhar a tela continua lembrada"
  ok '$PS Lookup ss location location | grep -q "com.teste.App.*EXACT"' "$V: a resposta sobre a localização continua"
  ok '$S lpstat -v TesteFica | grep -q 10.1.1.1 && $S lpstat -d | grep -q TesteFica && $S lpoptions -p TesteFica -l | grep PageSize | grep -q "[*]A4"' "$V: a impressora, o papel A4 e o padrão continuam"
  ok '$S nmcli -s -g wireguard.private-key con show VpnFica | grep -q =' "$V: a VPN e a chave dela continuam"
  ok '[ "$($S nmcli -g ipv4.addresses,ipv4.dns,connection.metered con show CaboFica | tr "\n" " ")" = "10.1.2.3/24 1.1.1.1 yes " ]' "$V: IP fixo, DNS e internet limitada continuam: $($S nmcli -g ipv4.addresses,ipv4.dns,connection.metered con show CaboFica 2>&1 | tr '\n' ' ')"
  ok 'grep -q "^_launch=Meta+Y" ~/.config/kglobalshortcutsrc && $KG globalShortcutsByKey "(ai)(i)" 4 268435545 0 0 0 0 | grep -q athena-loja' "$V: o atalho novo continua valendo"
  ok 'systemctl --user show-environment | grep -q ATHENA_TESTE_PROXY=fica' "$V: o proxy manual volta com a sessão"
  ok 'systemctl --user show-environment | grep -q LC_MONETARY=en_US' "$V: a região escolhida volta com a sessão"
  ok '[ "$(stat -c %a ~/informacoes.txt)" = 600 ]' "$V: quem pode mexer no arquivo continua igual"
fi
