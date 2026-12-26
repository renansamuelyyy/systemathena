#!/bin/bash
# SOMENTE TESTE, dentro da máquina virtual: três roteadores Wi-Fi de mentira (o rádio é simulado pelo núcleo, mac80211_hwsim;
# procurar, senha, endereço e internet são de verdade). A placa de rede do teste vai para o lado dos roteadores: o computador
# fica só com o Wi-Fi, como um notebook.      roteadores-falsos.sh preparar | internet | sem-internet | mais-redes | desligar-roteador | trocar-senha | escondida
E="ip netns exec ar"
rot(){ # interface, número, nome, senha
  { echo "network={"; echo " ssid=\"$3\""; echo " mode=2"; echo " frequency=2412"; if [ -n "$4" ]; then printf ' key_mgmt=WPA-PSK\n proto=RSN\n pairwise=CCMP\n psk="%s"\n' "$4"; else echo " key_mgmt=NONE"; fi; echo "}"; } > /tmp/ar$2.conf
  $E ip addr add 10.99.$2.1/24 dev $1; $E ip link set $1 up; $E wpa_supplicant -B -i $1 -c /tmp/ar$2.conf -P /run/ar$2.pid -f /tmp/ar$2.log && echo "roteador $3 em $1" || tail -5 /tmp/ar$2.log
}
case $1 in
preparar)
  command -v nft >/dev/null && command -v dnsmasq >/dev/null || { apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends nftables dnsmasq-base 2>&1 | tail -1; }
  modprobe mac80211_hwsim radios=4 || { echo "SEM hwsim"; exit 1; }
  sleep 3; ip netns add ar; $E ip link set lo up
  set -- $(for w in /sys/class/net/*/phy80211; do basename $(dirname $w); done | sort); echo "placas: $*"; shift; echo "$*" > /tmp/ar.placas
  for w in $*; do p=$(cat /sys/class/net/$w/phy80211/name); nmcli dev set $w managed no; ip link set $w down; iw phy $p set netns name ar; done
  C=$(for d in /sys/class/net/*/device; do n=$(basename $(dirname $d)); [ -e /sys/class/net/$n/phy80211 ] || echo $n; done | head -1); echo "cabo: $C"; echo $C > /tmp/ar.cabo
  rot $1 1 "Casa da Luisa" senha-da-casa
  (cd /; $E dnsmasq --conf-file=/dev/null --port=0 --user=root --dhcp-authoritative --dhcp-leasefile=/tmp/ar.leases --pid-file=/run/ar-dhcp.pid --dhcp-range=10.99.1.50,10.99.1.90,1h --dhcp-range=10.99.2.50,10.99.2.90,1h --dhcp-range=10.99.3.50,10.99.3.90,1h --dhcp-option=6,10.0.2.3) && echo "endereços prontos";;
