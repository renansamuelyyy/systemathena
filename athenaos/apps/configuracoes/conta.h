// A senha da conta: mudar pelo próprio "passwd" do sistema. As senhas vão pela entrada dele: nunca na linha de comando, em arquivo ou registro
#pragma once
#include <QObject>
#include <QProcess>

class Conta : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool temSenha() const;
    Q_INVOKABLE bool discoTrancado() const;                 // o disco (ou o pendrive) pede outra senha ao ligar
    Q_INVOKABLE int forca(const QString &senha) const;      // 0 a 5
    Q_INVOKABLE void mudar(const QString &agora, const QString &nova);      // responde em mudou()
Q_SIGNALS:
    void mudou(const QString &onde, const QString &erro);   // onde: "agora" ou "nova" (o campo com problema); vazio: deu certo
private:
    bool m_indo = false;
};
