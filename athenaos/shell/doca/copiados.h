#pragma once
// O que foi copiado (Meta+V, desenho "O que faltava", pranchas 7 e 8): os últimos 30 itens (texto, links e imagens)
// ficam na memória do Plasma (a doca já está lá e já vigia a área de transferência: nenhum programa novo em
// segundo plano). Nada vai para o disco, só os fixados (a pessoa fixa com a estrela). Senha copiada de um
// gerenciador (marcada pelo app) aparece escondida e some em 30 segundos, como em Privacidade.
// O Meta+V (athena-copiados) pede a lista e manda colar pelo D-Bus: org.athena.Doca /org/athena/Copiados.
#include "ultima_copia.h"
#include <KSystemClipboard>
#include <QBuffer>
#include <QClipboard>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

class Copiados : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Copiados")

    struct Item {
        qint64 id = 0;
        QString tipo;          // texto, link, imagem, senha
        QString texto;
        QByteArray png;        // imagem inteira (para colar de novo)
        QByteArray chave;      // para não repetir o mesmo item
        QSize tamanho;
        QString miniatura;     // data:image/jpeg;base64,… (68 px)
        qint64 quando = 0;     // ms
        qint64 expira = 0;     // ms (senhas)
        bool fixo = false;
    };

public:
    explicit Copiados(QObject *pai) : QObject(pai)
    {
        m_area = KSystemClipboard::instance();
        if (m_area) connect(m_area, &KSystemClipboard::changed, this, &Copiados::mudou);
        m_relogio.setInterval(1000);
        connect(&m_relogio, &QTimer::timeout, this, &Copiados::expirar);
        lerFixos();
    }

public Q_SLOTS:
    Q_SCRIPTABLE QString Lista() const
    {
        QJsonArray a;
        for (const Item &i : m_itens) {
            QJsonObject o{{"id", double(i.id)}, {"tipo", i.tipo}, {"quando", double(i.quando)}, {"fixo", i.fixo}};
            if (i.tipo == QLatin1String("senha")) o.insert(QStringLiteral("expira"), double(i.expira));
            else o.insert(QStringLiteral("texto"), i.texto.left(2000));
            if (i.tipo == QLatin1String("imagem")) {
                o.insert(QStringLiteral("miniatura"), i.miniatura);
                o.insert(QStringLiteral("largura"), i.tamanho.width());
                o.insert(QStringLiteral("altura"), i.tamanho.height());
            }
            a.append(o);
        }
        return QString::fromUtf8(QJsonDocument(a).toJson(QJsonDocument::Compact));
    }
    // põe o item na área de transferência (o Meta+V aperta Ctrl+V em seguida) e sobe para o topo
    Q_SCRIPTABLE bool Colar(qlonglong id)
    {
        const int n = indice(id);
        if (n < 0 || !m_area) return false;
        Item i = m_itens.takeAt(n);
        auto *d = new QMimeData;
        if (i.tipo == QLatin1String("imagem")) d->setImageData(QImage::fromData(i.png, "PNG"));
        else {
            d->setText(i.texto);
            if (i.tipo == QLatin1String("link") && i.texto.startsWith(QLatin1String("http"))) d->setUrls({QUrl(i.texto)});
            if (i.tipo == QLatin1String("senha")) d->setData(QStringLiteral("x-kde-passwordManagerHint"), "secret");
        }
        i.quando = QDateTime::currentMSecsSinceEpoch();
        m_itens.prepend(i);
        m_proprio = i.chave;
        m_area->setMimeData(d, QClipboard::Clipboard);
        return true;
    }
    // o Emoji (Meta+.) põe o emoji aqui: quem segura o texto para colar é a doca, não a janela que já fechou
    Q_SCRIPTABLE bool ColocarTexto(const QString &texto)
    {
        if (!m_area || texto.isEmpty()) return false;
        auto *d = new QMimeData;
        d->setText(texto);
        m_area->setMimeData(d, QClipboard::Clipboard);
        return true;
    }
    Q_SCRIPTABLE void Fixar(qlonglong id, bool fixo)
    {
        const int n = indice(id);
        if (n < 0 || m_itens[n].tipo == QLatin1String("senha")) return;
        m_itens[n].fixo = fixo;
        salvarFixos();
    }
    Q_SCRIPTABLE void Apagar(qlonglong id)
    {
        const int n = indice(id);
        if (n < 0) return;
        const bool fixo = m_itens[n].fixo; const qint64 agora = QDateTime::currentMSecsSinceEpoch();
        if (agora - m_tirouEm > 7000) m_tirados.clear();
        m_tirouEm = agora; m_tirados.append({n, m_itens.takeAt(n)}); QTimer::singleShot(8000, this, [this] { if (QDateTime::currentMSecsSinceEpoch() - m_tirouEm >= 7000) m_tirados.clear(); });
        if (fixo) salvarFixos();
    }
    // traz de volta o que saiu nos últimos segundos, cada um no seu lugar (senha vencida não volta)
    Q_SCRIPTABLE void DesfazerApagar()
    {
        bool fixo = false;
        for (int k = m_tirados.size() - 1; k >= 0; --k) {
            const Item &i = m_tirados[k].second; if ((i.expira && i.expira <= QDateTime::currentMSecsSinceEpoch()) || indice(i.id) >= 0) continue;
            fixo |= i.fixo; m_itens.insert(qMin(m_tirados[k].first, int(m_itens.size())), i);
        }
        m_tirados.clear(); m_tirouEm = 0; if (fixo) salvarFixos();
    }
    // "Limpar tudo": tira o que não está fixado (e esvazia a área de transferência)
    Q_SCRIPTABLE void Limpar()
    {
        for (int n = m_itens.size() - 1; n >= 0; --n) if (!m_itens[n].fixo) m_itens.removeAt(n);
        UltimaCopia::esquecer();
        if (m_area) m_area->clear(QClipboard::Clipboard);
    }
    // o Arquivos avisa antes de esvaziar (o que foi recortado só cola uma vez)
    Q_SCRIPTABLE void Esquecer() { UltimaCopia::esquecer(); }

