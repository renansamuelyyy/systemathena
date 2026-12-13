// SOMENTE TESTE: athena-criptografia --teste-forte <raiz do pendrive>
// Percorre o cofre forte de ponta a ponta pelo mesmo código da janela e escreve "ATHENA_COFRE <passo> ok|falhou …".
#include "cofres.h"
#include "fortes.h"
#include <QCoreApplication>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <cstdio>

namespace
{
struct R {
    bool ok = false;
    QString dado;
};
R esperar(Fortes &f, const QString &acao, int ms = 600000)
{
    R r;
    QEventLoop laco;
    auto c = QObject::connect(&f, &Fortes::resultado, &laco, [&](const QString &a, bool ok, const QString &d) {
        if (a != acao) return;
        r = {ok, d};
        laco.quit();
    });
    QTimer::singleShot(ms, &laco, &QEventLoop::quit);
    laco.exec();
    QObject::disconnect(c);
    return r;
}
void diz(const char *passo, bool ok, const QString &extra = {})
{
    std::printf("ATHENA_COFRE %s %s %s\n", passo, ok ? "ok" : "falhou", qPrintable(extra));
    std::fflush(stdout);
}
bool montado(const QString &nome)
{
    QFile f(QStringLiteral("/proc/self/mounts"));
    f.open(QIODevice::ReadOnly);
    // em /proc/self/mounts o espaço do caminho aparece como \040
    QString caminho = QDir::homePath() + QStringLiteral("/Cofres/") + nome;
    caminho.replace(QLatin1Char(' '), QStringLiteral("\\040"));
    return QString::fromUtf8(f.readAll()).contains(QLatin1Char(' ') + caminho + QLatin1Char(' '));
}
QString ler(const QString &arq)
{
    QFile f(arq);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
void escrever(const QString &arq, const QByteArray &b)
{
    QFile f(arq);
    if (f.open(QIODevice::WriteOnly)) { f.write(b); f.flush(); }
}
void pausa(int ms)
{
    QEventLoop l;
    QTimer::singleShot(ms, &l, &QEventLoop::quit);
    l.exec();
}
}

int rodarTesteForte(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const QString raiz = QCoreApplication::arguments().value(2);
    Cofres cofres;
    Fortes f(&cofres);
    pausa(2000);
    const QString nome = QStringLiteral("Teste forte"), senha = QStringLiteral("Senha-de-teste-123"), pasta = QDir::homePath() + QStringLiteral("/Cofres/") + nome;
    diz("chip", f.temChip(), QStringLiteral("discos=%1").arg(f.discos().size()));
    const QString codigo = f.codigoNovo();
    const QVariantList chaves{QVariantMap{{QStringLiteral("tipo"), QStringLiteral("pendrive")}, {QStringLiteral("raiz"), raiz}, {QStringLiteral("nome"), QStringLiteral("Pendrive de teste")}}};

    // 1. criar (1 GB, com o chip, pendrive como chave)
    f.criar(nome, senha, 1, f.temChip(), chaves, codigo);
    R r = esperar(f, QStringLiteral("criar"));
    const QString id = r.dado;
    diz("criar", r.ok && montado(nome), r.ok ? QString() : r.dado);
    if (!r.ok) return 1;
    escrever(pasta + QStringLiteral("/segredo.txt"), "ABACAXI-SECRETO-4471");
    // a máquina de teste fica parada (sem mouse) por muito tempo: sem trancar por tempo parado durante o teste
    cofres.atualizar(id, {{QStringLiteral("trancarApos"), 0}});

    // 2. trancar: o arquivo do cofre não pode mostrar o conteúdo nem ter marca de sistema de arquivos
    f.trancar(id, false);
    r = esperar(f, QStringLiteral("trancar"));
    const QString arq = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/cofres/") + id + QStringLiteral(".cofre");
    QProcess g;
    g.start(QStringLiteral("grep"), {QStringLiteral("-c"), QStringLiteral("ABACAXI-SECRETO"), arq});
    g.waitForFinished(120000);
    const QString achados = QString::fromUtf8(g.readAll()).trimmed();
    QProcess b;
    b.start(QStringLiteral("blkid"), {QStringLiteral("-p"), arq});
    b.waitForFinished(30000);
    diz("trancar", r.ok && !montado(nome), QStringLiteral("texto_no_arquivo=%1 blkid=[%2]").arg(achados, QString::fromUtf8(b.readAll()).trimmed()));

    // 3. senha errada
    const int antes = f.tentativas(id);
    f.destrancar(id, QStringLiteral("senha-errada-qualquer"));
    r = esperar(f, QStringLiteral("destrancar"));
    diz("senha_errada", !r.ok && !montado(nome), QStringLiteral("msg=%1 tentativas_antes=%2 depois=%3").arg(r.dado).arg(antes).arg(f.tentativas(id)));

    // 4. senha certa
    f.destrancar(id, senha);
    r = esperar(f, QStringLiteral("destrancar"));
    diz("destrancar", r.ok && ler(pasta + QStringLiteral("/segredo.txt")) == QLatin1String("ABACAXI-SECRETO-4471"), r.dado);

    // 5. cofre escondido: outra senha, outro conteúdo
    const QString senhaEsc = QStringLiteral("Outra-senha-escondida-99");
    f.configurarEscondido(id, senha, senhaEsc);
    r = esperar(f, QStringLiteral("escondido"));
    diz("escondido_criar", r.ok, r.dado);
    f.trancar(id, false);
    esperar(f, QStringLiteral("trancar"));
    f.destrancar(id, senhaEsc);
    r = esperar(f, QStringLiteral("destrancar"));
    const bool vazio = !QFile::exists(pasta + QStringLiteral("/segredo.txt"));
    escrever(pasta + QStringLiteral("/escondido.txt"), "SO-NO-ESCONDIDO");
    diz("escondido_abrir", r.ok && montado(nome) && vazio, r.dado);
    f.trancar(id, false);
    esperar(f, QStringLiteral("trancar"));
    f.destrancar(id, senha);
    r = esperar(f, QStringLiteral("destrancar"));
    diz("principal_intacto", r.ok && QFile::exists(pasta + QStringLiteral("/segredo.txt")) && !QFile::exists(pasta + QStringLiteral("/escondido.txt")));

    // 6. o vigia não tranca à toa com a chave no lugar, e tranca quando a chave (pendrive) sai
    pausa(8000);
    diz("vigia_quieto_com_chave", montado(nome));
    QProcess fm;
    fm.start(QStringLiteral("findmnt"), {QStringLiteral("-no"), QStringLiteral("SOURCE"), raiz});
    fm.waitForFinished(10000);
    const QString dispositivo = QString::fromUtf8(fm.readAll()).trimmed();
    QProcess::execute(QStringLiteral("udisksctl"), {QStringLiteral("unmount"), QStringLiteral("-f"), QStringLiteral("-b"), dispositivo});
    bool trancou = false;
    for (int i = 0; i < 20 && !trancou; ++i) { pausa(1000); trancou = !montado(nome); }
    diz("vigia_chave_saiu", trancou);
    QProcess::execute(QStringLiteral("udisksctl"), {QStringLiteral("mount"), QStringLiteral("-b"), dispositivo});
    pausa(3000);

    // 7. código de recuperação: abre sem senha e sem chave; refaz com senha nova
    f.destrancarComCodigo(id, codigo);
    r = esperar(f, QStringLiteral("codigo"));
    diz("codigo_abrir", r.ok && QFile::exists(pasta + QStringLiteral("/segredo.txt")), r.dado);
    const QString senhaNova = QStringLiteral("Senha-Nova-Bem-Forte-555");
    QString raizAgora = raiz;
    for (const QVariant &d : f.discos()) raizAgora = d.toMap().value(QStringLiteral("raiz")).toString();
    f.refazer(id, codigo, senhaNova, f.temChip(),
              {QVariantMap{{QStringLiteral("tipo"), QStringLiteral("pendrive")}, {QStringLiteral("raiz"), raizAgora}, {QStringLiteral("nome"), QStringLiteral("Pendrive de teste")}}});
    r = esperar(f, QStringLiteral("refazer"));
    const QString codigoNovo = r.dado;
    diz("refazer", r.ok && codigoNovo != codigo, r.ok ? QString() : r.dado);
    f.trancar(id, false);
    esperar(f, QStringLiteral("trancar"));
    f.destrancarComCodigo(id, codigo);
    r = esperar(f, QStringLiteral("codigo"));
    diz("codigo_antigo_nao_vale", !r.ok, r.dado);
    f.destrancar(id, senhaNova);
    r = esperar(f, QStringLiteral("destrancar"));
    diz("senha_nova", r.ok, r.dado);

    // 8. senha de pânico: apaga as fechaduras; só o código abre depois
    f.definirPanico(id, senhaNova, QStringLiteral("Panico-total-777"));
    r = esperar(f, QStringLiteral("panico"));
    diz("panico_ligar", r.ok, r.dado);
    f.trancar(id, false);
    esperar(f, QStringLiteral("trancar"));
    f.destrancar(id, QStringLiteral("Panico-total-777"));
    r = esperar(f, QStringLiteral("destrancar"));
    const bool pareceErro = !r.ok;
    f.destrancar(id, senhaNova);
    r = esperar(f, QStringLiteral("destrancar"));
    diz("panico_destruiu", pareceErro && !r.ok, r.dado);
    f.destrancarComCodigo(id, codigoNovo);
    r = esperar(f, QStringLiteral("codigo"));
    diz("panico_codigo_ainda_abre", r.ok && QFile::exists(pasta + QStringLiteral("/segredo.txt")), r.dado);
    f.refazer(id, codigoNovo, senha, f.temChip(),
              {QVariantMap{{QStringLiteral("tipo"), QStringLiteral("pendrive")}, {QStringLiteral("raiz"), raizAgora}, {QStringLiteral("nome"), QStringLiteral("Pendrive de teste")}}});
    r = esperar(f, QStringLiteral("refazer"));
    diz("refazer_depois_do_panico", r.ok, r.ok ? QString() : r.dado);
    f.trancar(id, false);
    r = esperar(f, QStringLiteral("trancar"));
    diz("fim", r.ok, id);
    // o cofre fica para as fotos da janela (o teste apaga no fim)
    std::printf("ATHENA_COFRE_ID %s\n", qPrintable(id));
    std::fflush(stdout);
    return 0;
}

// SOMENTE TESTE: athena-criptografia --teste-destrancar <id>  (senha pela entrada padrão)  ·  --teste-trancar <id>
int rodarTesteAbrir(int argc, char **argv, bool abrir)
{
    QCoreApplication app(argc, argv);
    const QString id = QCoreApplication::arguments().value(2);
    Cofres cofres;
    Fortes f(&cofres);
    pausa(1500);
    R r;
    if (abrir) {
        QFile entrada;
        entrada.open(stdin, QIODevice::ReadOnly);
        const QString senha = QString::fromUtf8(entrada.readLine()).trimmed();
        f.destrancar(id, senha);
        r = esperar(f, QStringLiteral("destrancar"));
    } else {
        f.trancar(id, true);
        r = esperar(f, QStringLiteral("trancar"));
    }
    diz(abrir ? "abrir_para_fotos" : "trancar_depois_das_fotos", r.ok, r.dado);
    return r.ok ? 0 : 1;
}
