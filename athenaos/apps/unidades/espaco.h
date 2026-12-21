// "Ver o que ocupa espaço" (desenho "O que faltava", pranchas 11 e 12): as pastas de um lugar, maiores primeiro, e os
// arquivos grandes de tudo o que está embaixo dele. A conta roda numa linha à parte, só quando a página abre.
#pragma once
#include <QObject>
#include <QVariantList>
#include <QFutureWatcher>
#include <atomic>

class Espaco : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool medindo READ medindo NOTIFY medindoMudou)
public:
    explicit Espaco(QObject *parent = nullptr) : QObject(parent) {}
    ~Espaco() override { m_parar = true; m_vigia.waitForFinished(); }
    bool medindo() const { return m_vigia.isRunning(); }

    Q_INVOKABLE void medir(const QString &pasta);              // → pronto(pasta, itens, grandes, total)
    Q_INVOKABLE void parar() { m_parar = true; }
    Q_INVOKABLE void mostrar(const QString &caminho);          // abre o Arquivos com ele escolhido
    Q_INVOKABLE void abrir(const QString &caminho);            // pasta: abre no Arquivos
    Q_INVOKABLE void paraLixeira(const QString &caminho);      // → movido(caminho, ok)
    Q_INVOKABLE QString tamanho(double bytes) const;
    Q_INVOKABLE QString pastaPessoal() const;

Q_SIGNALS:
    void medindoMudou();
    void pronto(const QString &pasta, const QVariantList &itens, const QVariantList &grandes, double total);
    void movido(const QString &caminho, bool ok);

private:
    QFutureWatcher<QVariantMap> m_vigia;
    std::atomic_bool m_parar{false};
};
