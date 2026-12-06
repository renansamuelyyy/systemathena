#pragma once
#include <QImage>
#include <vector>
#include <QObject>
#include <QPointer>
#include <QWindow>

class KWindowShadow;

// A janela das Configurações não usa a barra de título do sistema: o cabeçalho (título da página e os três
// botões) faz parte do desenho. A sombra é a do próprio KWin (protocolo de sombra do KDE, a mesma das
// janelas com barra) e o vidro da lateral é o desfoque do KWin por trás da janela — nada desenhado à mão
// fora da janela.
class Janela : public QObject
{
    Q_OBJECT
public:
    explicit Janela(QObject *pai = nullptr);
    // sombra (raio dos cantos em px), desfoque atrás da lateral (largura da lateral) e cor da sombra
    Q_INVOKABLE void preparar(QWindow *janela, int raio, int lateral, bool escuro);
    Q_INVOKABLE void mover(QWindow *janela);
    // o KWin desfoca por trás? (sem placa de vídeo ele desliga os efeitos: aí a lateral fica opaca)
    Q_INVOKABLE bool vidroDisponivel() const;
    Q_INVOKABLE void redimensionar(QWindow *janela, int bordas);   // Qt::Edges

private:
    QPointer<QWindow> m_janela;
    KWindowShadow *m_sombra = nullptr;
    int m_raio = 0, m_lateral = 0;
    bool m_escuro = false;
    void aplicarDesfoque();
};

// desfoque (≈ gaussiano, 3 caixas) de uma camada de opacidade; usado na sombra e no molde dos ícones
void desfocarAlfa(std::vector<float> &a, int w, int h, int r);
