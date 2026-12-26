#include "fortes.h"
#include "rastros.h"
#include "cofres.h"
#include "forte.h"
#include "pecas.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QPointer>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUuid>
#include <QtConcurrent/QtConcurrent>
#include <fcntl.h>
#include <unistd.h>

using namespace Forte;

namespace
{
const QString S(const char *t) { return QString::fromUtf8(t); }

QString pastaDados() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/cofres"); }
QString arquivoCofre(const QString &id) { return pastaDados() + QLatin1Char('/') + id + QStringLiteral(".cofre"); }
QString arquivoMeta(const QString &id) { return pastaDados() + QLatin1Char('/') + id + QStringLiteral(".meta"); }
QString b64(const QByteArray &b) { return QString::fromLatin1(b.toBase64()); }
QByteArray deB64(const QJsonValue &v) { return QByteArray::fromBase64(v.toString().toLatin1()); }

QJsonObject lerMeta(const QString &id)
{
    QFile f(arquivoMeta(id));
    return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
}
bool gravarMeta(const QString &id, const QJsonObject &m)
{
    QSaveFile f(arquivoMeta(id));
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    f.write(QJsonDocument(m).toJson(QJsonDocument::Compact));
    return f.commit();
}

// a "senha esticada" (Argon2id) com o sal do cofre
QByteArray esticar(const QString &senha, const QJsonObject &m)
{
    QByteArray s = senha.toUtf8();
    QByteArray a = argon(s, deB64(m.value(QStringLiteral("sal"))), quint32(m.value(QStringLiteral("memoria")).toInt(512 * 1024)), 3);
    limpar(s);
    return a;
}
// a chave do cofre escondido: só a senha escondida (nada guardado sobre ele), Argon2id ainda mais caro
QByteArray chaveEscondida(const QString &senha, const QJsonObject &m)
{
    QByteArray s = senha.toUtf8();
    QByteArray a = argon(s, deB64(m.value(QStringLiteral("salEscondido"))), 1024 * 1024, 4);
    limpar(s);
    QByteArray k = hkdf(a, "athena-cofre escondido", 64);
    limpar(a);
    return k;
}

// ── serviço do sistema (abre e tranca as áreas do arquivo)
QString sistema(const QString &metodo, const QVariantList &args)
{
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Cofre"), QStringLiteral("/org/athena/Cofre"), QStringLiteral("org.athena.Cofre1"), metodo);
    m.setArguments(args);
    m.setInteractiveAuthorizationAllowed(true);
    const QDBusMessage r = QDBusConnection::systemBus().call(m, QDBus::Block, 600000);
    if (r.type() != QDBusMessage::ReplyMessage) return QStringLiteral("erro: ") + r.errorMessage();
    return r.arguments().value(0).toString();
}
QString abrirArea(const QString &id, quint64 inicio, quint64 tamanho, QByteArray &k, const QString &nome, bool formatar)
{
    const QString r = sistema(QStringLiteral("Abrir"), {arquivoCofre(id), qulonglong(inicio), qulonglong(tamanho), k, nome, formatar});
    return r;
}
QString nomeMapa(const QString &arquivo, quint64 inicio)
{
    const QString real = QFileInfo(arquivo).canonicalFilePath();
    const QByteArray h = QCryptographicHash::hash((real + QLatin1Char('|') + QString::number(inicio)).toUtf8(), QCryptographicHash::Sha256).toHex().left(16);
    return QStringLiteral("athena-cofre-%1-%2").arg(::getuid()).arg(QString::fromLatin1(h));
}
bool mapaAberto(const QString &mapa) { return QFile::exists(QStringLiteral("/dev/mapper/") + mapa); }

// segredos das chaves físicas cadastradas que estão conectadas agora: {id da chave -> segredo}
struct Segredo {
    QString chave, tipo, nome, onde;
    QByteArray valor;
};
QList<Segredo> segredosPresentes(const QString &cofre, const QJsonObject &m, const std::function<void()> &aoTocar, bool todos = false, QStringList *faltando = nullptr)
{
    QList<Segredo> r;
    const QVariantList discos = Pendrive::montados();
    QStringList fidos;
    bool fidosLidos = false;
    for (const QJsonValue &v : m.value(QStringLiteral("chaves")).toArray()) {
        const QJsonObject c = v.toObject();
        const QString id = c.value(QStringLiteral("id")).toString(), tipo = c.value(QStringLiteral("tipo")).toString();
        bool achou = false;
        if (tipo == QLatin1String("pendrive")) {
            for (const QVariant &d : discos) {
                const QString raiz = d.toMap().value(QStringLiteral("raiz")).toString();
                QFile f(Pendrive::arquivoChave(raiz, cofre, id));
                if (f.exists() && f.open(QIODevice::ReadOnly)) {
                    r.append({id, tipo, c.value(QStringLiteral("nome")).toString(), raiz, f.read(64)});
                    achou = true;
                    break;
                }
            }
        } else if (tipo == QLatin1String("fido")) {
            if (!fidosLidos) { fidos = Fido::dispositivos(); fidosLidos = true; }
            for (const QString &dev : std::as_const(fidos)) {
                if (aoTocar) aoTocar();
                QByteArray s;
                if (Fido::segredo(dev, deB64(c.value(QStringLiteral("credencial"))), deB64(c.value(QStringLiteral("salFido"))), &s)) {
                    r.append({id, tipo, c.value(QStringLiteral("nome")).toString(), dev, s});
                    achou = true;
                    break;
                }
            }
        }
        if (!achou && faltando) faltando->append(c.value(QStringLiteral("nome")).toString());
        if (achou && !todos) break;   // para abrir basta uma
    }
    return r;
}

// chave do meio (M) e segredo do chip (T) a partir da senha e de uma chave presente.
// erro: "senha", "semchave", "travado"
struct Abertura {
    QByteArray M, T, a;
    QString chave, erro;
    QList<Segredo> segredos;
    void limparTudo()
    {
        limpar(M); limpar(T); limpar(a);
        for (Segredo &s : segredos) limpar(s.valor);
    }
};
Abertura abrirFechaduras(const QString &cofre, const QJsonObject &m, const QString &senha, const std::function<void()> &aoTocar, bool todasAsChaves = false)
{
    Abertura ab;
    ab.a = esticar(senha, m);
    if (ab.a.isEmpty()) { ab.erro = QStringLiteral("erro"); return ab; }
    if (m.contains(QStringLiteral("chip"))) {
        const QJsonObject c = m.value(QStringLiteral("chip")).toObject();
        bool travado = false;
        QByteArray auth = hkdf(ab.a, "athena-cofre chip", 32);
        const bool ok = Tpm::abrir(auth, deB64(c.value(QStringLiteral("pub"))), deB64(c.value(QStringLiteral("priv"))), &ab.T, &travado);
        limpar(auth);
        if (!ok) { ab.erro = travado ? QStringLiteral("travado") : (Tpm::presente() ? QStringLiteral("senha") : QStringLiteral("semchip")); return ab; }
    }
    QStringList faltando;
    ab.segredos = segredosPresentes(cofre, m, aoTocar, todasAsChaves, &faltando);
    if (ab.segredos.isEmpty()) { ab.erro = QStringLiteral("semchave"); return ab; }
    if (todasAsChaves && !faltando.isEmpty()) { ab.erro = QStringLiteral("faltam:") + faltando.join(QStringLiteral(", ")); return ab; }
    const QJsonArray chaves = m.value(QStringLiteral("chaves")).toArray();
    for (const Segredo &s : std::as_const(ab.segredos)) {
        for (const QJsonValue &v : chaves) {
            const QJsonObject c = v.toObject();
            if (c.value(QStringLiteral("id")).toString() != s.chave) continue;
            QByteArray k = ab.a + s.valor + ab.T;
            const bool ok = abrirSelo(k, deB64(c.value(QStringLiteral("selo"))), "chave " + s.chave.toUtf8(), &ab.M);
            limpar(k);
            if (ok) { ab.chave = s.chave; return ab; }
        }
    }
    ab.erro = QStringLiteral("senha");
    return ab;
}
QByteArray chaveDosDados(const QJsonObject &m, const QByteArray &M, const QByteArray &T)
{
    QByteArray k = M + T, K;
    const bool ok = abrirSelo(k, deB64(m.value(QStringLiteral("fechadura"))), "dados", &K);
    limpar(k);
    return ok ? K : QByteArray();
}

// nova chave física: segredo + selo da chave do meio
bool cadastrarChave(const QString &cofre, const QVariantMap &c, const QByteArray &a, const QByteArray &T, const QByteArray &M, QJsonObject *saida,
                    const std::function<void()> &aoTocar)
{
    const QString id = QUuid::createUuid().toString(QUuid::Id128).left(10);
    const QString tipo = c.value(QStringLiteral("tipo")).toString();
    QJsonObject o{{QStringLiteral("id"), id}, {QStringLiteral("tipo"), tipo}, {QStringLiteral("nome"), c.value(QStringLiteral("nome")).toString()},
                  {QStringLiteral("criada"), QDateTime::currentMSecsSinceEpoch()}, {QStringLiteral("usada"), QDateTime::currentMSecsSinceEpoch()}};
    QByteArray s;
    if (tipo == QLatin1String("pendrive")) {
        const QString raiz = c.value(QStringLiteral("raiz")).toString();
        s = aleatorio(64);
        const QString arq = Pendrive::arquivoChave(raiz, cofre, id);
        QDir().mkpath(QFileInfo(arq).path());
        QFile f(arq);
        if (!f.open(QIODevice::WriteOnly) || f.write(s) != 64 || !f.flush()) { limpar(s); return false; }
        ::fsync(f.handle());
        f.close();
    } else if (tipo == QLatin1String("fido")) {
        const QString dev = c.value(QStringLiteral("dispositivo")).toString();
        QByteArray cred;
        if (aoTocar) aoTocar();
        if (!Fido::criar(dev, &cred)) return false;
        const QByteArray sal = aleatorio(32);
        if (aoTocar) aoTocar();
        if (!Fido::segredo(dev, cred, sal, &s)) return false;
        o.insert(QStringLiteral("credencial"), b64(cred));
        o.insert(QStringLiteral("salFido"), b64(sal));
    } else
        return false;
    QByteArray k = a + s + T;
    const QByteArray selo = selar(k, M, "chave " + id.toUtf8());
    limpar(k);
    limpar(s);
    if (selo.isEmpty()) return false;
    o.insert(QStringLiteral("selo"), b64(selo));
    *saida = o;
    return true;
}

// arruma chip + chaves + fechadura de dados para uma senha nova (criar e refazer)
bool montarFechaduras(const QString &cofre, QJsonObject &m, const QString &senha, bool chip, const QVariantList &chaves, const QByteArray &K, QString *erro,
                      const std::function<void()> &aoTocar)
{
    m.insert(QStringLiteral("sal"), b64(aleatorio(16)));
    m.insert(QStringLiteral("memoria"), 512 * 1024);
    QByteArray a = esticar(senha, m), T, M = aleatorio(32);
    m.remove(QStringLiteral("chip"));
    if (chip) {
        T = aleatorio(32);
        QByteArray auth = hkdf(a, "athena-cofre chip", 32), pub, priv;
        const bool ok = Tpm::selar(auth, T, &pub, &priv);
        limpar(auth);
        if (!ok) { limpar(a); limpar(T); limpar(M); *erro = S("Não deu para usar o chip de segurança deste computador."); return false; }
        Tpm::limitarTentativas();
        m.insert(QStringLiteral("chip"), QJsonObject{{QStringLiteral("pub"), b64(pub)}, {QStringLiteral("priv"), b64(priv)}});
    }
    QJsonArray lista;
    for (const QVariant &c : chaves) {
        QJsonObject o;
        if (!cadastrarChave(cofre, c.toMap(), a, T, M, &o, aoTocar)) {
            limpar(a); limpar(T); limpar(M);
            *erro = S("Não deu para cadastrar a chave “%1”.").arg(c.toMap().value(QStringLiteral("nome")).toString());
            return false;
        }
        lista.append(o);
    }
    QByteArray k = M + T;
    const QByteArray fech = selar(k, K, "dados");
    limpar(k); limpar(a); limpar(T); limpar(M);
    m.insert(QStringLiteral("chaves"), lista);
    m.insert(QStringLiteral("fechadura"), b64(fech));
    m.remove(QStringLiteral("panico"));
    m.remove(QStringLiteral("destruido"));
    return !fech.isEmpty();
}

bool selarRecuperacao(QJsonObject &m, const QString &codigo, const QByteArray &K)
{
    QByteArray c = normalizarCodigo(codigo);
    if (c.isEmpty()) return false;
    const QByteArray sal = aleatorio(16);
    QByteArray r = argon(c, sal, 256 * 1024, 3);
    limpar(c);
    const QByteArray selo = selar(r, K, "recuperacao");
    limpar(r);
    m.insert(QStringLiteral("recuperacao"), QJsonObject{{QStringLiteral("sal"), b64(sal)}, {QStringLiteral("selo"), b64(selo)},
                                                      {QStringLiteral("criado"), QDateTime::currentMSecsSinceEpoch()}});
    return !selo.isEmpty();
}
QByteArray abrirRecuperacao(const QJsonObject &m, const QString &codigo)
{
    QByteArray c = normalizarCodigo(codigo);
    if (c.isEmpty()) return {};
    const QJsonObject r = m.value(QStringLiteral("recuperacao")).toObject();
    QByteArray k = argon(c, deB64(r.value(QStringLiteral("sal"))), 256 * 1024, 3), K;
    limpar(c);
    const bool ok = abrirSelo(k, deB64(r.value(QStringLiteral("selo"))), "recuperacao", &K);
    limpar(k);
    return ok ? K : QByteArray();
}

int distancia(const QString &a, const QString &b)
{
    QVector<int> ant(b.size() + 1), cur(b.size() + 1);
    for (int j = 0; j <= b.size(); ++j) ant[j] = j;
    for (int i = 1; i <= a.size(); ++i) {
        cur[0] = i;
        for (int j = 1; j <= b.size(); ++j) cur[j] = std::min({ant[j] + 1, cur[j - 1] + 1, ant[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)});
        std::swap(ant, cur);
    }
    return ant[b.size()];
}

QString mensagem(const QString &erro)
{
    if (erro == QLatin1String("senha")) return S("Senha ou chave errada.");
    if (erro == QLatin1String("semchave")) return S("Conecte ou encoste a chave física.");
    if (erro == QLatin1String("travado")) return S("Tentativas demais. O chip liberou o bloqueio por alguns minutos: espere e tente de novo.");
    if (erro == QLatin1String("semchip")) return S("Este cofre só abre no computador em que foi criado (ou com o código de recuperação).");
    if (erro.startsWith(QLatin1String("faltam:"))) return S("Conecte todas as chaves cadastradas (faltam: %1).").arg(erro.mid(7));
    return S("Não deu para concluir.");
}
}

