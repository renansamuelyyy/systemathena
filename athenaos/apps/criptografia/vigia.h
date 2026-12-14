#pragma once
#include <QDBusUnixFileDescriptor>
#include <QObject>

class Vigia : public QObject
{
    Q_OBJECT
public:
    explicit Vigia(QObject *pai = nullptr);

private Q_SLOTS:
    void conferir();
    void telaBloqueada(bool ativa);
    void vaiSuspender(bool vai);
    void vaiDesligar(bool vai);

private:
    struct Aberto {
        QString id, arquivo;
        quint64 inicio;
        bool trancarTela, trancarSuspender, trancarChave;
        int apos;
        QString chave;   // "pendrive|/run/media/…" ou "fido|/dev/hidrawN" (vazio: aberto com o código ou é o escondido)
        QString nome;
    };
    QList<Aberto> abertos() const;
    void trancar(const Aberto &a, const char *motivo);
    void segurar();
    QDBusUnixFileDescriptor m_inibidor;
};

int rodarVigia(int argc, char **argv);
