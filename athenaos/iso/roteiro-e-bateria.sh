#!/bin/bash
# A Athena num "notebook": bateria e carregador de mentira pela ACPI (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")")
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends acpica-tools >/dev/null; iasl -p /tmp/bateria "$A/bateria.asl" | tail -1
export QEMU_EXTRA="-acpitable file=/tmp/bateria.aml"
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-e-bateria.py" "$2"