Fortes::Fortes(Cofres *cofres, QObject *pai) : QObject(pai), m_cofres(cofres)
{
    m_olharDiscos.setInterval(1500);
    connect(&m_olharDiscos, &QTimer::timeout, this, &Fortes::lerDiscos);
    m_olharDiscos.start();
    lerDiscos();
}

bool Fortes::temChip() const { return Tpm::presente(); }
bool Fortes::temFido() const { return Fido::disponivel(); }

void Fortes::lerDiscos()
{
    const QVariantList d = Pendrive::montados();
    // dispositivos FIDO: /dev/hidraw* aparece e some com a chave; só pergunta ao fido2-token quando muda
    static QStringList hid;
    QStringList agora = QDir(QStringLiteral("/dev")).entryList({QStringLiteral("hidraw*")}, QDir::System);
    QVariantList f = m_fido;
    if (agora != hid) {
        hid = agora;
        f.clear();
        if (Fido::disponivel())
            for (const QString &dev : Fido::dispositivos()) f.append(QVariantMap{{QStringLiteral("dispositivo"), dev}, {QStringLiteral("nome"), Fido::nome(dev)}});
    }
    if (d != m_discos || f != m_fido) { m_discos = d; m_fido = f; Q_EMIT discosMudaram(); }
}

void Fortes::setOcupado(bool o, const QString &etapa)
{
    m_ocupado = o;
    m_etapa = etapa;
    Q_EMIT ocupadoMudou();
}
void Fortes::setEtapa(const QString &e)
{
    m_etapa = e;
    Q_EMIT ocupadoMudou();
}

