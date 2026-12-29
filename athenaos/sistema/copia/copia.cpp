// athena-copia: a cópia de segurança da Athena. Tudo sai em linhas JSON, para a página das Configurações.
//   discos                              onde dá para guardar (HD, pendrive, outra partição)
//   estado                              o que está escolhido, se o disco está ligado, a última cópia e as versões
//   escolher UUID NOME [--trancar]      começa a usar este disco (a senha vem pela entrada). Se já houver uma cópia lá, passa a usar ela
//   copiar [--sozinho]                  copia agora; sozinho, só se estiver na hora e o disco estiver ligado
//   listar VERSÃO PASTA                 o que há numa pasta, naquela versão
//   voltar VERSÃO CAMINHO               traz de volta para onde estava (o que está lá hoje ganha outro nome)
//   trazer VERSÃO CAMINHO DESTINO       traz para outra pasta
//   trancar | destrancar                põe ou tira a senha (vem pela entrada)
//   esquecer                            para de usar o disco (a cópia continua nele)
#include <KConfigGroup>
#include <KSharedConfig>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <cstdio>
#include <functional>
#include <sys/stat.h>
#include <unistd.h>
using namespace Qt::StringLiterals;

static void sai(const QJsonObject &o) { const QByteArray b = QJsonDocument(o).toJson(QJsonDocument::Compact) + '\n'; fwrite(b.constData(), 1, size_t(b.size()), stdout); fflush(stdout); }
static int erro(const QString &t) { sai({{u"erro"_s, t}}); return 1; }
static KConfigGroup cfg() { static auto c = KSharedConfig::openConfig(u"athenarc"_s); return c->group(u"Copia"_s); }
static QString casa() { return QDir::homePath(); }

// ───────────────────────── o cofre da sessão guarda a senha da cópia (para copiar sozinho)
struct Cofre {
    static constexpr auto S = "org.kde.kwalletd6", O = "/modules/kwalletd6", I = "org.kde.KWallet";
    static QVariant chama(const char *m, const QVariantList &a) { auto q = QDBusMessage::createMethodCall(QLatin1String(S), QLatin1String(O), QLatin1String(I), QLatin1String(m)); q.setArguments(a); const auto r = QDBusConnection::sessionBus().call(q, QDBus::Block, 30000); return r.type() == QDBusMessage::ReplyMessage ? r.arguments().value(0) : QVariant(); }
    static int abre() { static int h = -2; if (h == -2) { const QVariant v = chama("open", {u"kdewallet"_s, qlonglong(0), u"athena-copia"_s}); h = v.isValid() ? v.toInt() : -1; } return h; }
    static QString ler() { const int h = abre(); return h < 0 ? QString() : chama("readPassword", {h, u"Athena"_s, u"copia"_s, u"athena-copia"_s}).toString(); }
    static bool por(const QString &s) { const int h = abre(); if (h < 0) return false; chama("createFolder", {h, u"Athena"_s, u"athena-copia"_s}); const bool ok = chama("writePassword", {h, u"Athena"_s, u"copia"_s, s, u"athena-copia"_s}).toInt() == 0; chama("sync", {h, u"athena-copia"_s}); return ok; }
    static void tirar() { const int h = abre(); if (h >= 0) { chama("removeEntry", {h, u"Athena"_s, u"copia"_s, u"athena-copia"_s}); chama("sync", {h, u"athena-copia"_s}); } }
};

