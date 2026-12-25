#pragma once
// A parte do Debian (PackageKit) mora numa linha só dela: quem responde devagar é o sistema de pacotes, e a janela não espera.
#include <PackageKit/Daemon>
#include <PackageKit/Transaction>
#include <QFile>
#include <QLocale>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <functional>
#include <memory>

class Pacotes : public QObject
{
    Q_OBJECT
    using T = PackageKit::Transaction;
public:
    using QObject::QObject;
    void procurar()          // lista o que há de novo no sistema (nunca pede senha: a pessoa pode nem ter pedido)
    {
        gente(false);
        T *c = PackageKit::Daemon::refreshCache(false); auto erro = std::make_shared<QString>(); connect(c, &T::errorCode, this, [erro](T::Error e, const QString &d) { if (e == T::ErrorNoNetwork || e == T::ErrorPackageDownloadFailed || e == T::ErrorCannotFetchSources) *erro = QStringLiteral("A internet caiu no meio. Tente de novo"); qWarning("loja: lista do Debian: %d %s", int(e), qPrintable(d)); });
        connect(c, &T::finished, this, [this, erro] {
            T *g = PackageKit::Daemon::getUpdates(); auto l = std::make_shared<QStringList>(); auto seg = std::make_shared<int>(0); connect(g, &T::package, this, [l, seg](T::Info i, const QString &id, const QString &) { if (i == T::InfoBlocked || i == T::InfoUnavailable) return; *l << id; if (i == T::InfoSecurity) ++*seg; });
            connect(g, &T::finished, this, [this, l, seg, erro](T::Exit s, uint) { Q_EMIT achou(s == T::ExitSuccess, *l, *seg, *erro); });
        });
    }
    void atualizar(const QStringList &l) { if (l.isEmpty()) { Q_EMIT acabou({}); return; } gente(true); seguir(PackageKit::Daemon::updatePackages(l)); }
    void instalar(const QString &nome)
    {
        gente(true);
        auto achados = std::make_shared<QStringList>(); T *r = PackageKit::Daemon::resolve(nome, T::FilterArch | T::FilterNewest); m_agora = r; connect(r, &T::package, this, [achados](T::Info i, const QString &id, const QString &) { if (i == T::InfoAvailable) *achados << id; });
        connect(r, &T::finished, this, [this, achados](T::Exit s, uint) { if (s == T::ExitCancelled) Q_EMIT acabou(QStringLiteral("parou")); else if (s != T::ExitSuccess || achados->isEmpty()) Q_EMIT acabou(QStringLiteral("Este app não está mais no Debian")); else seguir(PackageKit::Daemon::installPackages({achados->first()})); });
    }
    void parar() { if (m_agora) m_agora->cancel(); }
Q_SIGNALS:
    void achou(bool deu, const QStringList &pacotes, int seguranca, const QString &erro);
    void andou(const QString &estado, double parte);
    void pedeReiniciar();
    void acabou(const QString &erro);
private:
    // "tem alguém na frente do computador": sem isto o PackageKit nega na hora, sem abrir a janela de senha
    static void gente(bool sim) { PackageKit::Daemon::setHints(QStringList{sim ? QStringLiteral("interactive=true") : QStringLiteral("interactive=false"), QStringLiteral("locale=") + QLocale::system().name() + QStringLiteral(".UTF-8")}); }
    void seguir(T *tr)
    {
        m_agora = tr; auto erro = std::make_shared<QString>();
        connect(tr, &T::percentageChanged, this, [this, tr] { const uint p = tr->percentage(); if (p > 100) return; const auto s = tr->status(); Q_EMIT andou(s == T::StatusDownload ? QStringLiteral("baixando") : s == T::StatusWait || s == T::StatusDepResolve || s == T::StatusSetup || s == T::StatusRunning ? QStringLiteral("preparando") : QStringLiteral("instalando"), p / 100.); });
        connect(tr, &T::errorCode, this, [erro](T::Error c, const QString &d) { qWarning("loja: pacote: %d %s", int(c), qPrintable(d)); *erro = c == T::ErrorTransactionCancelled ? QStringLiteral("parou") : c == T::ErrorNoNetwork || c == T::ErrorPackageDownloadFailed || c == T::ErrorCannotFetchSources ? QStringLiteral("A internet caiu no meio. Tente de novo") : c == T::ErrorNoSpaceOnDevice ? QStringLiteral("Não coube no disco. Libere espaço e tente de novo") : c == T::ErrorNotAuthorized ? QStringLiteral("A permissão não foi dada") : c == T::ErrorCannotGetLock ? QStringLiteral("O sistema já está instalando outra coisa. Espere um pouco") : QStringLiteral("Não deu certo desta vez (") + d.simplified().left(160) + QStringLiteral(")"); });
        connect(tr, &T::requireRestart, this, [this](T::Restart r, const QString &) { if (r == T::RestartSystem || r == T::RestartSecuritySystem) Q_EMIT pedeReiniciar(); });
        connect(tr, &T::finished, this, [this, erro](T::Exit s, uint) { if (QFile::exists(QStringLiteral("/run/reboot-required"))) Q_EMIT pedeReiniciar(); if (s != T::ExitSuccess && erro->isEmpty()) *erro = s == T::ExitCancelled || s == T::ExitCancelledPriority ? QStringLiteral("parou") : s == T::ExitNeedUntrusted ? QStringLiteral("O pacote não tem assinatura conhecida") : QStringLiteral("A permissão não foi dada"); Q_EMIT acabou(s == T::ExitSuccess ? QString() : *erro); });
    }
    QPointer<T> m_agora;
};
