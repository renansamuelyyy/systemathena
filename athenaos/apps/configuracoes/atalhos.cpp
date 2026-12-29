#include "atalhos.h"
#include <KApplicationTrader>
#include <KConfig>
#include <KConfigGroup>
#include <KKeySequenceRecorder>
#include <KService>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QFile>
#include <QWindow>

// as teclas viajam pelo D-Bus como a(ai): uma lista de combinações, cada uma com até quatro toques
struct TeclasDBus { QList<int> k; };
struct ModoDBus { int m = 0; };            // 0: exatamente esta combinação
Q_DECLARE_METATYPE(TeclasDBus)
Q_DECLARE_METATYPE(ModoDBus)
QDBusArgument &operator<<(QDBusArgument &a, const ModoDBus &t) { a.beginStructure(); a << t.m; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, ModoDBus &t) { a.beginStructure(); a >> t.m; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const TeclasDBus &t) { a.beginStructure(); a << t.k; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, TeclasDBus &t) { a.beginStructure(); a >> t.k; a.endStructure(); return a; }

namespace {
const QString S = QStringLiteral("org.kde.kglobalaccel"), C = QStringLiteral("/kglobalaccel"), I = QStringLiteral("org.kde.KGlobalAccel");
QList<TeclasDBus> paraDBus(const QList<QKeySequence> &l) { QList<TeclasDBus> r; for (const QKeySequence &s : l) { TeclasDBus t; for (int i = 0; i < 4; ++i) t.k << (i < s.count() ? s[i].toCombined() : 0); r << t; } return r; }
QList<QKeySequence> doDBus(const QList<TeclasDBus> &l) { QList<QKeySequence> r; for (const TeclasDBus &t : l) { const QKeySequence s(t.k.value(0), t.k.value(1), t.k.value(2), t.k.value(3)); if (!s.isEmpty()) r << s; } return r; }
QDBusMessage chamar(const char *metodo, const QVariantList &args) { auto m = QDBusMessage::createMethodCall(S, C, I, QLatin1String(metodo)); m.setArguments(args); return QDBusConnection::sessionBus().call(m, QDBus::Block, 3000); }
struct Pronta { const char *componente, *unica, *nome, *icone, *grupo; };
// o que aparece sempre, na ordem da tela
const Pronta PRONTAS[] = {
    {"athena-arquivos.desktop", "_launch", "Arquivos", "", "Apps"}, {"athena-terminal.desktop", "_launch", "Terminal", "", "Apps"}, {"athena-configuracoes.desktop", "_launch", "Configurações", "", "Apps"},
    {"athena-loja.desktop", "_launch", "Loja", "", "Apps"}, {"athena-monitor.desktop", "_launch", "Monitor", "", "Apps"}, {"athena-calculadora.desktop", "_launch", "Calculadora", "", "Apps"},
    {"kwin", "Walk Through Windows", "Trocar de janela", "", "Janelas"}, {"kwin", "Overview", "Ver todas as janelas", "", "Janelas"}, {"kwin", "Show Desktop", "Mostrar a área de trabalho", "", "Janelas"},
    {"kwin", "Window Close", "Fechar a janela", "", "Janelas"}, {"kwin", "Window Minimize", "Minimizar a janela", "", "Janelas"}, {"kwin", "Window Maximize", "Ampliar a janela", "", "Janelas"},
    {"kwin", "Window Quick Tile Left", "Janela na metade esquerda", "", "Janelas"}, {"kwin", "Window Quick Tile Right", "Janela na metade direita", "", "Janelas"},
    {"kwin", "Switch One Desktop to the Right", "Próxima área de trabalho", "", "Janelas"}, {"kwin", "Switch One Desktop to the Left", "Área de trabalho anterior", "", "Janelas"},
    {"kwin", "Kill Window", "Fechar à força uma janela travada", "", "Janelas"},
    {"plasmashell", "athena-busca", "Buscar", "", "Tela e textos"}, {"athena-print.desktop", "_launch", "Print da tela inteira", "", "Tela e textos"}, {"athena-captura.desktop", "_launch", "Capturar uma parte da tela", "", "Tela e textos"}, {"athena-gravar-tela.desktop", "_launch", "Gravar a tela", "", "Tela e textos"},
    {"athena-copiados.desktop", "_launch", "O que copiei antes", "", "Tela e textos"}, {"athena-emoji.desktop", "_launch", "Emojis", "", "Tela e textos"}, {"athena-telas.desktop", "_launch", "Escolher a tela (TV ou projetor)", "", "Tela e textos"},
    {"KDE Keyboard Layout Switcher", "Switch to Next Keyboard Layout", "Trocar o layout do teclado", "", "Tela e textos"},
    {"kwin", "view_zoom_in", "Aproximar a tela (Lupa)", "", "Tela e textos"}, {"kwin", "view_zoom_out", "Afastar a tela (Lupa)", "", "Tela e textos"}, {"kwin", "Invert", "Inverter as cores", "", "Tela e textos"},
    {"ksmserver", "Lock Session", "Bloquear a tela", "", "Tela e textos"}, {"ksmserver", "Log Out", "Desligar, reiniciar ou sair", "", "Tela e textos"}};
// combinações que os próprios apps usam o tempo todo: num atalho do sistema, elas parariam de funcionar neles
QString deTodosOsApps(const QKeySequence &s)
{
    static const QHash<QString, QString> t{{QStringLiteral("Ctrl+C"), QStringLiteral("copiar")}, {QStringLiteral("Ctrl+V"), QStringLiteral("colar")}, {QStringLiteral("Ctrl+X"), QStringLiteral("recortar")}, {QStringLiteral("Ctrl+Z"), QStringLiteral("desfazer")}, {QStringLiteral("Ctrl+Y"), QStringLiteral("refazer")},
        {QStringLiteral("Ctrl+A"), QStringLiteral("selecionar tudo")}, {QStringLiteral("Ctrl+S"), QStringLiteral("salvar")}, {QStringLiteral("Ctrl+F"), QStringLiteral("buscar")}, {QStringLiteral("Ctrl+P"), QStringLiteral("imprimir")}, {QStringLiteral("Ctrl+O"), QStringLiteral("abrir")}, {QStringLiteral("Ctrl+N"), QStringLiteral("abrir algo novo")},
        {QStringLiteral("Ctrl+W"), QStringLiteral("fechar uma aba ou janela")}, {QStringLiteral("Ctrl+T"), QStringLiteral("abrir uma aba")}, {QStringLiteral("Ctrl+R"), QStringLiteral("recarregar a página")}, {QStringLiteral("Ctrl+Tab"), QStringLiteral("trocar de aba")}, {QStringLiteral("Ctrl+L"), QStringLiteral("ir para o endereço")}};
    return t.value(s.toString(QKeySequence::PortableText));
}
QString id(const QString &c, const QString &u) { return c + QLatin1Char('|') + u; }
}

