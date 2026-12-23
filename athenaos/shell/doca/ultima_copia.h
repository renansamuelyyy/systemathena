#pragma once
// No Wayland, o que foi copiado mora no app de origem: fechar a janela apagava a cópia (copiar arquivos, fechar o Arquivos
// e colar em outro lugar não colava nada). A doca guarda a última cópia na memória e a devolve quando o app fecha.
// Senhas nunca são guardadas aqui, e quem esvazia de propósito (tempo de Privacidade, "Limpar tudo") chama esquecer().
#include <QFileInfo>
#include <QImage>
#include <QMap>
#include <QMimeData>
#include <QUrl>

struct UltimaCopia {
    static inline QMap<QString, QByteArray> formatos;
    static inline QImage imagem;
    static void esquecer() { formatos.clear(); imagem = QImage(); }
    static bool tem() { return !formatos.isEmpty() || !imagem.isNull(); }
    static bool recorte() { return formatos.value(QStringLiteral("application/x-kde-cutselection")).startsWith('1'); }
    static void guardar(const QMimeData *d)
    {
        esquecer();
        if (!d || d->data(QStringLiteral("x-kde-passwordManagerHint")) == "secret") return;
        static const QStringList quais{QStringLiteral("text/uri-list"), QStringLiteral("application/x-kde4-urilist"), QStringLiteral("application/x-kde-cutselection"),
                                       QStringLiteral("x-special/gnome-copied-files"), QStringLiteral("text/html"), QStringLiteral("text/rtf"),
                                       QStringLiteral("text/plain;charset=utf-8"), QStringLiteral("text/plain")};
        const QStringList ha = d->formats();
        qsizetype total = 0;
        for (const QString &f : quais) {
            if (!ha.contains(f)) continue;
            const QByteArray b = d->data(f);
            total += b.size();
            if (total > 16 * 1024 * 1024) { esquecer(); return; }
            formatos.insert(f, b);
        }
        if (formatos.isEmpty() && d->hasImage()) imagem = qvariant_cast<QImage>(d->imageData());
    }
    // arquivos que já não existem (recortados e colados, apagados) não voltam
    static QMimeData *devolver()
    {
        if (!tem()) return nullptr;
        auto *d = new QMimeData;
        for (auto i = formatos.cbegin(); i != formatos.cend(); ++i) d->setData(i.key(), i.value());
        if (!imagem.isNull()) d->setImageData(imagem);
        for (const QUrl &u : d->urls())
            if (u.isLocalFile() && !QFileInfo::exists(u.toLocalFile())) { delete d; esquecer(); return nullptr; }
        return d;
    }
};
