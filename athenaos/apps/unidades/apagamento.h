#pragma once
#include <QObject>
#include <QVariant>

// Apagamento seguro de discos pelo serviço do sistema org.athena.Apagamento (NIST SP 800-88 Rev. 2):
// o que o disco aceita, começar (com a senha da pessoa), progresso, fim e o relatório em PDF.
class Apagamento : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool trabalhando READ trabalhando NOTIFY trabalhandoMudou)
public:
    explicit Apagamento(QObject *pai = nullptr);
    bool trabalhando() const { return m_trabalhando; }

    Q_INVOKABLE QVariantMap capacidades(const QString &dispositivo);
    Q_INVOKABLE void comecar(const QString &dispositivo, const QString &metodo, bool conferir, bool relatorio, const QString &senha);
    Q_INVOKABLE void abrirRelatorio(const QString &arquivo);

Q_SIGNALS:
    void trabalhandoMudou();
    void comecou(const QString &resposta);                 // "" = começou; "senha"; "erro: …"
    void progresso(const QString &etapa, int porcento);    // preparar · liberar · apagar · conferir · relatorio
    void terminou(bool ok, const QVariantMap &relatorio);  // relatorio.pdf = caminho do PDF (se pedido)

private Q_SLOTS:
    void sinalProgresso(const QString &dispositivo, const QString &etapa, int porcento);
    void sinalTerminou(const QString &dispositivo, bool ok, const QString &relatorio);

private:
    QString gerarPdf(const QVariantMap &r) const;
    QString m_dispositivo;
    bool m_trabalhando = false, m_pdf = true;
};
