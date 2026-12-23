#pragma once
// Ejetar na barra (desenho "Athena OS · Barra e doca", prancha 4): pendrives, HDs e cartões conectados.
// O ícone só aparece quando há algum. Tudo pelo UDisks2 (o mesmo serviço do Arquivos e do Unidades):
// ele avisa quando um aparelho entra, sai ou é montado; nada fica perguntando de tempos em tempos.
// Ejetar = desmontar cada partição e desligar o aparelho (PowerOff); se não der para desligar, Eject.
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QLocale>
#include <QMap>
#include <QDebug>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariant>
#include <sys/statvfs.h>

using UdProps = QMap<QString, QVariantMap>;
using UdObjs = QMap<QDBusObjectPath, UdProps>;
Q_DECLARE_METATYPE(UdProps)
Q_DECLARE_METATYPE(UdObjs)

class Removiveis : public QObject
{
    Q_OBJECT
    // [{drive, nome, sub, tipo: "pendrive"|"hd"|"ssd"|"cartao", ocupado}]
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)
    Q_PROPERTY(QString erro READ erro NOTIFY erroMudou)
public:
    explicit Removiveis(QObject *pai = nullptr) : QObject(pai)
    {
        qDBusRegisterMetaType<UdProps>();
        qDBusRegisterMetaType<UdObjs>();
        auto bus = QDBusConnection::systemBus();
        const QString svc = QStringLiteral("org.freedesktop.UDisks2");
        bus.connect(svc, QStringLiteral("/org/freedesktop/UDisks2"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
                    QStringLiteral("InterfacesAdded"), this, SLOT(pedirReler()));
        bus.connect(svc, QStringLiteral("/org/freedesktop/UDisks2"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
                    QStringLiteral("InterfacesRemoved"), this, SLOT(pedirReler()));
        // montou/desmontou (Filesystem.MountPoints) ou trocou a mídia: qualquer objeto do UDisks2
        bus.connect(svc, QString(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(pedirReler()));
        m_atraso.setSingleShot(true);
        m_atraso.setInterval(250);   // um pendrive entrando gera uma rajada de avisos: lê uma vez só
        connect(&m_atraso, &QTimer::timeout, this, &Removiveis::reler);
        reler();
    }
    QVariantList lista() const { return m_lista; }
    QString erro() const { return m_erro; }

    Q_INVOKABLE void ejetar(const QString &drive)
    {
        definirErro({});
        const QStringList partes = m_partes.value(drive);
        auto *pendentes = new int(0);
        auto *falhou = new bool(false);
        auto fim = [this, drive, pendentes, falhou]() {
            if (--*pendentes > 0) return;
            const bool f = *falhou;
            delete pendentes; delete falhou;
            if (!f) desligar(drive);
        };
        for (const QString &p : partes) {
            if (!m_montadas.contains(p)) continue;
            ++*pendentes;
            QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UDisks2"), p,
                                                            QStringLiteral("org.freedesktop.UDisks2.Filesystem"), QStringLiteral("Unmount"));
            m << QVariantMap();
            auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 60000), this);
            connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, falhou, fim, drive]() {
                w->deleteLater();
                if (w->isError()) {
                    *falhou = true;
                    const QString n = nomeDo(drive);
                    definirErro(w->error().name().endsWith(QLatin1String("DeviceBusy"))
                                    ? QStringLiteral("%1 está em uso por algum app. Feche o que estiver aberto dele e tente de novo.").arg(n)
                                    : QStringLiteral("Não deu para ejetar %1: %2").arg(n, w->error().message()));
                }
                fim();
            });
        }
        if (*pendentes == 0) { delete pendentes; delete falhou; desligar(drive); }
    }
    Q_INVOKABLE void ejetarTodos()
    {
        for (const QVariant &v : std::as_const(m_lista)) ejetar(v.toMap().value(QStringLiteral("drive")).toString());
    }

Q_SIGNALS:
    void mudou();
    void erroMudou();

private Q_SLOTS:
    void pedirReler() { m_atraso.start(); }