// ───────────────────────── discos
struct Disco { QString uuid, nome, tipo, dev, onde; qint64 total = 0, livre = -1; bool solto = false; };
// SOMENTE TESTE: ATHENA_TESTE_DISCO=/pasta faz de conta que a pasta é um HD ligado
static QString discoDeTeste() { return qEnvironmentVariable("ATHENA_TESTE_DISCO"); }
static QList<Disco> discos()
{
    QList<Disco> r;
    if (const QString t = discoDeTeste(); !t.isEmpty()) { if (QFileInfo(t).isDir()) { const QStorageInfo s(t); r << Disco{u"TESTE-1"_s, u"HD do Renan"_s, u"HD externo"_s, {}, t, s.bytesTotal(), s.bytesAvailable(), true}; } return r; }
    QProcess p; p.start(u"lsblk"_s, {u"-J"_s, u"-b"_s, u"-o"_s, u"NAME,PATH,UUID,LABEL,FSTYPE,SIZE,MOUNTPOINTS,RM,HOTPLUG,TRAN,MODEL,TYPE"_s}); if (!p.waitForFinished(8000)) return r;
    static const QStringList serve{u"ext4"_s, u"ext3"_s, u"ext2"_s, u"btrfs"_s, u"xfs"_s, u"f2fs"_s, u"vfat"_s, u"exfat"_s, u"ntfs"_s};
    static const QRegularExpression escondido(u"^(recovery|winre.*|system reserved|efi|esp|sysvol)$"_s, QRegularExpression::CaseInsensitiveOption);
    const std::function<bool(const QJsonObject &)> doSistema = [&](const QJsonObject &o) {
        for (const auto &m : o.value("mountpoints"_L1).toArray()) { const QString s = m.toString(); if (s == "/"_L1 || s == "/home"_L1 || s.startsWith("/run/live"_L1) || s.startsWith("/boot"_L1) || s == "[SWAP]"_L1) return true; }
        for (const auto &f : o.value("children"_L1).toArray()) if (doSistema(f.toObject())) return true; return false;
    };
    const auto num = [](const QJsonValue &v) { return v.isString() ? v.toString().toLongLong() : qint64(v.toDouble()); }; const auto sim = [](const QJsonValue &v) { return v.toBool() || v.toString() == "1"_L1; };
    const std::function<void(const QJsonObject &, const QJsonObject &, bool)> anda = [&](const QJsonObject &o, const QJsonObject &pai, bool vivo) {
        const QString fs = o.value("fstype"_L1).toString(), uuid = o.value("uuid"_L1).toString(), rot = o.value("label"_L1).toString().trimmed(); const qint64 tam = num(o.value("size"_L1));
        if (!uuid.isEmpty() && serve.contains(fs) && tam > 250000000LL && !doSistema(o) && !vivo && !escondido.match(rot).hasMatch()) {
            Disco d; d.uuid = uuid; d.dev = o.value("path"_L1).toString(); d.total = tam; const bool rm = sim(pai.value("rm"_L1)) || sim(o.value("rm"_L1)); d.solto = rm || sim(pai.value("hotplug"_L1)) || pai.value("tran"_L1).toString() == "usb"_L1;
            const bool cartao = o.value("name"_L1).toString().startsWith("mmc"_L1); d.tipo = !d.solto ? u"Disco do computador"_s : cartao ? u"Cartão de memória"_s : rm && tam < 300000000000LL ? u"Pendrive"_s : u"HD externo"_s;
            const QString mod = pai.value("model"_L1).toString().trimmed(); d.nome = !rot.isEmpty() ? rot : d.solto && !mod.isEmpty() ? mod : fs == "ntfs"_L1 && !d.solto ? u"Windows"_s : d.tipo;
            for (const auto &m : o.value("mountpoints"_L1).toArray()) if (!m.toString().isEmpty()) { d.onde = m.toString(); break; }
            if (!d.onde.isEmpty()) d.livre = QStorageInfo(d.onde).bytesAvailable(); r << d;
        }
        for (const auto &f : o.value("children"_L1).toArray()) anda(f.toObject(), pai, vivo);
    };
    // o pendrive de onde a Athena ao vivo ligou fica de fora inteiro
    for (const auto &x : QJsonDocument::fromJson(p.readAllStandardOutput()).object().value("blockdevices"_L1).toArray()) { const QJsonObject o = x.toObject(); if (o.value("type"_L1).toString() == "loop"_L1) continue; bool vivo = false; const std::function<void(const QJsonObject &)> ve = [&](const QJsonObject &q) { for (const auto &m : q.value("mountpoints"_L1).toArray()) if (m.toString().startsWith("/run/live"_L1)) vivo = true; for (const auto &f : q.value("children"_L1).toArray()) ve(f.toObject()); }; ve(o); anda(o, o, vivo); }
    std::stable_sort(r.begin(), r.end(), [](const Disco &a, const Disco &b) { return a.solto > b.solto; }); return r;
}
static bool m_montei = false;
static bool achar(Disco &d, bool montar)
{
    const QString u = cfg().readEntry("Disco", QString()); if (u.isEmpty()) return false;
    for (const Disco &x : discos()) if (x.uuid == u) { d = x; if (!d.onde.isEmpty() || !montar) return true;
        QProcess p; p.start(u"udisksctl"_s, {u"mount"_s, u"-b"_s, d.dev, u"--no-user-interaction"_s}); if (!p.waitForFinished(40000) || p.exitCode() != 0) return true;
        m_montei = true; for (const Disco &y : discos()) if (y.uuid == u) d = y; return true; }
    return false;
}
static void desmontar(const Disco &d) { if (!m_montei) return; ::sync(); QProcess::execute(u"udisksctl"_s, {u"unmount"_s, u"-b"_s, d.dev, u"--no-user-interaction"_s}); }
static QString pastaNoDisco(const QString &onde) { return onde + u"/Cópia de segurança da Athena"_s; }