tirar-cabo) C=$(cat /tmp/ar.cabo); nmcli dev disconnect $C >/dev/null; ip link set $C netns ar; $E ip addr add 10.0.2.15/24 dev $C; $E ip link set $C up; $E ip route add default via 10.0.2.2; echo "cabo fora";;
internet) C=$(cat /tmp/ar.cabo); $E sysctl -qw net.ipv4.ip_forward=1; $E nft add table ip n; $E nft add chain ip n p '{ type nat hook postrouting priority 100; }'; $E nft add rule ip n p oifname "$C" masquerade; echo "internet no roteador";;
sem-internet) $E sysctl -qw net.ipv4.ip_forward=0; $E nft delete table ip n; echo "roteador sem internet";;
mais-redes) set -- $(cat /tmp/ar.placas); rot $2 2 "Padaria do Ze" ""; rot $3 3 "Vizinho do 302" senha-do-vizinho;;
destrocar-senha) set -- $(cat /tmp/ar.placas); kill $(cat /run/ar1.pid); sleep 1; $E ip addr flush dev $1; rot $1 1 "Casa da Luisa" "${SENHA_NOVA:-senha-trocada}";;
escondida) set -- $(cat /tmp/ar.placas); kill $(cat /run/ar3.pid); sleep 1; $E ip addr flush dev $3; rot $3 3 "Rede Escondida" senha-do-vizinho; kill $(cat /run/ar3.pid); sleep 1; sed -i 's/ mode=2/ mode=2\n ignore_broadcast_ssid=1/' /tmp/ar3.conf; $E ip addr flush dev $3; $E ip addr add 10.99.3.1/24 dev $3; $E ip link set $3 up; $E wpa_supplicant -B -i $3 -c /tmp/ar3.conf -P /run/ar3.pid -f /tmp/ar3.log && echo "rede escondida no ar";;
ligar-roteador) kill $(cat /run/ar1.pid); echo "roteador desligado";;
trabalho) # a rede da escola: cada um com o seu usuário (802.1X, o mesmo jeito da eduroam). ana@escola.br / segredo99
  command -v hostapd >/dev/null || { apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends hostapd openssl 2>&1 | tail -1; }
  set -- $(cat /tmp/ar.placas); for n in 2 3; do [ -f /run/ar$n.pid ] && kill $(cat /run/ar$n.pid); done; sleep 1; $E ip addr flush dev $2; $E ip link set $3 down
  mkdir -p /tmp/ep; cd /tmp/ep; K="-newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes"
  openssl req -x509 $K -keyout ca.key -out ca.crt -days 30 -subj "/CN=CA da Escola" 2>/dev/null; openssl req $K -keyout s.key -out s.csr -subj /CN=radius.escola.br 2>/dev/null
  printf 'extendedKeyUsage=serverAuth\nsubjectAltName=DNS:radius.escola.br' > e; openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out s.crt -days 30 -extfile e 2>/dev/null
  printf '*\tPEAP,TTLS\n"ana@escola.br"\tMSCHAPV2,TTLS-PAP,TTLS-MSCHAPV2,GTC,MD5\t"segredo99"\t[2]\n' > users
  printf 'interface=%s\ndriver=nl80211\nssid=eduroam\nhw_mode=g\nchannel=1\nauth_algs=1\nwpa=2\nwpa_key_mgmt=WPA-EAP\nrsn_pairwise=CCMP\nieee8021x=1\neap_server=1\neap_user_file=/tmp/ep/users\nca_cert=/tmp/ep/ca.crt\nserver_cert=/tmp/ep/s.crt\nprivate_key=/tmp/ep/s.key\n' $2 > h.conf
  $E ip link set $2 up; $E hostapd -B -P /run/ar2.pid -f /tmp/ar2.log h.conf | tail -2; $E ip addr add 10.99.2.1/24 dev $2; echo "rede da escola em $2";;
religar) # desligar o Wi-Fi do computador (rfkill) cala todos os rádios do núcleo, inclusive os dos roteadores: aqui eles voltam
  set -- $(cat /tmp/ar.placas); for n in 1 2 3; do [ -f /run/ar$n.pid ] && kill $(cat /run/ar$n.pid); done; sleep 1; for i in $1 $2 $3; do $E ip addr flush dev $i; done
  rot $1 1 "Casa da Luisa" senha-da-casa; rot $2 2 "Padaria do Ze" ""; rot $3 3 "Vizinho do 302" senha-do-vizinho;;
trocar-senha) set -- $(cat /tmp/ar.placas); kill $(cat /run/ar1.pid); sleep 1; $E ip addr flush dev $1; rot $1 1 "Casa da Luisa" "${SENHA_NOVA:-senha-trocada}";;
escondida) set -- $(cat /tmp/ar.placas); kill $(cat /run/ar3.pid); sleep 1; $E ip addr flush dev $3; rot $3 3 "Rede Escondida" senha-do-vizinho; kill $(cat /run/ar3.pid); sleep 1; sed -i 's/ mode=2/ mode=2\n ignore_broadcast_ssid=1/' /tmp/ar3.conf; $E ip addr flush dev $3; $E ip addr add 10.99.3.1/24 dev $3; $E ip link set $3 up; $E wpa_supplicant -B -i $3 -c /tmp/ar3.conf -P /run/ar3.pid -f /tmp/ar3.log && echo "rede escondida no ar";;
ligar-roteador) set -- $(cat /tmp/ar.placas); $E ip addr flush dev $1; rot $1 1 "Casa da Luisa" senha-da-casa;;
esac
