#pragma once
// As janelas de Abrir e de Salvar da Athena, para os apps dela (QML: AbrirSalvar.abrir, AbrirSalvar.salvar). É o mesmo programa que atende
// os outros apps pelo portal; daqui ele é chamado direto, preso à janela que pediu.
#include <KWaylandExtras>
#include <KWindowSystem>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QJSEngine>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <QWindow>
#include <memory>
#include <sys/xattr.h>

class AbrirSalvar : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool aberta READ aberta NOTIFY mudou)
public:
    using QObject::QObject;
    bool aberta() const { return m_p; }
    // o: {titulo, filtros: [["Fotos", ["*.jpg", …]], …], varios, pasta (escolher uma pasta), em (onde começa: um caminho, fotos, videos, musicas, documentos, downloads, casa), botao}; fn recebe os endereços (url[])
    Q_INVOKABLE void abrir(const QVariantMap &o, const QJSValue &fn)
    {
        QJsonObject j = comum(o); j[QStringLiteral("varios")] = o.value(QStringLiteral("varios")).toBool(); j[QStringLiteral("soPasta")] = o.value(QStringLiteral("pasta")).toBool();
        pedir(QStringLiteral("abrir"), j, fn);
    }
    // o: {titulo, nome, filtros, em, filtro (índice)}; fn recebe o endereço (url) e o índice do filtro
    Q_INVOKABLE void salvar(const QVariantMap &o, const QJSValue &fn)
    {
        QJsonObject j = comum(o); j[QStringLiteral("nome")] = o.value(QStringLiteral("nome")).toString();
        pedir(QStringLiteral("salvar"), j, fn);
    }
Q_SIGNALS:
    void mudou();
private:
    static QJsonObject comum(const QVariantMap &o)
    {
        QJsonObject j{{QStringLiteral("app"), QGuiApplication::desktopFileName()}, {QStringLiteral("titulo"), o.value(QStringLiteral("titulo")).toString()}};
        if (o.contains(QStringLiteral("botao"))) j[QStringLiteral("aceitar")] = o.value(QStringLiteral("botao")).toString();
        QJsonArray fs; for (const QVariant &f : o.value(QStringLiteral("filtros")).toList()) { const QVariantList l = f.toList(); if (l.size() == 2) fs << QJsonObject{{QStringLiteral("nome"), l[0].toString()}, {QStringLiteral("padroes"), QJsonArray::fromStringList(l[1].toStringList())}}; }
        j[QStringLiteral("filtros")] = fs; j[QStringLiteral("filtroAtual")] = o.value(QStringLiteral("filtro")).toInt();
        QString em = o.value(QStringLiteral("em")).toString();
        static const QHash<QString, QStandardPaths::StandardLocation> onde{{QStringLiteral("fotos"), QStandardPaths::PicturesLocation}, {QStringLiteral("videos"), QStandardPaths::MoviesLocation}, {QStringLiteral("musicas"), QStandardPaths::MusicLocation}, {QStringLiteral("documentos"), QStandardPaths::DocumentsLocation}, {QStringLiteral("casa"), QStandardPaths::HomeLocation}, {QStringLiteral("downloads"), QStandardPaths::DownloadLocation}};
        if (const auto l = onde.constFind(em); l != onde.cend()) em = QStandardPaths::writableLocation(*l);
        if (!em.isEmpty()) j[QStringLiteral("pasta")] = em.startsWith(QLatin1String("file:")) ? QUrl(em).toLocalFile() : em;
        return j;
    }
    void pedir(const QString &modo, QJsonObject j, const QJSValue &fn)
    {
        if (m_p) return;
        auto *p = m_p = new QProcess(this); Q_EMIT mudou();
        p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(p, &QProcess::finished, this, [this, p, modo, fn] {
            const QJsonObject r = QJsonDocument::fromJson(p->readAllStandardOutput()).object(); fechou(p);
            const QJsonArray a = r.value(QStringLiteral("arquivos")).toArray(); if (!r.value(QStringLiteral("ok")).toBool() || a.isEmpty()) return;
            QJSValue f = fn; if (!f.isCallable()) return;
            if (modo == QLatin1String("abrir")) {
                QVariantList l; for (const QJsonValue &v : a) l << QUrl::fromLocalFile(v.toString());
                if (auto *e = qjsEngine(this)) f.call({e->toScriptValue(l)});
            } else {
                const QString c = a.first().toString(); if (auto *e = qjsEngine(this)) f.call({e->toScriptValue(QUrl::fromLocalFile(c)), QJSValue(r.value(QStringLiteral("filtro")).toInt())});
                QStringList et; for (const QJsonValue &v : r.value(QStringLiteral("etiquetas")).toArray()) et << v.toString();
                if (!et.isEmpty()) for (int t : {600, 4000}) QTimer::singleShot(t, this, [c, et] { const QByteArray n = QFile::encodeName(c), v = et.join(QLatin1Char(',')).toUtf8(); ::setxattr(n.constData(), "user.xdg.tags", v.constData(), size_t(v.size()), 0); });
            }
        });
        connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { qWarning("athena: a janela de escolher arquivos não abriu"); fechou(p); } });
        auto foi = std::make_shared<bool>(false);
        const auto ir = [p, modo, j, foi](const QString &pai) { if (*foi) return; *foi = true; QJsonObject k = j; if (!pai.isEmpty()) k[QStringLiteral("pai")] = QStringLiteral("wayland:") + pai; p->start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {modo}); p->write(QJsonDocument(k).toJson(QJsonDocument::Compact)); p->closeWriteChannel(); };
        // presa à janela que pediu (fica por cima dela e acompanha)
        QWindow *w = QGuiApplication::focusWindow(); if (!w || !KWindowSystem::isPlatformWayland()) { ir({}); return; }
        connect(KWaylandExtras::self(), &KWaylandExtras::windowExported, p, [w, ir](QWindow *q, const QString &h) { if (q == w) ir(h); });
        m_presa = w; KWaylandExtras::exportWindow(w);
        QTimer::singleShot(400, p, [ir] { ir({}); });
    }
    void fechou(QProcess *p) { if (m_presa) KWaylandExtras::unexportWindow(m_presa); m_presa = nullptr; m_p = nullptr; p->deleteLater(); Q_EMIT mudou(); }
    QProcess *m_p = nullptr; QPointer<QWindow> m_presa;
};
