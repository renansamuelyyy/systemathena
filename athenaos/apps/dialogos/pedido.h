#pragma once
// O que os portais têm em comum: os tipos do D-Bus deles e um pedido (abre o athena-dialogo, espera e devolve a resposta).
#include <QCoreApplication>
#include <QDBusAbstractAdaptor>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <functional>
#include <memory>

// filtros do portal: a(sa(us)) = [(nome, [(0 = "*.jpg" | 1 = "image/jpeg", padrão)])]
struct Regra { uint tipo = 0; QString padrao; };
struct Filtro { QString nome; QList<Regra> regras; };
// escolhas extras do app: a(ssa(ss)s) = [(id, rótulo, [(id, rótulo)], inicial)]
struct Opcao { QString id, rotulo; };
struct Escolha { QString id, rotulo; QList<Opcao> opcoes; QString inicial; };
Q_DECLARE_METATYPE(Regra) Q_DECLARE_METATYPE(Filtro) Q_DECLARE_METATYPE(Opcao) Q_DECLARE_METATYPE(Escolha)
Q_DECLARE_METATYPE(QList<Opcao>) Q_DECLARE_METATYPE(QList<Filtro>) Q_DECLARE_METATYPE(QList<Escolha>) Q_DECLARE_METATYPE(QList<Regra>)
inline QDBusArgument &operator<<(QDBusArgument &a, const Regra &r) { a.beginStructure(); a << r.tipo << r.padrao; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Regra &r) { a.beginStructure(); a >> r.tipo >> r.padrao; a.endStructure(); return a; }
inline QDBusArgument &operator<<(QDBusArgument &a, const Filtro &f) { a.beginStructure(); a << f.nome << f.regras; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Filtro &f) { a.beginStructure(); a >> f.nome >> f.regras; a.endStructure(); return a; }
inline QDBusArgument &operator<<(QDBusArgument &a, const Opcao &o) { a.beginStructure(); a << o.id << o.rotulo; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Opcao &o) { a.beginStructure(); a >> o.id >> o.rotulo; a.endStructure(); return a; }
inline QDBusArgument &operator<<(QDBusArgument &a, const Escolha &e) { a.beginStructure(); a << e.id << e.rotulo << e.opcoes << e.inicial; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Escolha &e) { a.beginStructure(); a >> e.id >> e.rotulo >> e.opcoes >> e.inicial; a.endStructure(); return a; }

template<typename T> T tirar(const QVariant &v) { return v.canConvert<QDBusArgument>() ? qdbus_cast<T>(v.value<QDBusArgument>()) : v.value<T>(); }
inline QString caminho(const QVariant &v) { QByteArray b = v.toByteArray(); if (b.isEmpty() && v.canConvert<QDBusArgument>()) b = qdbus_cast<QByteArray>(v.value<QDBusArgument>()); while (b.endsWith('\0')) b.chop(1); return QString::fromUtf8(b); }
inline QStringList caminhos(const QVariant &v) { QStringList r; for (QByteArray b : tirar<QList<QByteArray>>(v)) { while (b.endsWith('\0')) b.chop(1); r << QString::fromUtf8(b); } return r; }

inline QTimer *descanso = nullptr; inline int emAndamento = 0;       // meio minuto sem pedidos e o portal sai

// cada pedido é um objeto no endereço que o app deu: se o app desistir, ele chama Close e a janela some
class Pedido : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public:
    using Fim = std::function<void(uint, const QVariantMap &, const QJsonObject &)>;
    Pedido(const QString &onde, const QString &modo, const QJsonObject &dados, const QDBusMessage &msg, Fim fim) : m_onde(onde), m_msg(msg), m_fim(std::move(fim))
    {
        ++emAndamento; descanso->stop();
        QDBusConnection::sessionBus().registerObject(onde, this, QDBusConnection::ExportScriptableSlots);
        m_proc.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(&m_proc, &QProcess::finished, this, [this] { const QJsonObject r = QJsonDocument::fromJson(m_proc.readAllStandardOutput()).object(); responder(r); });
        connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) responder({}); });
        m_proc.start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {modo});
        m_proc.write(QJsonDocument(dados).toJson(QJsonDocument::Compact)); m_proc.closeWriteChannel();
    }
    ~Pedido() override { if (--emAndamento == 0) descanso->start(); }
public Q_SLOTS:
    Q_SCRIPTABLE void Close() { m_proc.disconnect(this); m_proc.terminate(); responder({}); }
private:
    void responder(const QJsonObject &r)
    {
        if (m_feito) return;
        m_feito = true;
        QDBusConnection::sessionBus().unregisterObject(m_onde);
        m_fim(r.value(QStringLiteral("ok")).toBool() ? 0 : 1, {}, r);
        deleteLater();
    }
    QString m_onde; QDBusMessage m_msg; Fim m_fim; QProcess m_proc; bool m_feito = false;
};