// ───────────────────────── restic
struct Restic {
    QString repo, senha;
    void preparar(QProcess &p) const
    {
        auto e = QProcessEnvironment::systemEnvironment(); e.insert(u"RESTIC_PASSWORD"_s, senha); e.insert(u"RESTIC_REPOSITORY"_s, repo); e.insert(u"RESTIC_CACHE_DIR"_s, casa() + u"/.cache/athena/copia"_s);
        e.insert(u"RESTIC_PROGRESS_FPS"_s, u"4"_s); e.insert(u"GOGC"_s, u"30"_s); e.insert(u"GOMAXPROCS"_s, u"2"_s); e.insert(u"LC_ALL"_s, u"C.UTF-8"_s); p.setProcessEnvironment(e);
    }
    // (na frente de tudo: depois do "--" ela viraria o nome de uma pasta, e o restic ficaria esperando a senha)
    QStringList com(const QStringList &a) const { return senha.isEmpty() ? QStringList{u"--insecure-no-password"_s} + a : a; }
    int rodar(const QStringList &a, QByteArray *saida = nullptr, QByteArray *reclama = nullptr, const std::function<void(const QByteArray &)> &linha = {}) const
    {
        QProcess p; preparar(p); p.setStandardInputFile(QProcess::nullDevice()); p.start(u"restic"_s, com(a)); if (!p.waitForStarted(5000)) { if (reclama) *reclama = "restic"; return 127; } QByteArray tudo;
        while (p.state() != QProcess::NotRunning) { if (linha) { if (!p.canReadLine()) p.waitForReadyRead(500); while (p.canReadLine()) linha(p.readLine()); } else if (p.waitForReadyRead(500)) tudo += p.readAllStandardOutput(); else p.waitForFinished(1); }
        if (linha) for (const QByteArray &l : p.readAllStandardOutput().split('\n')) { if (!l.isEmpty()) linha(l); } else tudo += p.readAllStandardOutput();
        if (saida) *saida = tudo; if (reclama) *reclama = p.readAllStandardError(); return p.exitStatus() == QProcess::NormalExit ? p.exitCode() : 126;
    }
    bool existe() const { return QFileInfo::exists(repo + u"/config"_s); }
};
// (o texto do restic é em inglês e técnico: aqui vira o que a pessoa pode fazer)
static QString emPortugues(int cod, const QByteArray &e)
{
    if (cod == 12 || e.contains("wrong password") || e.contains("no key found")) return u"A senha da cópia não é essa"_s;
    if (e.contains("no space left") || e.contains("disk full")) return u"O disco da cópia encheu. Guarde as versões por menos tempo ou use um disco maior"_s;
    if (e.contains("read-only") || e.contains("permission denied")) return u"Esse disco não deixa gravar"_s;
    if (cod == 11 || e.contains("already locked")) return u"Já há uma cópia em andamento"_s;
    if (cod == 127) return u"Falta uma parte da cópia de segurança neste computador"_s;
    if (e.contains("input/output error")) return u"O disco deu erro ao ler ou gravar. Ele pode estar com defeito"_s;
    return u"A cópia não terminou"_s;
}
static bool abrirRepo(Restic &r, Disco &d, QString *porque)
{
    if (!achar(d, true)) { *porque = u"O disco da cópia não está ligado"_s; return false; }
    if (d.onde.isEmpty()) { *porque = u"Não consegui abrir o disco da cópia"_s; return false; }
    r.repo = pastaNoDisco(d.onde); if (cfg().readEntry("Trancada", false)) { r.senha = Cofre::ler(); if (r.senha.isEmpty()) { *porque = u"Falta a senha da cópia"_s; return false; } }
    if (!r.existe()) { *porque = u"A cópia não está mais neste disco"_s; return false; } return true;
}

