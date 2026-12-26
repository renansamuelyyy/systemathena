#pragma once
// Nomes para as frases das janelas: "O Discord", "A Loja", "uma foto", e o app de um processo.
#include <KService>
#include <QFile>
#include <QRegularExpression>
#include <QSet>
#include <QString>
#include <QVariantMap>

namespace Nomes
{
inline KService::Ptr servico(const QString &id)
{
    if (id.isEmpty()) return {};
    if (KService::Ptr s = KService::serviceByDesktopName(id)) return s;
    if (KService::Ptr s = KService::serviceByStorageId(id)) return s;
    return KService::serviceByDesktopName(id.toLower());
}
inline QString artigo(const QString &nome, bool maiusculo = true)
{
    static const QSet<QString> ela{QStringLiteral("Loja"), QStringLiteral("Calculadora"), QStringLiteral("Câmera"), QStringLiteral("Athena"), QStringLiteral("Criptografia"), QStringLiteral("Busca"), QStringLiteral("Lixeira"), QStringLiteral("Música")};
    static const QSet<QString> varios{QStringLiteral("Configurações"), QStringLiteral("Mensagens"), QStringLiteral("Unidades"), QStringLiteral("Notas"), QStringLiteral("Fotos"), QStringLiteral("Arquivos"), QStringLiteral("Mapas"), QStringLiteral("Vídeos"), QStringLiteral("Emojis"), QStringLiteral("Copiados")};
    const bool a = ela.contains(nome);
    if (varios.contains(nome)) return maiusculo ? QStringLiteral("O app %1").arg(nome) : QStringLiteral("o app %1").arg(nome);
    return (maiusculo ? (a ? QStringLiteral("A ") : QStringLiteral("O ")) : (a ? QStringLiteral("a ") : QStringLiteral("o "))) + nome;
}
// aparelhos Bluetooth, pela primeira palavra do nome: "a Caixa JBL", "a TV da Sala", "o Galaxy do Renan"
inline QString doAparelho(const QString &nome, bool maiusculo)
{
    static const QRegularExpression ela(QStringLiteral("^(caixa|caixinha|tv|smart ?tv|alexa|barra|soundbar|câmera|impressora|pulseira|balança|lousa|tela|lâmpada|televisão|caneta)\\b"), QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    const bool a = ela.match(nome).hasMatch(); return QLatin1String(maiusculo ? (a ? "A " : "O ") : (a ? "a " : "o ")) + nome;
}
inline bool isolado(const KService::Ptr &s) { return s && (s->entryPath().contains(QLatin1String("/flatpak/")) || s->exec().contains(QLatin1String("flatpak run"))); }
// app de um processo: o sistema abre cada um numa "gaveta" com o nome do .desktop (app-org.kde.kwrite-1234.scope)
inline KService::Ptr doProcesso(qint64 pid)
{
    for (int volta = 0; volta < 6 && pid > 1; ++volta) {
        QFile f(QStringLiteral("/proc/%1/cgroup").arg(pid));
        if (f.open(QIODevice::ReadOnly)) {
            QString c = QString::fromUtf8(f.readAll());
            static const QRegularExpression r(QStringLiteral("app-(?:flatpak-)?([^/]+?)(?:@[^/]*|-[0-9a-f]+)?\\.(?:scope|service)"));
            if (const auto m = r.match(c); m.hasMatch()) {
                QString id = m.captured(1); id.replace(QStringLiteral("\\x2d"), QStringLiteral("-"));
                if (KService::Ptr s = servico(id)) return s;
            }
        }
        QFile st(QStringLiteral("/proc/%1/stat").arg(pid));          // sobe para quem abriu (um comando chamado por um app)
        if (!st.open(QIODevice::ReadOnly)) break;
        pid = QString::fromUtf8(st.readAll()).section(QLatin1Char(')'), -1).trimmed().section(QLatin1Char(' '), 1, 1).toLongLong();
    }
    return {};
}
inline QVariantMap mapa(const KService::Ptr &s)
{
    if (!s) return {};
    return {{QStringLiteral("id"), s->desktopEntryName()}, {QStringLiteral("nome"), s->name()}, {QStringLiteral("icone"), s->icon()}, {QStringLiteral("o"), artigo(s->name())}, {QStringLiteral("isolado"), isolado(s)}};
}
}