void Fortes::emSegundoPlano(const QString &acao, std::function<QPair<bool, QString>()> trabalho)
{
    if (m_ocupado) return;
    setOcupado(true, m_etapa);
    QPointer<Fortes> eu(this);
    (void)QtConcurrent::run([eu, acao, trabalho] {
        const QPair<bool, QString> r = trabalho();
        QMetaObject::invokeMethod(qApp, [eu, acao, r] {
            if (!eu) return;
            eu->setOcupado(false);
            eu->m_cofres->recarregar();
            Q_EMIT eu->resultado(acao, r.first, r.second);
        }, Qt::QueuedConnection);
    });
}

QString Fortes::codigoNovo() { return gerarCodigo(); }
QString Fortes::grupo(const QString &codigo, int i) { return codigo.split(QLatin1Char('-')).value(i); }

int Fortes::forca(const QString &senha)
{
    // estimativa simples: tamanho e variedade (letras, números, símbolos)
    int classes = 0;
    bool min = false, mai = false, num = false, sim = false;
    for (QChar c : senha) {
        if (c.isLower()) min = true;
        else if (c.isUpper()) mai = true;
        else if (c.isDigit()) num = true;
        else sim = true;
    }
    classes = int(min) + int(mai) + int(num) + int(sim);
    const double bits = senha.size() * std::log2(std::max(10, (min ? 26 : 0) + (mai ? 26 : 0) + (num ? 10 : 0) + (sim ? 33 : 0)));
    if (senha.size() < 8) return 0;
    if (bits < 50) return 1;
    if (bits < 70 || classes < 2) return 2;
    if (bits < 90) return 3;
    return 4;
}

bool Fortes::parecidas(const QString &a, const QString &b)
{
    const QString x = a.toLower(), y = b.toLower();
    return x.contains(y) || y.contains(x) || distancia(x, y) < 4;
}