// ───────────────────────── o que vai na cópia
static QStringList padrao() { return {u"documentos"_s, u"imagens"_s, u"musicas"_s, u"videos"_s, u"mesa"_s, u"athena"_s}; }
static QStringList caminhos()
{
    static const QHash<QString, QStandardPaths::StandardLocation> onde{{u"documentos"_s, QStandardPaths::DocumentsLocation}, {u"imagens"_s, QStandardPaths::PicturesLocation}, {u"musicas"_s, QStandardPaths::MusicLocation}, {u"videos"_s, QStandardPaths::MoviesLocation}, {u"mesa"_s, QStandardPaths::DesktopLocation}, {u"downloads"_s, QStandardPaths::DownloadLocation}};
    QStringList r;
    for (const QString &q : cfg().readEntry("Pastas", padrao())) { const QString c = q == "athena"_L1 ? casa() + u"/.local/share/athena"_s : onde.contains(q) ? QStandardPaths::writableLocation(onde[q]) : q; if (c.startsWith('/'_L1) && QFileInfo(c).isDir() && QDir::cleanPath(c) != casa() && !r.contains(c)) r << c;
        // os lembretes e a cidade da previsão moram na configuração da área de trabalho
        if (const QString l = casa() + u"/.config/plasma-org.kde.plasma.desktop-appletsrc"_s; q == "athena"_L1 && QFileInfo::exists(l)) r << l; }
    return r;
}
static QJsonArray versoes(const Restic &r)
{
    QByteArray s; if (r.rodar({u"snapshots"_s, u"--json"_s, u"--no-lock"_s}, &s) != 0) return {}; QList<QJsonObject> l;
    for (const auto &x : QJsonDocument::fromJson(s).array()) {
        const QJsonObject o = x.toObject(), m = o.value("summary"_L1).toObject(); const QDateTime t = QDateTime::fromString(o.value("time"_L1).toString().left(19) + o.value("time"_L1).toString().mid(o.value("time"_L1).toString().size() - 6).replace(QRegularExpression(u"^.*Z$"_s), u"Z"_s), Qt::ISODate);
        l << QJsonObject{{u"id"_s, o.value("short_id"_L1)}, {u"quando"_s, double(t.toMSecsSinceEpoch())}, {u"mudaram"_s, m.value("files_new"_L1).toInt() + m.value("files_changed"_L1).toInt()}, {u"arquivos"_s, m.value("total_files_processed"_L1).toInt()}, {u"primeira"_s, !o.contains("parent"_L1)}};
    }
    std::stable_sort(l.begin(), l.end(), [](const QJsonObject &a, const QJsonObject &b) { return a.value("quando"_L1).toDouble() > b.value("quando"_L1).toDouble(); }); QJsonArray a; for (const QJsonObject &o : l) a << o; return a;
}
static qint64 tamanhoDe(const QString &p) { qint64 t = 0; QDirIterator i(p, QDir::Files | QDir::Hidden, QDirIterator::Subdirectories); while (i.hasNext()) { i.next(); t += i.fileInfo().size(); } return t; }
static void guardarResumo(const QJsonArray &v, qint64 tam) { KConfigGroup g = cfg(); g.writeEntry("Versoes", QString::fromUtf8(QJsonDocument(v).toJson(QJsonDocument::Compact)), KConfig::Persistent); g.writeEntry("Ocupa", tam, KConfig::Persistent); if (!v.isEmpty()) g.writeEntry("Ultima", qint64(v[0].toObject().value("quando"_L1).toDouble()), KConfig::Persistent | KConfig::Notify); g.sync(); }

static int estado(bool rapido)
{
    KConfigGroup g = cfg(); QJsonObject o{{u"escolhido"_s, g.hasKey("Disco")}, {u"nome"_s, g.readEntry("Nome", QString())}, {u"tipo"_s, g.readEntry("Tipo", QString())}, {u"quando"_s, g.readEntry("Quando", u"dia"_s)}, {u"guardar"_s, g.readEntry("Guardar", u"6m"_s)}, {u"trancada"_s, g.readEntry("Trancada", false)},
                                     {u"pastas"_s, QJsonArray::fromStringList(g.readEntry("Pastas", padrao()))}, {u"ultima"_s, double(g.readEntry("Ultima", qint64(0)))}, {u"ocupa"_s, double(g.readEntry("Ocupa", qint64(0)))}, {u"versoes"_s, QJsonDocument::fromJson(g.readEntry("Versoes", QString()).toUtf8()).array()}, {u"livre"_s, -1.0}, {u"ligado"_s, false}, {u"falha"_s, g.readEntry("Falha", QString())}};
    if (g.hasKey("Disco")) {
        Disco d; if (achar(d, !rapido)) { o[u"ligado"_s] = true; o[u"livre"_s] = double(d.livre); if (!d.onde.isEmpty() && !rapido) { Restic r; QString p; if (abrirRepo(r, d, &p)) { const QJsonArray v = versoes(r); const qint64 t = tamanhoDe(r.repo); guardarResumo(v, t); o[u"versoes"_s] = v; o[u"ocupa"_s] = double(t); if (!v.isEmpty()) o[u"ultima"_s] = v[0].toObject().value("quando"_L1); } else o[u"problema"_s] = p; } }
    }
    sai(o); return 0;
}
static QString entrada() { QFile f; if (!f.open(stdin, QIODevice::ReadOnly)) return {}; QString s = QString::fromUtf8(f.readAll()); if (s.endsWith('\n'_L1)) s.chop(1); return s; }
static void relogio(bool liga) { QProcess::execute(u"systemctl"_s, {u"--user"_s, liga ? u"enable"_s : u"disable"_s, u"--now"_s, u"--quiet"_s, u"athena-copia.timer"_s}); }