Atalhos::Atalhos(QObject *pai) : QObject(pai) { qDBusRegisterMetaType<ModoDBus>(); qDBusRegisterMetaType<TeclasDBus>(); qDBusRegisterMetaType<QList<TeclasDBus>>(); }
Atalhos::~Atalhos() = default;

QStringList Atalhos::endereco(const Acao &a) { return {a.componente, a.unica, a.componente == QLatin1String("kwin") ? QStringLiteral("KWin") : a.nome, a.nome}; }

void Atalhos::montar()
{
    if (!m_acoes.isEmpty()) return;
    // os padrões da Athena: o arquivo que cada conta nova recebe (o resto usa o padrão do próprio programa)
    const KConfig modelo(QStringLiteral("/etc/skel/.config/kglobalshortcutsrc"), KConfig::SimpleConfig);
    const auto lidos = [](const QString &v) { QList<QKeySequence> r; for (const QString &p : v.section(QLatin1Char(','), 0, 0).split(QLatin1Char('\t'))) if (!p.isEmpty() && p != QLatin1String("none")) r << QKeySequence::fromString(p, QKeySequence::PortableText); return r; };
    const auto por = [&](const QString &c, const QString &u, const QString &nome, const QString &icone, const QString &grupo) {
        Acao a{c, u, nome, icone, grupo, {}};
        const bool app = c.endsWith(QLatin1String(".desktop"));
        if (app) { const KService::Ptr s = KService::serviceByStorageId(c); if (!s) return; a.icone = grupo == QLatin1String("Apps") ? s->icon() : QString(); if (nome.isEmpty()) a.nome = s->name(); }
        const KConfigGroup g = app ? modelo.group(QStringLiteral("services")).group(c) : modelo.group(c);
        if (g.hasKey(u)) a.padrao = lidos(g.readEntry(u, QString()));
        else { const QDBusReply<QList<TeclasDBus>> r = chamar("defaultShortcutKeys", {endereco(a)}); if (r.isValid()) a.padrao = doDBus(r.value()); }
        m_acoes << a;
    };
    for (const Pronta &p : PRONTAS) por(QString::fromUtf8(p.componente), QString::fromUtf8(p.unica), QString::fromUtf8(p.nome), QString(), QString::fromUtf8(p.grupo));
    // os apps que a pessoa já ligou a um atalho
    const KConfig meu(QStringLiteral("kglobalshortcutsrc"), KConfig::NoGlobals);
    const QStringList escondidos{QStringLiteral("athena-camera.desktop")};
    for (const QString &c : meu.group(QStringLiteral("services")).groupList())
        if (!achar(id(c, QStringLiteral("_launch"))) && !escondidos.contains(c) && !lidos(meu.group(QStringLiteral("services")).group(c).readEntry("_launch", QString())).isEmpty()) por(c, QStringLiteral("_launch"), QString(), QString(), QStringLiteral("Apps"));
}

