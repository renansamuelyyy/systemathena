#include "espaco.h"
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QLocale>
#include <QProcess>
#include <QStandardPaths>
#include <QtConcurrent>
#include <sys/stat.h>
#include <algorithm>
#include <vector>

namespace {
struct Grande { qint64 bytes; QString caminho; };

// soma uma pasta inteira sem sair do disco dela, sem seguir atalhos, contando o espaço de verdade no disco
qint64 somar(const QString &raiz, dev_t disco, std::vector<Grande> &grandes, const std::atomic_bool &parar)
{
    qint64 total = 0;
    QDirIterator it(raiz, QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDirIterator::NoIteratorFlags);
    while (it.hasNext()) {
        if (parar) return total;
        const QString p = it.next();
        struct stat st;
        if (lstat(QFile::encodeName(p).constData(), &st) != 0 || st.st_dev != disco) continue;
        if (S_ISLNK(st.st_mode)) continue;
        if (S_ISDIR(st.st_mode)) { total += somar(p, disco, grandes, parar); continue; }
        const qint64 b = qint64(st.st_blocks) * 512;
        total += b;
        if (b >= 50ll * 1024 * 1024) grandes.push_back({b, p});
    }
    return total;
}
}

void Espaco::medir(const QString &pasta)
{
    m_parar = true;
    m_vigia.waitForFinished();
    m_parar = false;
    disconnect(&m_vigia, nullptr, this, nullptr);
    connect(&m_vigia, &QFutureWatcher<QVariantMap>::finished, this, [this] {
        const QVariantMap r = m_vigia.result();
        Q_EMIT medindoMudou();
        if (!r.isEmpty()) Q_EMIT pronto(r.value("pasta").toString(), r.value("itens").toList(), r.value("grandes").toList(), r.value("total").toDouble());
    });
    m_vigia.setFuture(QtConcurrent::run([this, pasta]() -> QVariantMap {
        struct stat base;
        if (stat(QFile::encodeName(pasta).constData(), &base) != 0) return {};
        std::vector<Grande> grandes;
        QVariantList itens;
        qint64 total = 0, soltos = 0, escondidas = 0;
        const QFileInfoList filhos = QDir(pasta).entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
        QList<QPair<qint64, QVariantMap>> lista;
        for (const QFileInfo &f : filhos) {
            if (m_parar) return {};
            struct stat st;
            if (lstat(QFile::encodeName(f.absoluteFilePath()).constData(), &st) != 0 || st.st_dev != base.st_dev || S_ISLNK(st.st_mode)) continue;
            qint64 b;
            if (S_ISDIR(st.st_mode)) b = somar(f.absoluteFilePath(), base.st_dev, grandes, m_parar);
            else { b = qint64(st.st_blocks) * 512; if (b >= 50ll * 1024 * 1024) grandes.push_back({b, f.absoluteFilePath()}); }
            total += b;
            if (b < 1) continue;
            // arquivos soltos e pastas escondidas pequenas viram "Outros" (a lista fica curta e útil)
            if (!S_ISDIR(st.st_mode) || (f.fileName().startsWith('.') && b < 200ll * 1024 * 1024)) { soltos += b; if (S_ISDIR(st.st_mode)) escondidas += b; continue; }
            lista.append({b, QVariantMap{{"nome", f.fileName().startsWith('.') ? f.fileName().mid(1) : f.fileName()},
                                         {"caminho", f.absoluteFilePath()}, {"bytes", double(b)}, {"pasta", true}}});
        }
        std::sort(lista.begin(), lista.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
        for (const auto &p : lista) itens.append(p.second);
        if (soltos > 0) itens.append(QVariantMap{{"nome", escondidas > 0 ? QStringLiteral("Outros") : QStringLiteral("Arquivos nesta pasta")}, {"caminho", pasta}, {"bytes", double(soltos)}, {"pasta", false}});
        std::sort(grandes.begin(), grandes.end(), [](const Grande &a, const Grande &b) { return a.bytes > b.bytes; });
        QVariantList g;
        for (size_t i = 0; i < grandes.size() && i < 8; ++i) {
            const QFileInfo f(grandes[i].caminho);
            QString onde = QDir(pasta).relativeFilePath(f.absolutePath());
            if (onde == QLatin1String(".")) onde = QDir(pasta).dirName();
            g.append(QVariantMap{{"nome", f.fileName()}, {"caminho", grandes[i].caminho}, {"bytes", double(grandes[i].bytes)}, {"onde", onde.section('/', 0, 0)}});
        }
        return {{"pasta", pasta}, {"itens", itens}, {"grandes", g}, {"total", double(total)}};
    }));
    Q_EMIT medindoMudou();
}

void Espaco::mostrar(const QString &caminho)
{
    QProcess::startDetached(QStringLiteral("athena-arquivos"), {QStringLiteral("--selecionar"), caminho});
}

void Espaco::abrir(const QString &caminho)
{
    QProcess::startDetached(QStringLiteral("athena-arquivos"), {caminho});
}

void Espaco::paraLixeira(const QString &caminho)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, caminho](int codigo) { Q_EMIT movido(caminho, codigo == 0 && !QFileInfo::exists(caminho)); p->deleteLater(); });
    p->start(QStringLiteral("kioclient"), {QStringLiteral("move"), caminho, QStringLiteral("trash:/")});
}

QString Espaco::tamanho(double bytes) const
{
    return QLocale(QLocale::Portuguese, QLocale::Brazil).formattedDataSize(qint64(bytes), 1, QLocale::DataSizeSIFormat);
}

QString Espaco::pastaPessoal() const { return QDir::homePath(); }