static int escolher(const QString &uuid, const QString &nome, bool trancar)
{
    const QString senha = trancar ? entrada() : QString(); if (trancar && senha.isEmpty()) return erro(u"Falta a senha"_s);
    Disco d; for (const Disco &x : discos()) if (x.uuid == uuid) d = x; if (d.uuid.isEmpty()) return erro(u"Esse disco não está mais ligado"_s);
    KConfigGroup g = cfg(); const QString antes = g.readEntry("Disco", QString()); g.writeEntry("Disco", uuid);          // (o achar() lê daqui; se não der certo, volta)
    const auto desiste = [&](const QString &t, bool pede = false) { if (antes.isEmpty()) g.deleteEntry("Disco"); else g.writeEntry("Disco", antes); g.sync(); desmontar(d); QJsonObject o{{u"erro"_s, t}}; if (pede) o[u"pedeSenha"_s] = true; sai(o); return 1; };
    if (!achar(d, true) || d.onde.isEmpty()) return desiste(u"Não consegui abrir esse disco"_s);
    Restic r; r.repo = pastaNoDisco(d.onde); r.senha = senha; QByteArray e; bool ja = r.existe();
    if (ja) {       // já tem uma cópia lá (deste computador ou de outro): continua nela
        int c = r.rodar({u"cat"_s, u"config"_s, u"--no-lock"_s}, nullptr, &e);
        if (c != 0 && !senha.isEmpty()) { Restic s = r; s.senha.clear(); if (s.rodar({u"cat"_s, u"config"_s, u"--no-lock"_s}) == 0) { r = s; c = 0; } }
        if (c != 0) return desiste(senha.isEmpty() ? u"Já existe uma cópia trancada nesse disco. Digite a senha dela"_s : u"Já existe uma cópia nesse disco, com outra senha"_s, true);
    } else {
        if (!QDir().mkpath(r.repo)) return desiste(u"Esse disco não deixa gravar"_s);
        if (const int c = r.rodar({u"init"_s}, nullptr, &e); c != 0) { QDir(r.repo).removeRecursively(); return desiste(emPortugues(c, e)); }
        QFile f(r.repo + u"/LEIA-ME.txt"_s); if (f.open(QIODevice::WriteOnly)) f.write("Aqui está a cópia de segurança dos seus arquivos, feita pela Athena.\nNão mude nem apague nada desta pasta.\n\nPara trazer os arquivos de volta, em qualquer computador com a Athena:\nConfigurações, Cópia de segurança, escolha este disco.\n\nSem a Athena, o programa livre restic (restic.net) também abre esta pasta.\n");
    }
    if (!r.senha.isEmpty() && !Cofre::por(r.senha)) { if (!ja) QDir(r.repo).removeRecursively(); return desiste(u"Não consegui guardar a senha neste computador"_s); }
    if (r.senha.isEmpty()) Cofre::tirar();
    g.writeEntry("Nome", nome.isEmpty() ? d.nome : nome); g.writeEntry("Tipo", d.tipo); g.writeEntry("Trancada", !r.senha.isEmpty()); g.deleteEntry("Falha"); g.sync();
    if (g.readEntry("Quando", u"dia"_s) != "nunca"_L1) relogio(true);
    const QJsonArray v = versoes(r); g.deleteEntry("Ultima"); guardarResumo(v, tamanhoDe(r.repo)); desmontar(d); sai({{u"ok"_s, true}, {u"jaTinha"_s, ja}, {u"trancada"_s, !r.senha.isEmpty()}}); return 0;
}