void Fortes::criar(const QString &nomeDado, const QString &senha, int tamanhoGB, bool chip, const QVariantList &chaves, const QString &codigo)
{
    QString nome = nomeDado.trimmed();
    nome.remove(QLatin1Char('/'));
    if (nome.isEmpty() || nome.startsWith(QLatin1Char('.'))) { Q_EMIT resultado(QStringLiteral("criar"), false, S("Dê um nome para o cofre.")); return; }
    if (chaves.isEmpty()) { Q_EMIT resultado(QStringLiteral("criar"), false, S("Cadastre pelo menos uma chave física.")); return; }
    if (m_cofres->existeNome(nome)) { Q_EMIT resultado(QStringLiteral("criar"), false, S("Já existe um cofre com esse nome.")); return; }
    const quint64 total = quint64(std::max(1, tamanhoGB)) * 1024ull * MiB;
    QDir().mkpath(pastaDados());
    if (quint64(QStorageInfo(pastaDados()).bytesAvailable()) < total + 512 * MiB) {
        Q_EMIT resultado(QStringLiteral("criar"), false, S("Não há espaço livre suficiente para um cofre de %1 GB.").arg(tamanhoGB));
        return;
    }
    const QString id = QUuid::createUuid().toString(QUuid::Id128).left(12);
    setEtapa(S("Preparando o cofre… 0%"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("criar"), [=]() -> QPair<bool, QString> {
        const QString arq = arquivoCofre(id);
        {
            const int fd = ::open(QFile::encodeName(arq).constData(), O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0600);
            if (fd < 0) return {false, S("Não deu para criar o arquivo do cofre.")};
            const int r = ::posix_fallocate(fd, 0, off_t(total));
            ::close(fd);
            if (r != 0) { QFile::remove(arq); return {false, S("Não há espaço livre suficiente.")}; }
        }
        // 1. o arquivo inteiro vira ruído (o que for do cofre ou da reserva fica indistinguível)
        const bool cheio = encher(arq, 0, total, [eu](double p) {
            QMetaObject::invokeMethod(qApp, [eu, p] { if (eu) eu->setEtapa(S("Preparando o cofre… %1%").arg(int(p * 80))); });
            return true;
        });
        auto desistir = [&](const QString &msg) -> QPair<bool, QString> {
            QFile::remove(arq);
            QFile::remove(arquivoMeta(id));
            return {false, msg};
        };
        if (!cheio) return desistir(S("Não deu para preparar o arquivo do cofre."));
        QMetaObject::invokeMethod(qApp, [eu] { if (eu) eu->setEtapa(S("Cadastrando as chaves…")); });
        // 2. chaves e fechaduras
        QByteArray K = aleatorio(64);
        QJsonObject m{{QStringLiteral("v"), 1}, {QStringLiteral("tamanho"), double(total)}, {QStringLiteral("salEscondido"), b64(aleatorio(16))},
                      {QStringLiteral("criado"), QDateTime::currentMSecsSinceEpoch()}};
        QString erro;
        if (!montarFechaduras(id, m, senha, chip, chaves, K, &erro, aoTocar)) { limpar(K); return desistir(erro); }
        if (!selarRecuperacao(m, codigo, K)) { limpar(K); return desistir(S("Código de recuperação inválido.")); }
        if (!gravarMeta(id, m)) { limpar(K); return desistir(S("Não deu para guardar as fechaduras do cofre.")); }
        // 3. o sistema de arquivos e a primeira abertura
        QMetaObject::invokeMethod(qApp, [eu] { if (eu) eu->setEtapa(S("Preparando o cofre… 90%")); });
        const Areas ar = areas(total);
        QString r = abrirArea(id, ar.cofreInicio, ar.cofreTamanho, K, nome, true);
        if (r.isEmpty()) r = abrirArea(id, ar.cofreInicio, ar.cofreTamanho, K, nome, false);
        limpar(K);
        if (!r.isEmpty()) return desistir(S("Não deu para abrir o cofre novo (%1).").arg(r));
        QMetaObject::invokeMethod(qApp, [eu, id, nome] {
            if (!eu) return;
            eu->m_cofres->adicionar(QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), nome}, {QStringLiteral("forte"), true},
                                                {QStringLiteral("criado"), double(QDateTime::currentMSecsSinceEpoch())}, {QStringLiteral("trancarApos"), 15},
                                                {QStringLiteral("trancarTela"), true}, {QStringLiteral("trancarSuspender"), true}, {QStringLiteral("trancarChave"), true},
                                                {QStringLiteral("treino"), QStringLiteral("mes")}, {QStringLiteral("treinoUltimo"), double(QDateTime::currentMSecsSinceEpoch())}});
            eu->vigiar();
        });
        return {true, id};
    });
}

void Fortes::destrancar(const QString &id, const QString &senha)
{
    const QVariantMap c = m_cofres->cofre(id);
    if (c.isEmpty()) return;
    const QString nome = c.value(QStringLiteral("nome")).toString();
    setEtapa(S("Destrancando…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("destrancar"), [=]() -> QPair<bool, QString> {
        QJsonObject m = lerMeta(id);
        if (m.isEmpty()) return {false, S("As fechaduras deste cofre sumiram (use o código de recuperação).")};
        // senha de pânico: apaga as fechaduras (menos a do código de recuperação) e responde como senha errada
        if (m.contains(QStringLiteral("panico"))) {
            const QJsonObject p = m.value(QStringLiteral("panico")).toObject();
            QByteArray s = senha.toUtf8();
            QByteArray h = argon(s, deB64(p.value(QStringLiteral("sal"))), 512 * 1024, 3);
            limpar(s);
            const bool panico = iguais(h, deB64(p.value(QStringLiteral("hash"))));
            limpar(h);
            if (panico) {
                QJsonObject n{{QStringLiteral("v"), 1}, {QStringLiteral("tamanho"), m.value(QStringLiteral("tamanho"))},
                              {QStringLiteral("salEscondido"), m.value(QStringLiteral("salEscondido"))}, {QStringLiteral("recuperacao"), m.value(QStringLiteral("recuperacao"))},
                              {QStringLiteral("sal"), b64(aleatorio(16))}, {QStringLiteral("chaves"), QJsonArray()}, {QStringLiteral("destruido"), true}};
                gravarMeta(id, n);
                return {false, mensagem(QStringLiteral("senha"))};
            }
        }
        const Areas ar = areas(quint64(m.value(QStringLiteral("tamanho")).toDouble()));
        Abertura ab = abrirFechaduras(id, m, senha, aoTocar);
        if (ab.erro.isEmpty()) {
            QByteArray K = chaveDosDados(m, ab.M, ab.T);
            const QString chaveUsada = ab.chave;
            QString onde;
            for (const Segredo &s : std::as_const(ab.segredos))
                if (s.chave == chaveUsada) onde = s.tipo + QLatin1Char('|') + s.onde;
            ab.limparTudo();
            if (K.isEmpty()) return {false, mensagem(QStringLiteral("senha"))};
            const QString r = abrirArea(id, ar.cofreInicio, ar.cofreTamanho, K, nome, false);
            limpar(K);
            if (!r.isEmpty()) return {false, S("Não deu para abrir o cofre (%1).").arg(r)};
            // marca a chave como usada e anota com o que abriu (para trancar se ela sair)
            QJsonArray l = m.value(QStringLiteral("chaves")).toArray();
            for (QJsonValueRef v : l) {
                QJsonObject o = v.toObject();
                if (o.value(QStringLiteral("id")).toString() == chaveUsada) { o.insert(QStringLiteral("usada"), QDateTime::currentMSecsSinceEpoch()); v = o; }
            }
            m.insert(QStringLiteral("chaves"), l);
            gravarMeta(id, m);
            QMetaObject::invokeMethod(qApp, [eu, id, onde] { if (eu) { eu->m_cofres->anotarAberto(id, onde); eu->vigiar(); } });
            return {true, id};
        }
        const QString erro = ab.erro;
        ab.limparTudo();
        if (erro == QLatin1String("travado")) return {false, mensagem(erro)};
        // não abriu o cofre: talvez seja a senha do cofre escondido (na reserva)
        QByteArray Ke = chaveEscondida(senha, m);
        const QString r = abrirArea(id, ar.reservaInicio, ar.reservaTamanho, Ke, nome, false);
        limpar(Ke);
        if (r.isEmpty()) {
            QMetaObject::invokeMethod(qApp, [eu, id] { if (eu) { eu->m_cofres->anotarAberto(id, QString()); eu->vigiar(); } });
            return {true, id};
        }
        return {false, mensagem(erro)};
    });
}