const Atalhos::Acao *Atalhos::achar(const QString &i) const { for (const Acao &a : m_acoes) if (id(a.componente, a.unica) == i) return &a; return nullptr; }

QList<QKeySequence> Atalhos::teclas(const Acao &a) const { const QDBusReply<QList<TeclasDBus>> r = chamar("shortcutKeys", {endereco(a)}); return r.isValid() ? doDBus(r.value()) : QList<QKeySequence>(); }

void Atalhos::definir(const Acao &a, const QList<QKeySequence> &l)
{
    chamar("doRegister", {endereco(a)});
    chamar("setForeignShortcutKeys", {endereco(a), QVariant::fromValue(paraDBus(l))});
}

QVariantList Atalhos::grupos()
{
    montar();
    QVariantList r;
    for (const QString &g : {QStringLiteral("Apps"), QStringLiteral("Janelas"), QStringLiteral("Tela e textos")}) {
        QVariantList itens;
        for (const Acao &a : std::as_const(m_acoes)) {
            if (a.grupo != g) continue;
            QStringList t; const QList<QKeySequence> l = teclas(a);
            for (const QKeySequence &s : l) t << s.toString(QKeySequence::PortableText);
            // as teclas especiais do teclado (a da calculadora, a de abrir pastas) valem junto, mas não são "o" atalho
            QStringList visiveis; for (const QString &x : std::as_const(t)) if (!x.startsWith(QLatin1String("Launch")) && !QStringList{QStringLiteral("Calculator"), QStringLiteral("Display"), QStringLiteral("WebCam"), QStringLiteral("Search")}.contains(x)) visiveis << x;
            itens << QVariantMap{{QStringLiteral("id"), id(a.componente, a.unica)}, {QStringLiteral("nome"), a.nome}, {QStringLiteral("icone"), a.icone}, {QStringLiteral("teclas"), visiveis}, {QStringLiteral("mudado"), l != a.padrao}};
        }
        r << QVariantMap{{QStringLiteral("titulo"), g}, {QStringLiteral("itens"), itens}};
    }
    return r;
}

// ── gravar
bool Atalhos::gravando() const { return m_gravador && m_gravador->isRecording(); }
QString Atalhos::parcial() const { return gravando() ? m_gravador->currentKeySequence().toString(QKeySequence::PortableText).section(QStringLiteral(", "), 0, 0) : QString(); }
void Atalhos::gravar(QWindow *janela)
{
    parar();
    m_gravador = std::make_unique<KKeySequenceRecorder>(janela);
    m_gravador->setMultiKeyShortcutsAllowed(false);
    m_gravador->setModifierlessAllowed(true);              // Print, F9… (letra sozinha é recusada em usar())
    m_gravador->setModifierOnlyAllowed(false);
    connect(m_gravador.get(), &KKeySequenceRecorder::currentKeySequenceChanged, this, &Atalhos::parcialMudou);
    connect(m_gravador.get(), &KKeySequenceRecorder::recordingChanged, this, &Atalhos::gravandoMudou);
    connect(m_gravador.get(), &KKeySequenceRecorder::gotKeySequence, this, [this](const QKeySequence &s) { const QString t = s.toString(QKeySequence::PortableText); QMetaObject::invokeMethod(this, [this, t] { Q_EMIT gravou(t); }, Qt::QueuedConnection); });
    m_gravador->startRecording();
}
void Atalhos::parar() { if (m_gravador && m_gravador->isRecording()) m_gravador->cancelRecording(); }