static void avisar(const QString &titulo, const QString &texto)
{
    auto m = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s, u"org.freedesktop.Notifications"_s, u"Notify"_s);
    m << u"Cópia de segurança"_s << 0u << u"drive-harddisk"_s << titulo << texto << QStringList() << QVariantMap{{u"desktop-entry"_s, u"athena-configuracoes"_s}, {u"x-athena-pagina"_s, u"copia"_s}} << 10000; QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
}
static int copiar(bool sozinho)
{
    KConfigGroup g = cfg(); if (!g.hasKey("Disco")) return sozinho ? 0 : erro(u"Escolha primeiro onde guardar"_s);
    const qint64 agora = QDateTime::currentMSecsSinceEpoch(), ultima = g.readEntry("Ultima", qint64(0)); const double horas = double(agora - ultima) / 3600000;
    if (sozinho) {
        const QString q = g.readEntry("Quando", u"dia"_s); if (q == "nunca"_L1) { relogio(false); return 0; }
        if (ultima && horas < (q == "hora"_L1 ? .9 : q == "semana"_L1 ? 24 * 6.8 : 20)) return 0;
        // quinze dias sem o disco: um lembrete por semana
        Disco d; if (!achar(d, false)) { const qint64 disse = g.readEntry("Lembrei", qint64(0)); if (ultima && horas > 24 * 15 && agora - disse > 7LL * 86400000) { avisar(u"Faz %1 dias sem cópia de segurança"_s.arg(int(horas / 24)), u"Ligue %1 para copiar o que mudou"_s.arg(g.readEntry("Nome", u"o disco da cópia"_s))); g.writeEntry("Lembrei", agora); g.sync(); } return 0; }
    }
    QLockFile tranca(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u"/athena-copia.lock"_s); tranca.setStaleLockTime(0); if (!tranca.tryLock(sozinho ? 0 : 1500)) return sozinho ? 0 : erro(u"Já há uma cópia em andamento"_s);
    const auto falha = [&](const Disco &d, const QString &t) { g.writeEntry("Falha", t, KConfig::Persistent | KConfig::Notify); g.sync(); desmontar(d); if (sozinho && horas > 72) avisar(u"A cópia de segurança não deu certo"_s, t); return erro(t); };
    Disco d; Restic r; QString porque; if (!abrirRepo(r, d, &porque)) return falha(d, porque);
    const QStringList c = caminhos(); if (c.isEmpty()) return falha(d, u"Nenhuma pasta escolhida para copiar"_s);
    r.rodar({u"unlock"_s});       // uma cópia interrompida (tiraram o HD) deixa a tranca para trás
    sai({{u"pct"_s, 0.0}, {u"arquivo"_s, QString()}}); QByteArray e; QJsonObject fim; double antes = -1;
    QStringList a{u"backup"_s, u"--json"_s, u"--exclude-caches"_s, u"--tag"_s, u"athena"_s}; for (const char *x : {"*.part", "*.crdownload", ".Trash-*", "lost+found", "node_modules/.cache"}) a << u"--exclude"_s << QLatin1String(x);
    // outro disco aberto dentro de uma das pastas fica de fora. Pela lista do sistema, e não por --one-file-system: no pendrive que guarda, os
    // arquivos têm outro número de disco que a pasta onde estão, e a cópia pulava quase todos
    if (QFile m(u"/proc/self/mountinfo"_s); m.open(QIODevice::ReadOnly)) for (const QByteArray &x : m.readAll().split('\n')) { QString onde = QString::fromUtf8(x.split(' ').value(4)); onde.replace(u"\\040"_s, u" "_s); for (const QString &q : c) if (onde.startsWith(q + '/'_L1)) a << u"--exclude"_s << onde; }
    a << u"--"_s << c;
    const int cod = r.rodar(a, nullptr, &e, [&](const QByteArray &l) {
        const QJsonObject o = QJsonDocument::fromJson(l).object(); const QString t = o.value("message_type"_L1).toString();
        if (t == "status"_L1) { const double p = o.value("percent_done"_L1).toDouble(); if (p - antes < .002) return; antes = p; sai({{u"pct"_s, p}, {u"arquivo"_s, QFileInfo(o.value("current_files"_L1).toArray().at(0).toString()).fileName()}, {u"feitos"_s, o.value("files_done"_L1)}, {u"total"_s, o.value("total_files"_L1)}}); }
        else if (t == "summary"_L1) fim = o;
    });
    if (cod != 0 && cod != 3) return falha(d, emPortugues(cod, e));          // 3: algum arquivo não deixou ler; o resto foi
    // versões velhas saem; o espaço delas volta uma vez por semana (é a parte demorada)
    if (const QString q = g.readEntry("Guardar", u"6m"_s); q != "sempre"_L1) { QStringList f{u"forget"_s, u"--group-by"_s, u""_s, u"--keep-last"_s, u"1"_s, u"--keep-within"_s, q}; const bool limpar = agora - g.readEntry("Limpei", qint64(0)) > 7LL * 86400000; if (limpar) f << u"--prune"_s; sai({{u"pct"_s, 1.0}, {u"arrumando"_s, true}}); if (r.rodar(f) == 0 && limpar) g.writeEntry("Limpei", agora); }
    g.deleteEntry("Falha"); const QJsonArray v = versoes(r); const qint64 t = tamanhoDe(r.repo); guardarResumo(v, t); desmontar(d);
    sai({{u"ok"_s, true}, {u"mudaram"_s, fim.value("files_new"_L1).toInt() + fim.value("files_changed"_L1).toInt()}, {u"pulados"_s, cod == 3}}); return 0;
}

