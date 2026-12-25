#pragma once
// Uma nota em Markdown → título, resumo, texto limpo, foto e tarefas: o mesmo para a lista das Notas e para a Busca.
#include <QRegularExpression>
#include <QString>
#include <QStringList>
#include <QUrl>

struct ResumoNota { QString titulo, trecho, texto, foto; bool fixada = false; int tarefas = 0; };

inline ResumoNota resumirNota(const QString &markdown)
{
    ResumoNota n;
    QString t = markdown;
    if (t.startsWith(QLatin1String("---\n"))) { const int fim = int(t.indexOf(QLatin1String("\n---"), 4)); if (fim > 0) { n.fixada = t.left(fim).contains(QLatin1String("\nfixada: true")); t = t.mid(fim + 4); } }
    static const QRegularExpression foto(QStringLiteral("!\\[[^\\]]*\\]\\((?:\\.\\./)*\\.anexos/([^)]+)\\)")), anexo(QStringLiteral("^!?\\[[^\\]]*\\]\\((?:\\.\\./)*\\.anexos/[^)]+\\)$")), tarefa(QStringLiteral("^\\s*[-*+] \\[([ xX])\\] ?")), marca(QStringLiteral("^\\s*(#{1,6} |[-*+] |\\d{1,3}[.)] |\\\\(?=[-+#\\d]))")),
        sinais(QStringLiteral("\\*\\*|~~|(?<!\\\\)[*`]")), link(QStringLiteral("\\[([^\\]]+)\\]\\([^)]+\\)")), escapes(QStringLiteral("\\\\([\\\\*_~`|\\[\\]])"));
    if (const auto m = foto.match(t); m.hasMatch()) n.foto = QUrl::fromPercentEncoding(m.captured(1).toUtf8());
    QStringList linhas, resumo; bool titulo = false;
    for (const QString &l : t.split(QLatin1Char('\n'))) {
        QString s = l.trimmed(); if (s.isEmpty() || s == QLatin1String("&nbsp;")) continue;
        if (anexo.match(s).hasMatch()) continue;
        if (s.startsWith(QLatin1Char('|'))) { if (s.contains(QLatin1String("---"))) continue; s.replace(QLatin1Char('|'), QLatin1Char(' ')); s = s.simplified(); }
        const bool enfeite = l.trimmed().startsWith(QLatin1Char('|')) || s.startsWith(QLatin1String("##")), ehTarefa = tarefa.match(s).hasMatch(); if (ehTarefa) ++n.tarefas;
        const bool cab = s == QLatin1String("#") || s.startsWith(QLatin1String("# ")); if (s == QLatin1String("#")) s.clear();
        s.remove(tarefa); s.remove(marca); s.replace(link, QStringLiteral("\\1")); s.remove(sinais); s.replace(escapes, QStringLiteral("\\1")); s.replace(QStringLiteral("<br>"), QStringLiteral(" "));
        s = s.trimmed();
        if (!titulo && (cab || linhas.isEmpty())) { titulo = true; n.titulo = s; if (cab || !s.isEmpty()) continue; }
        if (!s.isEmpty() && linhas.size() < 400) { linhas << s; if (!enfeite) resumo << s; }
    }
    // no resumo, as linhas viram uma frase: "Protetor, cadeira, isopor"
    QString r; for (const QString &s : std::as_const(resumo.isEmpty() ? linhas : resumo)) { if (!r.isEmpty()) r += QStringLiteral(".,;:!?").contains(r.back()) ? QStringLiteral(" ") : QStringLiteral(", "); r += s; if (r.size() > 200) break; }
    n.trecho = r.left(200);
    n.texto = linhas.join(QLatin1Char('\n'));
    return n;
}
