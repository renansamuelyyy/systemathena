#pragma once
// Agenda: os calendários e os compromissos do Calendário da Athena. Cada calendário é um arquivo .ics comum em
// ~/.local/share/athena/calendario (abre em qualquer outro programa). A cada mudança sai também um índice (agenda.json) com
// os próximos compromissos e avisos: é ele que a Busca e o despertador da área de trabalho leem, sem precisar deste app aberto.
#include <KCalendarCore/Event>
#include <KCalendarCore/MemoryCalendar>
#include <QColor>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

struct Calend {
    QString id, nome, tipo, url;          // tipo: local, feriados ou assinado (de um endereço da internet, só leitura)
    QColor cor; bool visivel = true; qint64 quando = 0;
    KCalendarCore::MemoryCalendar::Ptr cal; QByteArray texto;
};
struct Ocorrencia {
    QString uid, cal, titulo, onde; QColor cor; QDateTime ini, fim, rid; bool diaTodo = false, repete = false, ponto = false;   // ponto: feriado que não é folga
    KCalendarCore::Event::Ptr ev;
};

class Agenda : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int versao READ versao NOTIFY mudou)
    Q_PROPERTY(QVariantList calendarios READ calendarios NOTIFY mudou)
    Q_PROPERTY(QVariantMap aSeguir READ aSeguir NOTIFY seguirMudou)
    Q_PROPERTY(QDateTime hoje READ hojeMeiaNoite NOTIFY seguirMudou)          // com hora: um QDate viraria o dia de Londres no QML
    Q_PROPERTY(bool temDesfazer READ temDesfazer NOTIFY mudou)
    Q_PROPERTY(bool buscando READ buscando NOTIFY buscandoMudou)
public:
    explicit Agenda(QObject *pai = nullptr, bool soIndice = false);
    static QString raiz();
    int versao() const { return m_versao; }
    QVariantList calendarios() const;
    QVariantMap aSeguir() const;
    QDateTime hojeMeiaNoite() const { return QDate::currentDate().startOfDay(); }
    QDate hoje() const { return QDate::currentDate(); }
    bool temDesfazer() const { return !m_desfazer.isEmpty(); }
    bool buscando() const { return m_baixando > 0; }

    // o que as vistas mostram
    Q_INVOKABLE QVariantList mes(int ano, int mes) const;                       // as casas da grade: {data, dia, fora, hoje, eventos}
    Q_INVOKABLE QVariantList dias(const QDateTime &inicio, int quantos) const;      // um por dia: {data, hoje, inteiros, eventos (com coluna e colunas)}
    Q_INVOKABLE QVariantMap diasCheios(int ano) const;                          // "2026-12-24" → cor do primeiro compromisso
    Q_INVOKABLE QVariantMap evento(const QString &uid, qint64 inicio) const;
    Q_INVOKABLE QVariantMap achar(const QString &uid) const;                    // a próxima vez deste compromisso (ou a última)
    Q_INVOKABLE QString porExtenso(qint64 ini, qint64 fim, bool diaTodo) const;

    // mexer: "alcance" num compromisso que se repete: este, seguintes ou todos
    Q_INVOKABLE bool guardar(const QVariantMap &e, const QString &alcance = QStringLiteral("todos"));
    Q_INVOKABLE void apagar(const QString &uid, qint64 rid, const QString &alcance = QStringLiteral("todos"));
    Q_INVOKABLE void mover(const QString &uid, qint64 rid, qint64 ini, qint64 fim, bool diaTodo, const QString &alcance = QStringLiteral("todos"));
    Q_INVOKABLE void desfazer();

    Q_INVOKABLE QString novoCalendario(const QString &nome, const QColor &cor);
    Q_INVOKABLE void mudarCalendario(const QString &id, const QString &nome, const QColor &cor);
    Q_INVOKABLE void apagarCalendario(const QString &id);
    Q_INVOKABLE void mostrar(const QString &id, bool sim);
    Q_INVOKABLE void soEste(const QString &id);
    Q_INVOKABLE bool assinar(const QString &endereco, const QString &nome, const QColor &cor);
    Q_INVOKABLE void atualizarAssinados(bool ja = true);
    Q_INVOKABLE QVariantMap olharArquivo(const QUrl &u) const;                  // {quantos, nome, primeiro}
    Q_INVOKABLE int importar(const QUrl &u, const QString &id);
    Q_INVOKABLE bool exportar(const QString &id, const QUrl &u);
    void gravarIndice() const;

Q_SIGNALS:
    void mudou();
    void seguirMudou();
    void buscandoMudou();
    void aviso(const QString &texto, bool desfazer);

private:
    using Ev = KCalendarCore::Event::Ptr;
    void ler();
    void lerArquivo(Calend &c);
    void primeiraVez();
    bool gravar(Calend &c);
    void gravarLista() const;
    void depois();                                   // mudou alguma coisa: telas, índice
    Calend *cal(const QString &id);
    const Calend *cal(const QString &id) const { return const_cast<Agenda *>(this)->cal(id); }
    Calend *donoDe(const QString &uid);
    QList<Ocorrencia> ocorrencias(const QDateTime &de, const QDateTime &ate, bool todos = false) const;
    static QList<Ocorrencia> feriados(int ano);
    QVariantMap mapa(const Ocorrencia &o) const;
    static void preencher(const Ev &ev, const QVariantMap &e);
    static void repetir(const Ev &ev, const QVariantMap &r);
    static QVariantMap comoRepete(const Ev &ev);
    void lembrarDe(const QStringList &ids);          // guarda como estava, para o Desfazer
    void baixar(const QString &id);

    QList<Calend> m_cals; int m_versao = 0, m_baixando = 0; qint64 m_gravei = 0;
    QList<QList<QPair<QString, QByteArray>>> m_desfazer;
    QFileSystemWatcher m_vigia; QTimer m_ler, m_minuto, m_indice;
    mutable QHash<int, QList<Ocorrencia>> m_feriados;
};