static int listar(const QString &id, const QString &pasta)
{
    Restic r; Disco d; QString p; if (!abrirRepo(r, d, &p)) return erro(p); QByteArray s, e; QJsonArray l;
    if (pasta.isEmpty()) {        // o começo: as pastas que estão na cópia
        if (const int c = r.rodar({u"snapshots"_s, u"--json"_s, u"--no-lock"_s, id}, &s, &e); c != 0) return erro(emPortugues(c, e));
        for (const auto &x : QJsonDocument::fromJson(s).array().at(0).toObject().value("paths"_L1).toArray()) l << QJsonObject{{u"nome"_s, QFileInfo(x.toString()).fileName()}, {u"caminho"_s, x}, {u"pasta"_s, !x.toString().endsWith("-appletsrc"_L1) && !QFileInfo(x.toString()).isFile()}};
        sai({{u"itens"_s, l}}); return 0;
    }
    if (const int c = r.rodar({u"ls"_s, u"--json"_s, u"--no-lock"_s, id, pasta}, &s, &e); c != 0) return erro(emPortugues(c, e));
    for (const QByteArray &x : s.split('\n')) { const QJsonObject o = QJsonDocument::fromJson(x).object(); const QString c = o.value("path"_L1).toString(); if (o.value("struct_type"_L1).toString() != "node"_L1 || c.isEmpty() || c == pasta || QFileInfo(c).path() != pasta) continue;
        l << QJsonObject{{u"nome"_s, o.value("name"_L1)}, {u"caminho"_s, c}, {u"pasta"_s, o.value("type"_L1).toString() == "dir"_L1}, {u"tamanho"_s, o.value("size"_L1).toDouble()}, {u"quando"_s, double(QDateTime::fromString(o.value("mtime"_L1).toString().left(19), Qt::ISODate).toMSecsSinceEpoch())}}; }
    sai({{u"itens"_s, l}}); return 0;
}
// traz para uma pasta de passagem no mesmo disco de destino e só então põe no lugar: se faltar luz no meio, nada fica pela metade
static int trazer(const QString &id, const QString &caminho, const QString &para)
{
    Restic r; Disco d; QString p; if (!abrirRepo(r, d, &p)) return erro(p);
    const bool noLugar = para.isEmpty(); const QString destino = noLugar ? QFileInfo(caminho).path() : para; if (!QDir().mkpath(destino)) return erro(u"Não consegui gravar em “%1”"_s.arg(QFileInfo(destino).fileName()));
    QTemporaryDir tmp(destino + u"/.voltando-XXXXXX"_s); if (!tmp.isValid()) return erro(u"Não consegui gravar em “%1”"_s.arg(QFileInfo(destino).fileName()));
    // o --include do restic entende * ? [ ] \ como modelo: aqui o caminho é literal
    QString inc = caminho; inc.replace(QRegularExpression(uR"(([\\*?\[\]]))"_s), uR"(\\1)"_s); QByteArray e;
    if (const int c = r.rodar({u"restore"_s, id, u"--target"_s, tmp.path(), u"--include"_s, inc}, nullptr, &e); c != 0) return erro(emPortugues(c, e));
    const QString veio = tmp.path() + caminho; if (!QFileInfo::exists(veio) && !QFileInfo(veio).isSymLink()) return erro(u"Esse arquivo não está mais na cópia"_s);
    const QString nome = QFileInfo(caminho).fileName(); QString alvo = destino + '/'_L1 + nome, velho; const auto livre = [&](const QString &marca) { const bool pasta = QFileInfo(veio).isDir(); const qsizetype i = pasta ? -1 : nome.lastIndexOf('.'_L1); const QString b = i > 0 ? nome.left(i) : nome, s = i > 0 ? nome.mid(i) : QString(); QString q = destino + '/'_L1 + b + u" (%1)"_s.arg(marca) + s; for (int n = 2; QFileInfo::exists(q); ++n) q = destino + '/'_L1 + b + u" (%1 %2)"_s.arg(marca).arg(n) + s; return q; };
    if (QFileInfo::exists(alvo)) { if (noLugar) { velho = livre(u"de antes de voltar"_s); if (!QFile::rename(alvo, velho)) return erro(u"Não consegui mudar o nome do arquivo de hoje"_s); } else alvo = livre(u"da cópia"_s); }
    if (!QFile::rename(veio, alvo)) { if (!velho.isEmpty()) QFile::rename(velho, alvo); return erro(u"Não consegui pôr o arquivo no lugar"_s); }
    desmontar(d); sai({{u"ok"_s, true}, {u"onde"_s, alvo}, {u"velho"_s, velho}}); return 0;
}
static int trancar(bool sim)
{
    Restic r; Disco d; QString p; if (!abrirRepo(r, d, &p)) return erro(p); if (sim == !r.senha.isEmpty()) { sai({{u"ok"_s, true}}); return 0; }
    const QString nova = sim ? entrada() : QString(); if (sim && nova.isEmpty()) return erro(u"Falta a senha"_s); QTemporaryDir t; const QString arq = t.path() + u"/s"_s; QByteArray e;
    if (sim) { QFile f(arq); if (!f.open(QIODevice::WriteOnly) || !f.setPermissions(QFile::ReadOwner | QFile::WriteOwner)) return erro(u"Não consegui trocar"_s); f.write(nova.toUtf8()); }
    if (const int c = r.rodar(sim ? QStringList{u"key"_s, u"passwd"_s, u"--new-password-file"_s, arq} : QStringList{u"key"_s, u"passwd"_s, u"--new-insecure-no-password"_s}, nullptr, &e); c != 0) return erro(emPortugues(c, e));
    if (sim) Cofre::por(nova); else Cofre::tirar(); KConfigGroup g = cfg(); g.writeEntry("Trancada", sim); g.sync(); desmontar(d); sai({{u"ok"_s, true}}); return 0;
}

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv); app.setApplicationName(u"athena-copia"_s); ::umask(077);
    const QStringList a = app.arguments().mid(1); const QString o = a.value(0);
    if (o == "discos"_L1) { QJsonArray l; for (const Disco &d : discos()) l << QJsonObject{{u"uuid"_s, d.uuid}, {u"nome"_s, d.nome}, {u"tipo"_s, d.tipo}, {u"total"_s, double(d.total)}, {u"livre"_s, double(d.livre)}, {u"solto"_s, d.solto}, {u"temCopia"_s, !d.onde.isEmpty() && QFileInfo::exists(pastaNoDisco(d.onde) + u"/config"_s)}}; sai({{u"discos"_s, l}}); return 0; }
    if (o == "estado"_L1) return estado(a.contains(u"--rapido"_s));
    if (o == "escolher"_L1 && a.size() >= 3) return escolher(a[1], a[2], a.contains(u"--trancar"_s));
    if (o == "copiar"_L1) return copiar(a.contains(u"--sozinho"_s));
    if (o == "listar"_L1 && a.size() >= 2) return listar(a[1], a.value(2));
    if (o == "voltar"_L1 && a.size() >= 3) return trazer(a[1], a[2], {});
    if (o == "trazer"_L1 && a.size() >= 4) return trazer(a[1], a[2], a[3]);
    if (o == "trancar"_L1 || o == "destrancar"_L1) return trancar(o == "trancar"_L1);
    if (o == "relogio"_L1) { relogio(a.value(1) != "nunca"_L1); return 0; }
    if (o == "esquecer"_L1) { relogio(false); Cofre::tirar(); KConfigGroup g = cfg(); for (const char *k : {"Disco", "Nome", "Tipo", "Trancada", "Ultima", "Versoes", "Ocupa", "Falha", "Limpei", "Lembrei"}) g.deleteEntry(k); g.sync(); sai({{u"ok"_s, true}}); return 0; }
    return erro(u"uso: athena-copia discos | estado | escolher | copiar | listar | voltar | trazer | trancar | destrancar | esquecer"_s);
}