void Fortes::destrancarComCodigo(const QString &id, const QString &codigo)
{
    const QVariantMap c = m_cofres->cofre(id);
    if (c.isEmpty()) return;
    const QString nome = c.value(QStringLiteral("nome")).toString();
    if (normalizarCodigo(codigo).isEmpty()) { Q_EMIT resultado(QStringLiteral("codigo"), false, S("O código tem 24 letras e números (6 grupos de 4).")); return; }
    setEtapa(S("Conferindo o código…"));
    QPointer<Fortes> eu(this);
    emSegundoPlano(QStringLiteral("codigo"), [=]() -> QPair<bool, QString> {
        const QJsonObject m = lerMeta(id);
        QByteArray K = abrirRecuperacao(m, codigo);
        if (K.isEmpty()) return {false, S("Código de recuperação errado.")};
        const Areas ar = areas(quint64(m.value(QStringLiteral("tamanho")).toDouble()));
        const QString r = abrirArea(id, ar.cofreInicio, ar.cofreTamanho, K, nome, false);
        limpar(K);
        if (!r.isEmpty()) return {false, S("Não deu para abrir o cofre (%1).").arg(r)};
        QMetaObject::invokeMethod(qApp, [eu, id] { if (eu) { eu->m_cofres->anotarAberto(id, QString()); eu->vigiar(); } });
        return {true, id};
    });
}

void Fortes::refazer(const QString &id, const QString &codigo, const QString &senhaNova, bool chip, const QVariantList &chaves)
{
    if (chaves.isEmpty()) { Q_EMIT resultado(QStringLiteral("refazer"), false, S("Cadastre pelo menos uma chave física.")); return; }
    const QString novo = gerarCodigo();
    setEtapa(S("Cadastrando as chaves…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("refazer"), [=]() -> QPair<bool, QString> {
        QJsonObject m = lerMeta(id);
        QByteArray K = abrirRecuperacao(m, codigo);
        if (K.isEmpty()) return {false, S("Código de recuperação errado.")};
        QString erro;
        // fechaduras novas: as chaves antigas deixam de valer; código novo no lugar do usado
        const bool ok = montarFechaduras(id, m, senhaNova, chip, chaves, K, &erro, aoTocar) && selarRecuperacao(m, novo, K);
        limpar(K);
        if (!ok) return {false, erro.isEmpty() ? S("Não deu para refazer as fechaduras.") : erro};
        if (!gravarMeta(id, m)) return {false, S("Não deu para guardar as fechaduras.")};
        return {true, novo};
    });
}

void Fortes::trancar(const QString &id, bool forcar)
{
    QPointer<Fortes> eu(this);
    setEtapa(S("Trancando…"));
    emSegundoPlano(QStringLiteral("trancar"), [=]() -> QPair<bool, QString> {
        const QJsonObject m = lerMeta(id);
        const Areas ar = areas(quint64(m.value(QStringLiteral("tamanho")).toDouble()));
        QString r;
        for (quint64 inicio : {ar.cofreInicio, ar.reservaInicio})
            if (mapaAberto(nomeMapa(arquivoCofre(id), inicio))) {
                const QString x = sistema(QStringLiteral("Trancar"), {arquivoCofre(id), qulonglong(inicio), forcar});
                if (!x.isEmpty()) r = x;
            }
        if (r == QLatin1String("ocupado")) return {false, S("Tem arquivo do cofre aberto em algum programa. Feche e tente de novo.")};
        if (!r.isEmpty()) return {false, S("Não deu para trancar (%1).").arg(r)};
        QMetaObject::invokeMethod(qApp, [eu, id] {
            if (!eu) return;
            eu->m_cofres->anotarAberto(id, QStringLiteral("-"));
            // cópia de segurança automática, se o HD dela estiver conectado
            const QVariantMap c = eu->m_cofres->cofre(id);
            limparRastros(QDir::homePath() + QStringLiteral("/Cofres/") + c.value(QStringLiteral("nome")).toString());
            const QString raiz = c.value(QStringLiteral("copiaRaiz")).toString();
            if (!raiz.isEmpty() && QDir(raiz).exists()) eu->copiarAgora(id);
        });
        return {true, id};
    });
}

QVariantList Fortes::presentes(const QString &id)
{
    // só os pendrives (sem pedir toque); as chaves FIDO conectadas contam como "talvez"
    QVariantList r;
    const QJsonObject m = lerMeta(id);
    for (const QJsonValue &v : m.value(QStringLiteral("chaves")).toArray()) {
        const QJsonObject c = v.toObject();
        const QString cid = c.value(QStringLiteral("id")).toString();
        if (c.value(QStringLiteral("tipo")).toString() == QLatin1String("pendrive")) {
            for (const QVariant &d : std::as_const(m_discos))
                if (QFile::exists(Pendrive::arquivoChave(d.toMap().value(QStringLiteral("raiz")).toString(), id, cid)))
                    r.append(QVariantMap{{QStringLiteral("nome"), c.value(QStringLiteral("nome")).toString()}, {QStringLiteral("tipo"), QStringLiteral("pendrive")}});
        } else if (!m_fido.isEmpty())
            r.append(QVariantMap{{QStringLiteral("nome"), c.value(QStringLiteral("nome")).toString()}, {QStringLiteral("tipo"), QStringLiteral("fido")}});
    }
    return r;
}

