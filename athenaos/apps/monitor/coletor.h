#pragma once
// Coletor: lê /proc numa outra linha de execução. Memória é a "proporcional" (PSS): a parte que dois apps dividem conta metade para cada um,
// e a soma bate com o total. Ela é cara de ler, então só é relida quando o tamanho do processo muda.
#include <QDBusConnection>
#include <QHash>
#include <QObject>
#include <QVariantMap>
#include <sys/types.h>

struct Proc { int pid = 0, pai = 0; uid_t dono = 0; QString nome, unidade, comando; quint64 tempo = 0, inicio = 0; double cpu = 0; qint64 mem = 0; };
struct Retrato { QList<Proc> procs; qint64 total = 0, usada = 0, trocaTotal = 0, troca = 0; double cpu = 0; int nucleos = 1; int abas = -1; QHash<int, QString> tocando; };
Q_DECLARE_METATYPE(Retrato)

class Coletor : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
public Q_SLOTS:
    void medir();
Q_SIGNALS:
    void pronto(const Retrato &r);
private:
    struct Antes { quint64 tempo = 0, inicio = 0; qint64 pss = -1, rss = 0; int idade = 0; };
    void abasDoFirefox(Retrato &r); void quemToca(Retrato &r);
    QHash<int, Antes> m_antes; quint64 m_total = 0, m_ocioso = 0; int m_vez = 0; qint64 m_quando = 0; int m_abas = -1;
};
