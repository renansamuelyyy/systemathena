#!/bin/bash
PATH=$PATH:/usr/sbin:/sbin      # (o lpadmin fica lá)
# SOMENTE TESTE: o que o bloco 4 muda no sistema tem que continuar depois de desligar. bloco4.sh guardar | conferir   (na sessão da pessoa)
S=${S:-}; ok(){ if eval "$1"; then echo "OK   $2"; else echo "FALHA $2"; fi; }        # S = como virar administrador (vazio: a própria pessoa pode)
PS="busctl --user call org.freedesktop.impl.portal.PermissionStore /org/freedesktop/impl/portal/PermissionStore org.freedesktop.impl.portal.PermissionStore"
KG="busctl --user call org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel"
# Bluetooth de verdade, com dois rádios de mentira (celular-falso.py): o aparelho pareado e o "desligado" têm que ficar
C=${CELULAR:-$HOME/.celular-falso.py}; A=$S; [ -n "$A" ] || { A=/tmp/adm; printf '#!/bin/sh\necho conta-2026 | exec sudo -S -p "" "$@"\n' > $A; chmod +x $A; }
radios(){ command -v btvirt >/dev/null || { $A apt-get update -q; $A env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends bluez-test-tools python3-dbus python3-gi; } >/dev/null 2>&1; $A modprobe hci_vhci; $A sh -c 'setsid btvirt -l2 >/dev/null 2>&1 &'; sleep 14; }
# os cartões da área de trabalho: a cidade escolhida e os lembretes (lidos e gravados pela própria área de trabalho)
cartao(){ busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "const w = desktops().map((d) => d.widgets('org.athena.widgets')[0]).find((x) => x); w.currentConfigGroup = ['General']; $1"; }
if [ "$1" = guardar ]; then
  radios; $A python3 "$C" nome 'Galaxy do Renan'; $A python3 "$C" os-dois; busctl set-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered b false; sleep 6; $A python3 "$C" estado
  ok '$A python3 "$C" estado | grep -q "hci0/dev.*Paired Trusted" && grep -q "_powered=false" ~/.config/bluedevilglobalrc' "Bluetooth: aparelho pareado e desligado gravados"
  kwriteconfig6 --file athenarc --group Bluetooth --key ReceberSempre AA:BB:CC:00:00:03
  $S nmcli con add type wifi con-name EscolaFica ifname '*' ssid eduroam wifi-sec.key-mgmt wpa-eap 802-1x.eap peap 802-1x.phase2-auth mschapv2 802-1x.identity ana@escola.br 802-1x.password segredo99 802-1x.domain-suffix-match radius.escola.br >/dev/null
  kwriteconfig6 --file athenarc --group Partilha --group com.teste.App --key chave abc123
  $PS SetPermission sbssas location true location com.teste.App 2 EXACT 0 >/dev/null
  $S lpadmin -p TesteFica -E -v ipp://10.1.1.1/ipp/print -m drv:///sample.drv/generic.ppd -o PageSize=A4; $S lpadmin -d TesteFica
  $S nmcli con add type wireguard con-name VpnFica ifname wgfica autoconnect no wireguard.private-key "$(head -c 32 /dev/urandom | base64)" ipv4.method manual ipv4.addresses 10.9.9.2/32 >/dev/null
  $S nmcli con add type ethernet con-name CaboFica ifname nada0 autoconnect no ipv4.method manual ipv4.addresses 10.1.2.3/24 ipv4.gateway 10.1.2.1 ipv4.dns 1.1.1.1 connection.metered yes >/dev/null
  # atalho pela mesma porta das Configurações (Meta+Y abre a Loja)
  $KG doRegister as 4 athena-loja.desktop _launch Loja Loja >/dev/null; $KG setForeignShortcutKeys "asa(ai)" 4 athena-loja.desktop _launch Loja Loja 1 4 268435545 0 0 0 >/dev/null
  mkdir -p ~/.config/environment.d; echo 'ATHENA_TESTE_PROXY=fica' > ~/.config/environment.d/60-athena-proxy.conf
  kwriteconfig6 --file plasma-localerc --group Formats --key LC_MONETARY en_US.UTF-8
  cartao "w.writeConfig('cidade', 'Olinda'); w.writeConfig('lugar', '-8.01;-34.85'); w.writeConfig('itens', ['pagar a luz', 'ligar para a oficina'])" >/dev/null; sleep 2
  ok 'cartao "print(w.readConfig(\"cidade\") + w.readConfig(\"itens\"))" | grep -q "Olinda.*oficina"' "cartões: a cidade e os lembretes gravados"
  # os desenhos 21 a 27: widgets escolhidos, relógio de outra cidade, itens da barra, o que fica na doca e a cópia de segurança
  cartao "w.writeConfig('cartoes', ['relogio', 'computador', 'avisos', 'calendario']); w.writeConfig('relogio', 'Lisboa;Europe/Lisbon')" >/dev/null
  kwriteconfig6 --file athenarc --group Barra --key Esconder temperatura,teclado
  busctl --user call org.athena.Doca /org/athena/Doca org.athena.Doca Fixar sb athena-lixeira false >/dev/null; sleep 2
  ok 'cartao "print(w.readConfig(\"cartoes\") + w.readConfig(\"relogio\"))" | grep -q "computador.*Lisbon" && ! busctl --user call org.athena.Doca /org/athena/Doca org.athena.Doca Fixados | grep -q lixeira' "widgets, barra e doca: escolhas gravadas"
  mkdir -p ~/hd-de-teste ~/Documentos; echo 'texto de antes' > ~/Documentos/copiado.txt; export ATHENA_TESTE_DISCO=$HOME/hd-de-teste; AC=/usr/libexec/athena/athena-copia
  $AC escolher TESTE-1 'HD de teste' >/dev/null 2>&1; $AC copiar | tail -1; echo 'texto estragado' > ~/Documentos/copiado.txt
  ok '$AC estado | grep -q "\"id\"" && systemctl --user is-enabled -q athena-copia.timer' "cópia de segurança: a primeira cópia feita, e de hora em hora ligada"
  echo 'papel do teste' > ~/informacoes.txt; chmod 600 ~/informacoes.txt; sync; sleep 3
  ok '$S lpstat -v TesteFica | grep -q 10.1.1.1 && $S nmcli -g NAME con | grep -c Fica | grep -q 3 && grep -q "^_launch=Meta+Y" ~/.config/kglobalshortcutsrc' "bloco 4: impressora, redes e atalho gravados"