int Fortes::tentativas(const QString &id) { return lerMeta(id).contains(QStringLiteral("chip")) ? Tpm::tentativasRestantes() : -1; }

QVariantMap Fortes::detalhes(const QString &id)
{
    const QJsonObject m = lerMeta(id);
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    auto quando = [&](qint64 ms) -> QString {
        if (ms <= 0) return {};
        const QDate d = QDateTime::fromMSecsSinceEpoch(ms).date(), hoje = QDate::currentDate();
        const qint64 dias = d.daysTo(hoje);
        if (dias <= 0) return S("hoje");
        if (dias == 1) return S("ontem");
        if (dias < 30) return S("há %1 dias").arg(dias);
        if (dias < 60) return S("há 1 mês");
        if (dias < 365) return S("há %1 meses").arg(dias / 30);
        return br.toString(d, QStringLiteral("d/MM/yyyy"));
    };
    QVariantList chaves;
    const QJsonArray l = m.value(QStringLiteral("chaves")).toArray();
    for (int i = 0; i < l.size(); ++i) {
        const QJsonObject c = l[i].toObject();
        chaves.append(QVariantMap{{QStringLiteral("id"), c.value(QStringLiteral("id")).toString()}, {QStringLiteral("tipo"), c.value(QStringLiteral("tipo")).toString()},
                                  {QStringLiteral("nome"), c.value(QStringLiteral("nome")).toString()},
                                  {QStringLiteral("papel"), i == 0 ? S("principal") : S("reserva")},
                                  {QStringLiteral("usada"), quando(qint64(c.value(QStringLiteral("usada")).toDouble()))}});
    }
    const QJsonObject rec = m.value(QStringLiteral("recuperacao")).toObject();
    return {{QStringLiteral("chaves"), chaves},
            {QStringLiteral("chip"), m.contains(QStringLiteral("chip"))},
            {QStringLiteral("panico"), m.contains(QStringLiteral("panico"))},
            {QStringLiteral("destruido"), m.value(QStringLiteral("destruido")).toBool()},
            {QStringLiteral("tamanho"), m.value(QStringLiteral("tamanho")).toDouble()},
            {QStringLiteral("codigoCriado"), br.toString(QDateTime::fromMSecsSinceEpoch(qint64(rec.value(QStringLiteral("criado")).toDouble())).date(), QStringLiteral("dd/MM/yyyy"))}};
}

void Fortes::adicionarChave(const QString &id, const QString &senha, const QVariantMap &chave)
{
    setEtapa(S("Cadastrando a chave…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("chave"), [=]() -> QPair<bool, QString> {
        QJsonObject m = lerMeta(id);
        Abertura ab = abrirFechaduras(id, m, senha, aoTocar);
        if (!ab.erro.isEmpty()) { const QString e = ab.erro; ab.limparTudo(); return {false, mensagem(e)}; }
        QJsonObject o;
        const bool ok = cadastrarChave(id, chave, ab.a, ab.T, ab.M, &o, aoTocar);
        ab.limparTudo();
        if (!ok) return {false, S("Não deu para cadastrar a chave.")};
        QJsonArray l = m.value(QStringLiteral("chaves")).toArray();
        l.append(o);
        m.insert(QStringLiteral("chaves"), l);
        return {gravarMeta(id, m), id};
    });
}

void Fortes::removerChave(const QString &id, const QString &chave)
{
    QJsonObject m = lerMeta(id);
    QJsonArray l = m.value(QStringLiteral("chaves")).toArray(), n;
    for (const QJsonValue &v : std::as_const(l))
        if (v.toObject().value(QStringLiteral("id")).toString() != chave) n.append(v);
    if (n.isEmpty()) { Q_EMIT resultado(QStringLiteral("chave"), false, S("O cofre precisa de pelo menos uma chave física.")); return; }
    m.insert(QStringLiteral("chaves"), n);
    gravarMeta(id, m);
    // apaga o arquivo da chave do pendrive, se ele estiver conectado
    for (const QVariant &d : std::as_const(m_discos)) {
        const QString arq = Pendrive::arquivoChave(d.toMap().value(QStringLiteral("raiz")).toString(), id, chave);
        if (QFile::exists(arq)) {
            QFile f(arq);
            if (f.open(QIODevice::ReadWrite)) { f.write(aleatorio(64)); f.flush(); ::fsync(f.handle()); f.close(); }
            QFile::remove(arq);
        }
    }
    Q_EMIT resultado(QStringLiteral("chave"), true, id);
}

void Fortes::mudarChip(const QString &id, const QString &senha, bool ligar)
{
    setEtapa(ligar ? S("Ligando o chip…") : S("Desligando o chip…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("chip"), [=]() -> QPair<bool, QString> {
        QJsonObject m = lerMeta(id);
        // todas as chaves precisam estar aqui: cada fechadura é refeita com o segredo novo do chip
        Abertura ab = abrirFechaduras(id, m, senha, aoTocar, true);
        if (!ab.erro.isEmpty()) { const QString e = ab.erro; ab.limparTudo(); return {false, mensagem(e)}; }
        QByteArray K = chaveDosDados(m, ab.M, ab.T);
        QByteArray T;
        m.remove(QStringLiteral("chip"));
        if (ligar) {
            T = aleatorio(32);
            QByteArray auth = hkdf(ab.a, "athena-cofre chip", 32), pub, priv;
            const bool ok = Tpm::selar(auth, T, &pub, &priv);
            limpar(auth);
            if (!ok) { ab.limparTudo(); limpar(K); limpar(T); return {false, S("Não deu para usar o chip de segurança.")}; }
            Tpm::limitarTentativas();
            m.insert(QStringLiteral("chip"), QJsonObject{{QStringLiteral("pub"), b64(pub)}, {QStringLiteral("priv"), b64(priv)}});
        }
        QJsonArray l = m.value(QStringLiteral("chaves")).toArray();
        for (QJsonValueRef v : l) {
            QJsonObject o = v.toObject();
            for (const Segredo &s : std::as_const(ab.segredos))
                if (s.chave == o.value(QStringLiteral("id")).toString()) {
                    QByteArray k = ab.a + s.valor + T;
                    o.insert(QStringLiteral("selo"), b64(selar(k, ab.M, "chave " + s.chave.toUtf8())));
                    limpar(k);
                }
            v = o;
        }
        m.insert(QStringLiteral("chaves"), l);
        QByteArray k = ab.M + T;
        m.insert(QStringLiteral("fechadura"), b64(selar(k, K, "dados")));
        limpar(k); limpar(K); limpar(T);
        ab.limparTudo();
        return {gravarMeta(id, m), id};
    });
}