QVariantMap Atalhos::usar(const QString &i, const QString &texto)
{
    const Acao *a = achar(i); const QKeySequence s = QKeySequence::fromString(texto, QKeySequence::PortableText);
    if (!a || s.isEmpty()) return {{QStringLiteral("recusa"), QStringLiteral("Essa combinação não serve")}};
    const QKeyCombination k = s[0]; const bool soShift = !(k.keyboardModifiers() & ~(Qt::ShiftModifier | Qt::KeypadModifier));
    if (soShift && k.key() < Qt::Key_Escape) return {{QStringLiteral("recusa"), QStringLiteral("Uma letra sozinha é de escrever. Aperte junto com Meta, Ctrl ou Alt")}};
    if (soShift && (k.key() == Qt::Key_Return || k.key() == Qt::Key_Enter || k.key() == Qt::Key_Tab || k.key() == Qt::Key_Backspace || k.key() == Qt::Key_Delete || (k.key() >= Qt::Key_Home && k.key() <= Qt::Key_PageDown))) return {{QStringLiteral("recusa"), QStringLiteral("Essa tecla sozinha é usada para escrever e andar no texto. Aperte junto com Meta, Ctrl ou Alt")}};
    if (const QString o = deTodosOsApps(s); !o.isEmpty()) return {{QStringLiteral("recusa"), QStringLiteral("Nos apps, essa combinação serve para %1. Escolha outra").arg(o)}};
    // de quem é hoje?
    QDBusMessage m = QDBusMessage::createMethodCall(S, C, I, QStringLiteral("globalShortcutsByKey"));
    m.setArguments({QVariant::fromValue(paraDBus({s}).first()), QVariant::fromValue(ModoDBus{})});
    const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
    if (r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty()) {
        const QDBusArgument l = r.arguments().first().value<QDBusArgument>();
        l.beginArray();
        while (!l.atEnd()) {
            QString ctx, ctxNome, comp, compNome, un, unNome; QList<TeclasDBus> t1; QList<int> x1, x2;
            l.beginStructure(); l >> un >> unNome >> comp >> compNome >> ctx >> ctxNome >> x1 >> x2; l.endStructure();
            const QString outro = id(comp, un);
            if (outro == i || comp.isEmpty()) continue;
            const Acao *d = achar(outro);
            l.endArray();
            return {{QStringLiteral("donoId"), outro}, {QStringLiteral("dono"), d ? d->nome : unNome.isEmpty() ? compNome : unNome}, {QStringLiteral("donoIcone"), d ? d->icone : QString()}, {QStringLiteral("donoApp"), comp.endsWith(QLatin1String(".desktop"))}, {QStringLiteral("nome"), a->nome}, {QStringLiteral("icone"), a->icone}, {QStringLiteral("app"), a->componente.endsWith(QLatin1String(".desktop"))}};
        }
        l.endArray();
    }
    definir(*a, {s}); Q_EMIT mudou();
    return {{QStringLiteral("ok"), true}};
}
void Atalhos::tomar(const QString &i, const QString &texto)
{
    const QKeySequence s = QKeySequence::fromString(texto, QKeySequence::PortableText); const Acao *a = achar(i); if (!a || s.isEmpty()) return;
    const QVariantMap m = usar(i, texto);
    if (m.contains(QStringLiteral("donoId"))) {
        const QString o = m.value(QStringLiteral("donoId")).toString(); const Acao fora{o.section(QLatin1Char('|'), 0, 0), o.section(QLatin1Char('|'), 1), m.value(QStringLiteral("dono")).toString(), {}, {}, {}};
        const Acao *d = achar(o); const Acao &dono = d ? *d : fora;
        QList<QKeySequence> l = teclas(dono); l.removeAll(s); definir(dono, l);
        definir(*a, {s});
    }
    Q_EMIT mudou();
}
void Atalhos::tirar(const QString &i) { if (const Acao *a = achar(i)) { definir(*a, {}); Q_EMIT mudou(); } }
void Atalhos::voltar(const QString &i) { if (const Acao *a = achar(i)) { definir(*a, a->padrao); Q_EMIT mudou(); } }
void Atalhos::voltarTudo()
{
    montar();
    for (const Acao &a : std::as_const(m_acoes)) if (teclas(a) != a.padrao) definir(a, {});      // primeiro solta tudo, para ninguém ficar com a tecla do outro
    for (const Acao &a : std::as_const(m_acoes)) if (teclas(a) != a.padrao) definir(a, a.padrao);
    m_acoes.clear(); Q_EMIT mudou();
}
void Atalhos::adicionarApp(const QString &d)
{
    montar();
    if (achar(id(d, QStringLiteral("_launch")))) return;
    if (const KService::Ptr s = KService::serviceByStorageId(d)) { m_acoes << Acao{d, QStringLiteral("_launch"), s->name(), s->icon(), QStringLiteral("Apps"), {}}; Q_EMIT mudou(); }
}
QVariantList Atalhos::appsParaAdicionar()
{
    montar(); QVariantList r;
    KService::List l = KApplicationTrader::query([](const KService::Ptr &s) { return !s->noDisplay() && s->isApplication() && s->showInCurrentDesktop(); });
    std::sort(l.begin(), l.end(), [](const KService::Ptr &a, const KService::Ptr &b) { return QString::localeAwareCompare(a->name(), b->name()) < 0; });
    for (const KService::Ptr &s : std::as_const(l)) if (!achar(id(s->storageId(), QStringLiteral("_launch")))) r << QVariantMap{{QStringLiteral("id"), s->storageId()}, {QStringLiteral("nome"), s->name()}, {QStringLiteral("icone"), s->icon()}};
    return r;
}
