#pragma once
#include <QDBusObjectPath>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariant>

// Discos e pendrives pelo UDisks2 (o mesmo serviço que o KDE usa): a lista, o espaço, a saúde (SMART/NVMe),
// montar, ejetar e formatar. As partições ficam com o KDE Partition Manager ("Partições…").
class Discos : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)
    Q_PROPERTY(QVariantMap partes READ partes NOTIFY partesMudou)      // divisão do disco do sistema (Sistema, Apps, Seus arquivos)
    Q_PROPERTY(bool ocupado READ ocupado NOTIFY ocupadoMudou)
public:
    using Objetos = QMap<QDBusObjectPath, QMap<QString, QVariantMap>>;
    explicit Discos(QObject *pai = nullptr);

    QVariantList lista() const { return m_lista; }
    QVariantMap partes() const { return m_partes; }
    bool ocupado() const { return m_ocupado; }

    Q_INVOKABLE void abrir(const QString &id);
    Q_INVOKABLE void montar(const QString &id);
    Q_INVOKABLE void ejetar(const QString &id);
    Q_INVOKABLE void formatar(const QString &id, const QString &nome, const QString &tipo);
    Q_INVOKABLE void particoes();

Q_SIGNALS:
    void mudou();
    void partesMudou();
    void ocupadoMudou();
    void aviso(const QString &texto);

private:
    void ler();
    void calcularPartes(const QString &raiz, double usado);
    QString driveDoBloco(const QString &bloco, const Objetos &o) const;
    QList<QString> blocosDoDrive(const QString &drive, const Objetos &o) const;
    void setOcupado(bool o) { if (o != m_ocupado) { m_ocupado = o; Q_EMIT ocupadoMudou(); } }

    Objetos m_objetos;
    QVariantList m_lista;
    QVariantMap m_partes;
    QTimer m_atrasar;
    bool m_ocupado = false;
    qint64 m_partesEm = 0;
};
Q_DECLARE_METATYPE(Discos::Objetos)