void Fortes::definirPanico(const QString &id, const QString &senha, const QString &senhaPanico)
{
    if (parecidas(senha, senhaPanico) || senhaPanico.size() < 6) {
        Q_EMIT resultado(QStringLiteral("panico"), false, S("A senha de pânico precisa ser bem diferente da senha do cofre (e ter pelo menos 6 caracteres)."));
        return;
    }
    setEtapa(S("Conferindo a senha…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("panico"), [=]() -> QPair<bool, QString> {
        QJsonObject m = lerMeta(id);
        Abertura ab = abrirFechaduras(id, m, senha, aoTocar);
        const QString e = ab.erro;
        ab.limparTudo();
        if (!e.isEmpty()) return {false, mensagem(e)};
        const QByteArray sal = aleatorio(16);
        QByteArray s = senhaPanico.toUtf8();
        const QByteArray h = argon(s, sal, 512 * 1024, 3);
        limpar(s);
        m.insert(QStringLiteral("panico"), QJsonObject{{QStringLiteral("sal"), b64(sal)}, {QStringLiteral("hash"), b64(h)}});
        return {gravarMeta(id, m), id};
    });
}

void Fortes::desligarPanico(const QString &id)
{
    QJsonObject m = lerMeta(id);
    m.remove(QStringLiteral("panico"));
    Q_EMIT resultado(QStringLiteral("panico"), gravarMeta(id, m), id);
}

void Fortes::configurarEscondido(const QString &id, const QString &senha, const QString &senhaEscondida)
{
    if (parecidas(senha, senhaEscondida) || senhaEscondida.size() < 10) {
        Q_EMIT resultado(QStringLiteral("escondido"), false, S("A senha do cofre escondido precisa ser bem diferente da senha do cofre (e ter pelo menos 10 caracteres)."));
        return;
    }
    const QString nome = m_cofres->cofre(id).value(QStringLiteral("nome")).toString();
    setEtapa(S("Preparando o cofre escondido…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("escondido"), [=]() -> QPair<bool, QString> {
        const QJsonObject m = lerMeta(id);
        Abertura ab = abrirFechaduras(id, m, senha, aoTocar);
        const QString e = ab.erro;
        ab.limparTudo();
        if (!e.isEmpty()) return {false, mensagem(e)};
        const Areas ar = areas(quint64(m.value(QStringLiteral("tamanho")).toDouble()));
        QByteArray Ke = chaveEscondida(senhaEscondida, m);
        // formatar só prepara (não monta): o cofre principal continua aberto
        const QString r = abrirArea(id, ar.reservaInicio, ar.reservaTamanho, Ke, nome, true);
        limpar(Ke);
        if (r == QStringLiteral("erro: já existe um cofre nesta área")) return {false, S("Já existe um cofre escondido com essa senha.")};
        if (!r.isEmpty()) return {false, S("Não deu para preparar o cofre escondido (%1).").arg(r)};
        return {true, id};
    });
}

void Fortes::novoCodigoRecuperacao(const QString &id, const QString &senha)
{
    const QString novo = gerarCodigo();
    setEtapa(S("Gerando o código…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("novoCodigo"), [=]() -> QPair<bool, QString> {
        QJsonObject m = lerMeta(id);
        Abertura ab = abrirFechaduras(id, m, senha, aoTocar);
        if (!ab.erro.isEmpty()) { const QString e = ab.erro; ab.limparTudo(); return {false, mensagem(e)}; }
        QByteArray K = chaveDosDados(m, ab.M, ab.T);
        ab.limparTudo();
        const bool ok = !K.isEmpty() && selarRecuperacao(m, novo, K) && gravarMeta(id, m);
        limpar(K);
        return ok ? QPair<bool, QString>{true, novo} : QPair<bool, QString>{false, S("Não deu para gerar o código.")};
    });
}

void Fortes::treinar(const QString &id, const QString &senha)
{
    setEtapa(S("Conferindo…"));
    QPointer<Fortes> eu(this);
    auto aoTocar = [eu] { QMetaObject::invokeMethod(qApp, [eu] { if (eu) Q_EMIT eu->tocarChave(); }); };
    emSegundoPlano(QStringLiteral("treino"), [=]() -> QPair<bool, QString> {
        Abertura ab = abrirFechaduras(id, lerMeta(id), senha, aoTocar);
        const QString e = ab.erro;
        ab.limparTudo();
        if (!e.isEmpty()) return {false, mensagem(e)};
        QMetaObject::invokeMethod(qApp, [eu, id] { if (eu) eu->m_cofres->atualizar(id, {{QStringLiteral("treinoUltimo"), double(QDateTime::currentMSecsSinceEpoch())}}); });
        return {true, id};
    });
}

bool Fortes::treinoPendente(const QString &id)
{
    const QVariantMap c = m_cofres->cofre(id);
    const QString f = c.value(QStringLiteral("treino")).toString();
    const int dias = f == QLatin1String("semana") ? 7 : f == QLatin1String("mes") ? 30 : f == QLatin1String("trimestre") ? 90 : 0;
    if (!dias) return false;
    return QDateTime::fromMSecsSinceEpoch(qint64(c.value(QStringLiteral("treinoUltimo")).toDouble())).daysTo(QDateTime::currentDateTime()) >= dias;
}

void Fortes::definirCopia(const QString &id, const QString &raiz, const QString &nome)
{
    m_cofres->atualizar(id, {{QStringLiteral("copiaRaiz"), raiz}, {QStringLiteral("copiaNome"), nome}});
    Q_EMIT resultado(QStringLiteral("copia"), true, QString());
}