else
  V="depois de reiniciar"
  radios; $A python3 "$C" estado; ok '$A python3 "$C" estado | grep -q "hci0/dev.*Galaxy do Renan.*Paired Trusted"' "$V: o aparelho Bluetooth continua pareado"; ok '$A python3 "$C" estado | grep -q "hci0 desligada"' "$V: o Bluetooth desligado continua desligado"
  ok 'grep -A1 "^.Bluetooth" ~/.config/athenarc | grep -q AA:BB:CC:00:00:03' "$V: \"Receber sempre deste aparelho\" continua"
  ok '[ "$($S nmcli -s -g 802-1x.identity,802-1x.password con show EscolaFica | tr "\n" " ")" = "ana@escola.br segredo99 " ]' "$V: a rede da escola, o usuário e a senha continuam"
  ok 'grep -A1 "Partilha..com.teste.App" ~/.config/athenarc | grep -q abc123' "$V: a escolha de compartilhar a tela continua lembrada"
  ok '$PS Lookup ss location location | grep -q "com.teste.App.*EXACT"' "$V: a resposta sobre a localização continua"
  ok '$S lpstat -v TesteFica | grep -q 10.1.1.1 && $S lpstat -d | grep -q TesteFica && $S lpoptions -p TesteFica -l | grep PageSize | grep -q "[*]A4"' "$V: a impressora, o papel A4 e o padrão continuam"
  ok '$S nmcli -s -g wireguard.private-key con show VpnFica | grep -q =' "$V: a VPN e a chave dela continuam"
  ok '[ "$($S nmcli -g ipv4.addresses,ipv4.dns,connection.metered con show CaboFica | tr "\n" " ")" = "10.1.2.3/24 1.1.1.1 yes " ]' "$V: IP fixo, DNS e internet limitada continuam: $($S nmcli -g ipv4.addresses,ipv4.dns,connection.metered con show CaboFica 2>&1 | tr '\n' ' ')"
  ok 'grep -q "^_launch=Meta+Y" ~/.config/kglobalshortcutsrc && $KG globalShortcutsByKey "(ai)(i)" 4 268435545 0 0 0 0 | grep -q athena-loja' "$V: o atalho novo continua valendo"
  ok 'systemctl --user show-environment | grep -q ATHENA_TESTE_PROXY=fica' "$V: o proxy manual volta com a sessão"
  ok 'systemctl --user show-environment | grep -q LC_MONETARY=en_US' "$V: a região escolhida volta com a sessão"
  ok 'cartao "print(w.readConfig(\"cidade\") + w.readConfig(\"lugar\") + w.readConfig(\"itens\"))" | grep -q "Olinda.*-34.85.*pagar a luz.*oficina"' "$V: a cidade da previsão e os lembretes continuam"
  ok 'cartao "print(w.readConfig(\"cartoes\") + w.readConfig(\"relogio\"))" | grep -q "relogio.*computador.*avisos.*Lisbon"' "$V: os widgets escolhidos e o relógio de Lisboa continuam"
  ok 'grep -A3 "^.Barra" ~/.config/athenarc | grep -q "Esconder=temperatura,teclado"' "$V: o que sai da barra continua fora"
  ok 'F=$(busctl --user call org.athena.Doca /org/athena/Doca org.athena.Doca Fixados); echo "$F" | grep -q athena-downloads && ! echo "$F" | grep -q lixeira' "$V: a Lixeira continua fora da doca"
  export ATHENA_TESTE_DISCO=$HOME/hd-de-teste; AC=/usr/libexec/athena/athena-copia; ID=$($AC estado | python3 -c 'import json,sys; print(json.loads(sys.stdin.read())["versoes"][-1]["id"])')
  $AC voltar "$ID" ~/Documentos/copiado.txt; ok 'grep -rq "texto de antes" ~/Documentos && systemctl --user is-active -q athena-copia.timer' "$V: a cópia de segurança continua ligada e devolve o arquivo de antes"
  ok '[ "$(stat -c %a ~/informacoes.txt)" = 600 ]' "$V: quem pode mexer no arquivo continua igual"
fi
