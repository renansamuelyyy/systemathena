#!/bin/bash
# (só teste) num Debian limpo: a peça da Loja que fala com o PackageKit atualiza pacotes antigos?
export DEBIAN_FRONTEND=noninteractive; A=$(cd "$(dirname "$0")/.." && pwd)
apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends dbus polkitd packagekit libpackagekitqt6-dev qt6-base-dev qt6-base-dev-tools g++ pkg-config sudo procps >/dev/null 2>&1
apt-get install -y -q --no-install-recommends --allow-downgrades gstreamer1.0-plugins-base/trixie fonts-opensymbol/trixie libgstreamer-plugins-base1.0-0/trixie 2>&1 | tail -2
echo "== regras"; cat /usr/share/polkit-1/rules.d/*ackage*; for a in system-update package-install upgrade-system; do echo "$a $(sed -n "/action id=\"org.freedesktop.packagekit.$a\"/,/<\/action>/p" /usr/share/polkit-1/actions/org.freedesktop.packagekit.policy | grep -o '<allow_[a-z]*>[^<]*' | tr '\n' ' ')"; done
mkdir -p /run/dbus; dbus-daemon --system --fork; sleep 1
mkdir -p /tmp/p; cd /tmp/p; cp "$A/apps/loja/pacotes.h" .; cat > main.cpp <<'C'
#include "pacotes.h"
#include <QCoreApplication>
#include <QTimer>
int main(int c, char **v) { QCoreApplication a(c, v); Pacotes p; bool foi = false;
  QObject::connect(&p, &Pacotes::achou, [&](bool d, const QStringList &l, int s, const QString &e) { qInfo() << "achou" << d << l << s << e; if (foi) { a.quit(); return; } foi = true; p.atualizar(l); });
  QObject::connect(&p, &Pacotes::andou, [](const QString &e, double q) { static QString u; if (u != e) qInfo() << e << q; u = e; });
  QObject::connect(&p, &Pacotes::acabou, [&](const QString &e) { qInfo() << "ACABOU" << e; QTimer::singleShot(500, &p, [&] { p.procurar(); }); });
  p.procurar(); QTimer::singleShot(180000, &a, [&] { qInfo() << "TEMPO"; a.exit(1); }); return a.exec(); }
C
/usr/lib/qt6/libexec/moc pacotes.h -o moc.cpp -I/usr/include/packagekitqt6/PackageKit $(pkg-config --cflags-only-I packagekitqt6 Qt6Core); g++ -std=c++20 -fPIC main.cpp -include pacotes.h moc.cpp -o t -I/usr/include/packagekitqt6/PackageKit $(pkg-config --cflags --libs packagekitqt6 Qt6Core Qt6DBus) 2>&1 | grep -E "error" | head
useradd -m -G sudo p; echo "== como a pessoa"; su p -c /tmp/p/t; echo "== a pessoa, com a permissão dada"; echo 'polkit.addRule(function(a, s) { if (a.id.indexOf("org.freedesktop.packagekit.") == 0) return polkit.Result.YES; });' > /etc/polkit-1/rules.d/00-t.rules; sleep 2; su p -c /tmp/p/t; echo "== como root"; ./t; apt-get -s dist-upgrade | grep ^Inst