void Fortes::copiarAgora(const QString &id)
{
    const QVariantMap c = m_cofres->cofre(id);
    const QString raiz = c.value(QStringLiteral("copiaRaiz")).toString(), nome = c.value(QStringLiteral("nome")).toString();
    if (c.value(QStringLiteral("aberto")).toBool()) { Q_EMIT resultado(QStringLiteral("copia"), false, S("Tranque o cofre para copiar.")); return; }
    if (raiz.isEmpty() || !QDir(raiz).exists()) { Q_EMIT resultado(QStringLiteral("copia"), false, S("Conecte o HD da cópia de segurança.")); return; }
    setEtapa(S("Copiando… 0%"));
    QPointer<Fortes> eu(this);
    emSegundoPlano(QStringLiteral("copia"), [=]() -> QPair<bool, QString> {
        const QString destino = raiz + QStringLiteral("/Athena - cofres/") + nome;
        QDir().mkpath(destino);
        // o cofre continua embaralhado na cópia: copia o arquivo e as fechaduras como estão
        QFile de(arquivoCofre(id));
        QSaveFile para(destino + QLatin1Char('/') + id + QStringLiteral(".cofre"));
        if (!de.open(QIODevice::ReadOnly) || !para.open(QIODevice::WriteOnly)) return {false, S("Não deu para copiar.")};
        const qint64 total = de.size();
        qint64 feito = 0;
        QByteArray buf;
        while (!(buf = de.read(8 * 1024 * 1024)).isEmpty()) {
            if (para.write(buf) != buf.size()) { para.cancelWriting(); return {false, S("O HD da cópia encheu ou foi desconectado.")}; }
            feito += buf.size();
            const int p = int(100 * feito / std::max<qint64>(1, total));
            QMetaObject::invokeMethod(qApp, [eu, p] { if (eu) eu->setEtapa(S("Copiando… %1%").arg(p)); });
        }
        if (!para.commit()) return {false, S("Não deu para terminar a cópia.")};
        QFile::remove(destino + QLatin1Char('/') + id + QStringLiteral(".meta"));
        if (!QFile::copy(arquivoMeta(id), destino + QLatin1Char('/') + id + QStringLiteral(".meta"))) return {false, S("Não deu para copiar as fechaduras.")};
        QMetaObject::invokeMethod(qApp, [eu, id] { if (eu) eu->m_cofres->atualizar(id, {{QStringLiteral("copiaUltima"), double(QDateTime::currentMSecsSinceEpoch())}}); });
        return {true, id};
    });
}

void Fortes::ajustar(const QString &id, const QString &chave, const QVariant &valor)
{
    static const QStringList permitidas{QStringLiteral("trancarTela"), QStringLiteral("trancarSuspender"), QStringLiteral("trancarChave"),
                                        QStringLiteral("trancarApos"), QStringLiteral("treino")};
    if (!permitidas.contains(chave)) return;
    m_cofres->atualizar(id, {{chave, valor}});
}

bool Fortes::imprimir(const QString &codigo, const QString &nomeCofre)
{
    const QString lp = QStandardPaths::findExecutable(QStringLiteral("lp"));
    if (lp.isEmpty()) return false;
    // o PDF fica na memória (XDG_RUNTIME_DIR) e é apagado logo depois de ir para a impressora
    const QString arq = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-codigo-%1.pdf").arg(QUuid::createUuid().toString(QUuid::Id128).left(8));
    {
        QPdfWriter pdf(arq);
        pdf.setPageSize(QPageSize(QPageSize::A4));
        pdf.setResolution(300);
        QPainter p(&pdf);
        const int L = pdf.width();
        QFont f(QStringLiteral("Inter"));
        f.setPixelSize(60);
        f.setBold(true);
        p.setFont(f);
        p.drawText(QRect(0, 200, L, 120), Qt::AlignHCenter, S("Código de recuperação"));
        f.setPixelSize(40);
        f.setBold(false);
        p.setFont(f);
        p.drawText(QRect(0, 340, L, 80), Qt::AlignHCenter, S("Cofre “%1” · Athena OS").arg(nomeCofre));
        QFont m(QStringLiteral("JetBrains Mono"));
        m.setPixelSize(110);
        m.setBold(true);
        p.setFont(m);
        p.drawText(QRect(0, 560, L, 160), Qt::AlignHCenter, codigo.left(14));
        p.drawText(QRect(0, 740, L, 160), Qt::AlignHCenter, codigo.mid(15));
        p.setFont(f);
        p.drawText(QRect(200, 1000, L - 400, 400), Qt::AlignHCenter | Qt::TextWordWrap,
                   S("Ele abre o cofre em qualquer computador, mesmo sem a chave física e sem a senha. Guarde num lugar seguro, longe do computador."));
    }
    QProcess p;
    p.start(lp, {QStringLiteral("-o"), QStringLiteral("job-hold-until=no-hold"), arq});
    const bool ok = p.waitForFinished(30000) && p.exitCode() == 0;
    QFile a(arq);
    if (a.open(QIODevice::ReadWrite)) { a.write(QByteArray(int(a.size()), '\0')); a.close(); }
    QFile::remove(arq);
    return ok;
}

void Fortes::apagar(const QString &id)
{
    const QVariantMap c = m_cofres->cofre(id);
    if (c.isEmpty() || c.value(QStringLiteral("aberto")).toBool()) { Q_EMIT resultado(QStringLiteral("apagar"), false, S("Tranque o cofre antes de apagar.")); return; }
    // as fechaduras são destruídas primeiro (sem elas o arquivo é só ruído); depois o arquivo some
    QFile meta(arquivoMeta(id));
    if (meta.open(QIODevice::ReadWrite)) { meta.write(aleatorio(int(meta.size()))); meta.flush(); ::fsync(meta.handle()); meta.close(); }
    QFile::remove(arquivoMeta(id));
    QFile::remove(arquivoCofre(id));
    m_cofres->remover(id);
    Q_EMIT resultado(QStringLiteral("apagar"), true, id);
}

void Fortes::vigiar()
{
    // o vigia tranca os cofres fortes (tela bloqueada, suspensão, chave retirada, tempo parado); sai sozinho quando
    // não houver cofre forte aberto
    // sem herdar a entrada/saída de quem abriu (um terminal ou outro programa ficaria esperando o vigia terminar)
    QProcess p;
    p.setProgram(QCoreApplication::applicationFilePath());
    p.setArguments({QStringLiteral("--vigia")});
    p.setStandardInputFile(QProcess::nullDevice());
    p.setStandardOutputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    p.startDetached();
}
