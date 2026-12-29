#pragma once
// Os widgets da área de trabalho (página Widgets): lê e muda as escolhas pelo próprio Plasma, na hora, sem o modo de edição do KDE.
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QVariantMap>

class Cartoes : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool pronto READ pronto NOTIFY mudou)               // a área de trabalho respondeu
    Q_PROPERTY(QVariantMap estado READ estado NOTIFY mudou)        // cartoes, cidade, lugar, relogio, itens, direita, linhas
public:
    using QObject::QObject;
    bool pronto() const { return m_pronto; }
    QVariantMap estado() const { return m_e; }
    Q_INVOKABLE void ler() { pedir(cabeca() + QStringLiteral("fala()")); }
    // muda uma escolha (ou várias): { cartoes: [...], cidade: "…", lugar: "lat;lon" }
    Q_INVOKABLE void mudar(const QVariantMap &m)
    {
        for (auto it = m.cbegin(); it != m.cend(); ++it) m_e[it.key()] = it.value();
        Q_EMIT mudou();
        pedir(cabeca() + QStringLiteral("por(%1, null); fala()").arg(json(m)));
    }
    // esquerda ou direita: os ícones da área de trabalho vão para o outro lado
    Q_INVOKABLE void lado(bool direita)
    {
        m_e[QStringLiteral("direita")] = direita; Q_EMIT mudou();
        pedir(cabeca() + QStringLiteral("por({}, %1); fala()").arg(direita ? QStringLiteral("true") : QStringLiteral("false")));
    }
Q_SIGNALS:
    void mudou();
private:
    static QString json(const QVariantMap &m) { return QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(m)).toJson(QJsonDocument::Compact)); }
    // aqui só se escreve a escolha: o próprio widget se encaixa no canto certo (nada é refeito)
    static QString cabeca()
    {
        return QStringLiteral(R"JS(
const W = 'org.athena.widgets', chaves = ['cartoes', 'cidade', 'lugar', 'relogio', 'itens'];
const lista = (v) => Array.isArray(v) ? v.map(String) : String(v === undefined || v === null ? '' : v).split(',').filter((x) => x);
let area = null, w = null;
for (const d of desktops()) { const l = d.widgets(W); if (l.length) { area = d; w = l[0]; break } }
if (!area) area = desktops().find((d) => d.screen === 0) || desktops()[0];
const tela = screenGeometry(area.screen), linhas = Math.floor((Math.max(600, tela.height) - 150 + 16) / 174);
function le() { const c = {}; if (w) { w.currentConfigGroup = ['General']; for (const k of chaves) c[k] = w.readConfig(k); c.alvoX = Number(w.readConfig('alvoX')) || 24 } return c }
function direita() { return !!w && (le().alvoX > tela.width / 2) }
function por(m, lado) {
    if (!w) { w = area.addWidget(W, 4, 4, 400, 620); w.currentConfigGroup = ['General'] }
    w.currentConfigGroup = ['General'];
    if (lado !== null) { w.writeConfig('alvoX', lado ? tela.width - 24 - 332 : 24); area.currentConfigGroup = ['General']; area.writeConfig('alignment', lado ? 0 : 1); area.reloadConfig() }
    for (const k in m) w.writeConfig(k, chaves.indexOf(k) === 0 || k === 'itens' ? lista(m[k]) : m[k]);
    w.reloadConfig()
}
function fala() { const c = le(); print('ATHENA' + JSON.stringify({ cartoes: lista(c.cartoes), cidade: String(c.cidade || ''), lugar: String(c.lugar || ''), relogio: String(c.relogio || ''), itens: lista(c.itens), direita: direita(), linhas: linhas, tem: !!w })) }
)JS");
    }
    void pedir(const QString &js)
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"), QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
        m << js; const int g = ++m_vez;
        auto *v = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
        connect(v, &QDBusPendingCallWatcher::finished, this, [this, v, g] {
            v->deleteLater(); const QDBusPendingReply<QString> r = *v;
            if (r.isError()) qWarning() << "athena-configuracoes: widgets" << r.error().message();
            if (g != m_vez || r.isError()) return;       // já veio outro pedido: vale a resposta dele
            const QString t = r.value(); const int i = t.indexOf(QLatin1String("ATHENA{")); if (i < 0) { qWarning().noquote() << "athena-configuracoes: widgets" << t.left(400); return; }
            m_e = QJsonDocument::fromJson(t.mid(i + 6).section(QLatin1Char('\n'), 0, 0).toUtf8()).object().toVariantMap(); m_pronto = true; Q_EMIT mudou();
        });
    }
    bool m_pronto = false; QVariantMap m_e; int m_vez = 0;
};