private:
    void definirErro(const QString &e)
    {
        if (e == m_erro) return;
        m_erro = e;
        Q_EMIT erroMudou();
    }
    QString nomeDo(const QString &drive) const
    {
        for (const QVariant &v : m_lista)
            if (v.toMap().value(QStringLiteral("drive")).toString() == drive) return v.toMap().value(QStringLiteral("nome")).toString();
        return QStringLiteral("O aparelho");
    }
    void desligar(const QString &drive)
    {
        const bool podeDesligar = m_podeDesligar.value(drive);
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UDisks2"), drive, QStringLiteral("org.freedesktop.UDisks2.Drive"),
                                                        podeDesligar ? QStringLiteral("PowerOff") : QStringLiteral("Eject"));
        m << QVariantMap();
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 60000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w]() {
            w->deleteLater();
            // desmontado já é seguro tirar; se o aparelho não aceita desligar/ejetar, ele some da lista do mesmo jeito
            if (w->isError()) qWarning() << "athena-barra: ejetar:" << w->error().message();
            reler();
        });
    }
    static QString tamanho(qulonglong b)
    {
        const QLocale br(QLocale::Portuguese, QLocale::Brazil);
        const char *un[] = {"B", "kB", "MB", "GB", "TB"};
        double v = double(b); int i = 0;
        while (v >= 1000 && i < 4) { v /= 1000; ++i; }
        return br.toString(v, 'f', v < 10 && i > 0 ? 1 : 0).replace(QStringLiteral(",0"), QString()) + QLatin1Char(' ') + QLatin1String(un[i]);
    }
    void reler()
    {
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UDisks2"), QStringLiteral("/org/freedesktop/UDisks2"),
                                                        QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects"));
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w]() {
            w->deleteLater();
            QDBusPendingReply<UdObjs> r = *w;
            if (r.isError()) return;
            montar(r.value());
        });
    }
    void montar(const UdObjs &objs)
    {
        const QString iDrive = QStringLiteral("org.freedesktop.UDisks2.Drive"), iBlock = QStringLiteral("org.freedesktop.UDisks2.Block"),
                      iFs = QStringLiteral("org.freedesktop.UDisks2.Filesystem");
        QMap<QString, QStringList> partes;
        QMap<QString, QString> rotulo, ponto;
        QSet<QString> montadas, daAthena;   // daAthena: o pendrive de onde o sistema está rodando não aparece para ejetar
        for (auto it = objs.cbegin(); it != objs.cend(); ++it) {
            const UdProps &p = it.value();
            if (!p.contains(iBlock) || !p.contains(iFs)) continue;
            const QVariantMap b = p.value(iBlock);
            if (b.value(QStringLiteral("HintIgnore")).toBool() || b.value(QStringLiteral("HintSystem")).toBool()) continue;
            const QString drive = b.value(QStringLiteral("Drive")).value<QDBusObjectPath>().path();
            if (drive.isEmpty() || drive == QLatin1String("/")) continue;
            const QString obj = it.key().path();
            partes[drive] << obj;
            if (rotulo.value(drive).isEmpty()) rotulo[drive] = b.value(QStringLiteral("IdLabel")).toString();
            const QVariant mp = p.value(iFs).value(QStringLiteral("MountPoints"));
            QList<QByteArray> pontos;
            mp.value<QDBusArgument>() >> pontos;
            if (!pontos.isEmpty()) {
                montadas.insert(obj);
                for (const QByteArray &m : std::as_const(pontos)) if (m.startsWith("/run/live/")) daAthena.insert(drive);
                if (ponto.value(drive).isEmpty()) ponto[drive] = QString::fromLocal8Bit(pontos.first()).remove(QChar(0));
            }
        }
        QVariantList lista;
        m_podeDesligar.clear();
        for (auto it = partes.cbegin(); it != partes.cend(); ++it) {
            const QVariantMap d = objs.value(QDBusObjectPath(it.key())).value(iDrive);
            if (d.isEmpty() || daAthena.contains(it.key())) continue;
            const QString bus = d.value(QStringLiteral("ConnectionBus")).toString();
            const bool removivel = d.value(QStringLiteral("Removable")).toBool() || d.value(QStringLiteral("MediaRemovable")).toBool()
                                   || bus == QLatin1String("usb") || bus == QLatin1String("sdio") || bus == QLatin1String("ieee1394");
            if (!removivel || d.value(QStringLiteral("Optical")).toBool()) continue;
            const qulonglong tam = d.value(QStringLiteral("Size")).toULongLong();
            const int rot = d.value(QStringLiteral("RotationRate")).toInt();
            QString tipo = QStringLiteral("pendrive");
            if (bus == QLatin1String("sdio") || d.value(QStringLiteral("Media")).toString().startsWith(QLatin1String("flash_sd"))) tipo = QStringLiteral("cartao");
            else if (rot > 0) tipo = QStringLiteral("hd");
            else if (tam > 512ULL * 1000 * 1000 * 1000) tipo = QStringLiteral("ssd");
            QString marca = d.value(QStringLiteral("Vendor")).toString().simplified();
            static const QStringList genericos = {QStringLiteral("usb"), QStringLiteral("generic"), QStringLiteral("mass"), QStringLiteral("qemu"), QStringLiteral("ata")};
            if (genericos.contains(marca.toLower())) marca.clear();
            const QString base = tipo == QLatin1String("cartao") ? QStringLiteral("Cartão de memória")
                               : tipo == QLatin1String("hd")     ? QStringLiteral("HD externo")
                               : tipo == QLatin1String("ssd")    ? QStringLiteral("SSD externo") : QStringLiteral("Pendrive");
            QString nome = marca.isEmpty() ? base : base + QLatin1Char(' ') + marca;
            const QString etiqueta = rotulo.value(it.key()).trimmed();
            if (marca.isEmpty() && !etiqueta.isEmpty() && etiqueta.compare(base, Qt::CaseInsensitive) != 0)
                nome = base + QStringLiteral(" “") + etiqueta + QStringLiteral("”");
            QString sub = tamanho(tam);
            const QString mp = ponto.value(it.key());
            struct statvfs s;
            if (!mp.isEmpty() && statvfs(mp.toLocal8Bit().constData(), &s) == 0)
                sub += QStringLiteral(" · %1 livres").arg(tamanho(qulonglong(s.f_bavail) * s.f_frsize));
            m_podeDesligar[it.key()] = d.value(QStringLiteral("CanPowerOff")).toBool();
            lista << QVariantMap{{QStringLiteral("drive"), it.key()}, {QStringLiteral("nome"), nome}, {QStringLiteral("sub"), sub}, {QStringLiteral("tipo"), tipo}};
        }
        m_partes = partes;
        m_montadas = montadas;
        if (lista != m_lista) {
            m_lista = lista;
            Q_EMIT mudou();
        }
    }

    QVariantList m_lista;
    QMap<QString, QStringList> m_partes;
    QMap<QString, bool> m_podeDesligar;
    QSet<QString> m_montadas;
    QString m_erro;
    QTimer m_atraso;
};