private:
    int indice(qint64 id) const
    {
        for (int n = 0; n < m_itens.size(); ++n) if (m_itens[n].id == id) return n;
        return -1;
    }
    void mudou(QClipboard::Mode modo)
    {
        if (modo != QClipboard::Clipboard || !m_area) return;
        const QMimeData *d = m_area->mimeData(QClipboard::Clipboard);
        if (!d || d->formats().isEmpty()) {   // o app de onde veio a cópia fechou: a cópia continua valendo
            if (UltimaCopia::tem()) QTimer::singleShot(UltimaCopia::recorte() ? 1500 : 0, this, [this] {
                const QMimeData *agora = m_area->mimeData(QClipboard::Clipboard);
                if (agora && !agora->formats().isEmpty()) return;
                if (QMimeData *v = UltimaCopia::devolver()) { m_devolvendo = true; m_area->setMimeData(v, QClipboard::Clipboard); }
            });
            return;
        }
        if (m_devolvendo) { m_devolvendo = false; return; }
        UltimaCopia::guardar(d);
        Item i;
        i.quando = QDateTime::currentMSecsSinceEpoch();
        if (d->data(QStringLiteral("x-kde-passwordManagerHint")) == "secret") {
            if (!d->hasText()) return;
            i.tipo = QStringLiteral("senha");
            i.texto = d->text();
            i.expira = i.quando + 30 * 1000;
            i.chave = "s" + QCryptographicHash::hash(i.texto.toUtf8(), QCryptographicHash::Sha256);
        } else if (d->hasImage()) {
            const QImage img = qvariant_cast<QImage>(d->imageData());
            if (img.isNull()) return;
            QBuffer b(&i.png); b.open(QIODevice::WriteOnly); img.save(&b, "PNG", 50);
            i.chave = "i" + QCryptographicHash::hash(i.png, QCryptographicHash::Sha256);
            i.tipo = QStringLiteral("imagem");
            i.tamanho = img.size();
            i.miniatura = miniatura(img);
        } else if (d->hasText()) {
            i.texto = d->text();
            if (i.texto.trimmed().isEmpty()) return;
            const QString t = i.texto.trimmed();
            const bool link = !t.contains(QLatin1Char('\n')) && !t.contains(QLatin1Char(' '))
                              && (t.startsWith(QLatin1String("http://")) || t.startsWith(QLatin1String("https://")) || t.startsWith(QLatin1String("www.")));
            i.tipo = link ? QStringLiteral("link") : QStringLiteral("texto");
            i.chave = "t" + QCryptographicHash::hash(i.texto.toUtf8(), QCryptographicHash::Sha256);
        } else return;
        // o mesmo que já está na lista sobe para o topo (o que o próprio Meta+V colou não duplica)
        if (i.chave == m_proprio) { m_proprio.clear(); return; }
        const int ja = [&] { for (int n = 0; n < m_itens.size(); ++n) if (m_itens[n].chave == i.chave) return n; return -1; }();
        if (ja >= 0) {
            Item v = m_itens.takeAt(ja);
            v.quando = i.quando; v.expira = i.expira;
            m_itens.prepend(v);
        } else {
            i.id = ++m_proximo;
            m_itens.prepend(i);
        }
        // últimos 30 (os fixados não contam e não saem)
        int soltos = 0;
        for (int n = 0; n < m_itens.size(); ++n)
            if (!m_itens[n].fixo && ++soltos > 30) { m_itens.removeAt(n); --n; }
        if (i.tipo == QLatin1String("senha")) m_relogio.start();
    }
    void expirar()
    {
        const qint64 agora = QDateTime::currentMSecsSinceEpoch();
        bool resta = false;
        for (int n = m_itens.size() - 1; n >= 0; --n) {
            if (m_itens[n].tipo != QLatin1String("senha")) continue;
            if (m_itens[n].expira <= agora) {
                // se a senha ainda estiver na área de transferência, sai de lá também
                const QMimeData *d = m_area ? m_area->mimeData(QClipboard::Clipboard) : nullptr;
                if (d && d->data(QStringLiteral("x-kde-passwordManagerHint")) == "secret" && d->text() == m_itens[n].texto) m_area->clear(QClipboard::Clipboard);
                m_itens[n].texto.fill(QLatin1Char(' '));
                m_itens.removeAt(n);
            } else resta = true;
        }
        if (!resta) m_relogio.stop();
    }
    static QString miniatura(const QImage &img)
    {
        const QImage m = img.scaled(68, 68, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
        const QImage c = m.copy((m.width() - 68) / 2, (m.height() - 68) / 2, 68, 68).convertToFormat(QImage::Format_RGB32);
        QByteArray b; QBuffer buf(&b); buf.open(QIODevice::WriteOnly); c.save(&buf, "JPEG", 85);
        return QStringLiteral("data:image/jpeg;base64,") + QString::fromLatin1(b.toBase64());
    }
    // fixados: ~/.local/share/athena/copiados/ (texto num JSON, imagens em PNG); só eles vão para o disco
    static QString pasta() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/copiados"); }
    void salvarFixos()
    {
        QDir().mkpath(pasta());
        QJsonArray a;
        QStringList imagens;
        for (const Item &i : m_itens) {
            if (!i.fixo) continue;
            QJsonObject o{{"tipo", i.tipo}};
            if (i.tipo == QLatin1String("imagem")) {
                const QString nome = QString::fromLatin1(i.chave.mid(1).toHex().left(32)) + QStringLiteral(".png");
                QFile f(pasta() + QLatin1Char('/') + nome);
                if (!f.exists() && f.open(QIODevice::WriteOnly)) f.write(i.png);
                o.insert(QStringLiteral("arquivo"), nome);
                imagens << nome;
            } else o.insert(QStringLiteral("texto"), i.texto);
            a.append(o);
        }
        QFile f(pasta() + QStringLiteral("/fixos.json"));
        if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(a).toJson(QJsonDocument::Compact)); f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); }
        // imagem que deixou de ser fixada sai do disco
        for (const QString &png : QDir(pasta()).entryList({QStringLiteral("*.png")}, QDir::Files))
            if (!imagens.contains(png)) QFile::remove(pasta() + QLatin1Char('/') + png);
    }
    void lerFixos()
    {
        QFile f(pasta() + QStringLiteral("/fixos.json"));
        if (!f.open(QIODevice::ReadOnly)) return;
        const QJsonArray a = QJsonDocument::fromJson(f.readAll()).array();
        for (const QJsonValue &v : a) {
            const QJsonObject o = v.toObject();
            Item i;
            i.id = ++m_proximo; i.fixo = true; i.tipo = o.value(QStringLiteral("tipo")).toString();
            i.quando = QFileInfo(f).lastModified().toMSecsSinceEpoch();
            if (i.tipo == QLatin1String("imagem")) {
                QFile p(pasta() + QLatin1Char('/') + o.value(QStringLiteral("arquivo")).toString());
                if (!p.open(QIODevice::ReadOnly)) continue;
                i.png = p.readAll();
                const QImage img = QImage::fromData(i.png, "PNG");
                if (img.isNull()) continue;
                i.tamanho = img.size(); i.miniatura = miniatura(img);
                i.chave = "i" + QCryptographicHash::hash(i.png, QCryptographicHash::Sha256);
            } else if (i.tipo == QLatin1String("texto") || i.tipo == QLatin1String("link")) {
                i.texto = o.value(QStringLiteral("texto")).toString();
                i.chave = "t" + QCryptographicHash::hash(i.texto.toUtf8(), QCryptographicHash::Sha256);
            } else continue;
            m_itens.append(i);
        }
    }

    KSystemClipboard *m_area = nullptr;
    QList<Item> m_itens;
    QList<std::pair<int, Item>> m_tirados; qint64 m_tirouEm = 0;        // para o desfazer
    QTimer m_relogio;
    QByteArray m_proprio;
    qint64 m_proximo = 0;
    bool m_devolvendo = false;
};
