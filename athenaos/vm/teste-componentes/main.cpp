// SOMENTE TESTE: os controles do Qt Widgets no estilo do sistema, na mesma arrumação da tela "Componentes" do
// desenho. --menu abre o menu, --dica mostra a dica; --paleta claro|escuro só para testar fora do KDE.
#include <QApplication>
#include <cstdio>
#include <QCheckBox>
#include <QComboBox>
#include <QHBoxLayout>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QMenu>
#include <QProgressBar>
#include <QPushButton>
#include <QRadioButton>
#include <QScrollArea>
#include <QSlider>
#include <QStyleFactory>
#include <QTabBar>
#include <QTabWidget>
#include <QTimer>
#include <QToolTip>
#include <QVBoxLayout>

static QLabel *rotulo(const QString &t)
{
    auto *l = new QLabel(t);
    QFont f = l->font();
    f.setPixelSize(11);
    f.setWeight(QFont::DemiBold);
    l->setFont(f);
    QPalette p = l->palette();
    QColor c = p.color(QPalette::WindowText);
    c.setAlphaF(.42);
    p.setColor(QPalette::WindowText, c);
    l->setPalette(p);
    l->setContentsMargins(0, 14, 0, 4);
    return l;
}

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    const QStringList a = app.arguments();
    const int ip = a.indexOf(QStringLiteral("--paleta"));
    if (ip >= 0) {
        const bool esc = a.value(ip + 1) == QLatin1String("escuro");
        QPalette p;
        p.setColor(QPalette::Window, esc ? QColor(29, 31, 38) : QColor(255, 255, 255));
        p.setColor(QPalette::WindowText, esc ? QColor(242, 244, 248) : QColor(28, 31, 38));
        p.setColor(QPalette::Base, esc ? QColor(38, 40, 48) : QColor(255, 255, 255));
        p.setColor(QPalette::AlternateBase, esc ? QColor(38, 40, 48) : QColor(245, 245, 247));
        p.setColor(QPalette::Text, esc ? QColor(242, 244, 248) : QColor(28, 31, 38));
        p.setColor(QPalette::Button, esc ? QColor(29, 31, 38) : QColor(255, 255, 255));
        p.setColor(QPalette::ButtonText, esc ? QColor(242, 244, 248) : QColor(28, 31, 38));
        p.setColor(QPalette::Highlight, QColor(52, 120, 246));
        p.setColor(QPalette::HighlightedText, Qt::white);
        p.setColor(QPalette::ToolTipBase, esc ? QColor(58, 61, 72) : QColor(28, 31, 38));
        p.setColor(QPalette::ToolTipText, Qt::white);
        p.setColor(QPalette::PlaceholderText, esc ? QColor(242, 244, 248, 107) : QColor(28, 31, 38, 107));
        app.setPalette(p);
    }
    QFont f(QStringLiteral("Inter"));
    f.setPixelSize(13);
    if (ip >= 0) app.setFont(f);

    auto *jan = new QWidget;
    jan->setWindowTitle(QStringLiteral("Componentes"));
    auto *h = new QHBoxLayout(jan);
    h->setContentsMargins(32, 4, 32, 24);
    h->setSpacing(28);
    auto *esq = new QVBoxLayout;
    esq->setSpacing(0);
    auto *dir = new QVBoxLayout;
    dir->setSpacing(0);
    h->addLayout(esq, 1);
    h->addLayout(dir);

    esq->addWidget(rotulo(QStringLiteral("BOTÕES")));
    auto *bts = new QHBoxLayout;
    bts->setSpacing(10);
    bts->addWidget(new QPushButton(QStringLiteral("Cancelar")));
    auto *salvar = new QPushButton(QStringLiteral("Salvar"));
    salvar->setDefault(true);
    bts->addWidget(salvar);
    auto *des = new QPushButton(QStringLiteral("Desativado"));
    des->setEnabled(false);
    bts->addWidget(des);
    bts->addStretch();
    esq->addLayout(bts);

    esq->addWidget(rotulo(QStringLiteral("CAMPOS")));
    auto *c1 = new QLineEdit;
    c1->setPlaceholderText(QStringLiteral("Nome do arquivo"));
    auto *c2 = new QLineEdit(QStringLiteral("relatorio-final.pdf"));
    esq->addWidget(c1);
    esq->addSpacing(8);
    esq->addWidget(c2);

    esq->addWidget(rotulo(QStringLiteral("ESCOLHAS")));
    auto *esc = new QHBoxLayout;
    esc->setSpacing(10);
    auto *combo = new QComboBox;
    combo->addItems({QStringLiteral("Português (Brasil)"), QStringLiteral("English")});
    combo->setFixedWidth(170);
    esc->addWidget(combo);
    auto *abas = new QTabBar;
    abas->addTab(QStringLiteral("Geral"));
    abas->addTab(QStringLiteral("Perfis"));
    abas->addTab(QStringLiteral("Avançado"));
    abas->setUsesScrollButtons(false);
    abas->setExpanding(false);
    esc->addWidget(abas);
    esc->addStretch();
    esq->addLayout(esc);

    esq->addWidget(rotulo(QStringLiteral("MARCAR")));
    auto *m1 = new QHBoxLayout;
    m1->setSpacing(16);
    auto *cb1 = new QCheckBox(QStringLiteral("Mostrar ocultos"));
    cb1->setChecked(true);
    m1->addWidget(cb1);
    m1->addWidget(new QCheckBox(QStringLiteral("Só leitura")));
    m1->addStretch();
    esq->addLayout(m1);
    esq->addSpacing(8);
    auto *m2 = new QHBoxLayout;
    m2->setSpacing(16);
    auto *r1 = new QRadioButton(QStringLiteral("Claro"));
    r1->setChecked(true);
    m2->addWidget(r1);
    m2->addWidget(new QRadioButton(QStringLiteral("Escuro")));
    m2->addStretch();
    esq->addLayout(m2);

    esq->addWidget(rotulo(QStringLiteral("NÍVEL")));
    auto *sl = new QSlider(Qt::Horizontal);
    sl->setRange(0, 100);
    sl->setValue(62);
    sl->setFixedWidth(220);
    esq->addWidget(sl);
    esq->addSpacing(12);
    auto *pb = new QProgressBar;
    pb->setRange(0, 100);
    pb->setValue(40);
    pb->setTextVisible(false);
    pb->setFixedWidth(220);
    esq->addWidget(pb);
    esq->addWidget(rotulo(QStringLiteral("ABAS DE DOCUMENTO")));
    auto *doc = new QTabWidget;
    doc->setDocumentMode(true);
    doc->setTabsClosable(true);
    doc->tabBar()->setExpanding(false);
    doc->addTab(new QWidget, QStringLiteral("~ : bash"));
    doc->addTab(new QWidget, QStringLiteral("athenaos : make"));
    doc->setFixedHeight(80);
    esq->addWidget(doc);
    esq->addStretch();

    dir->addWidget(rotulo(QStringLiteral("MENU")));
    auto *botMenu = new QPushButton(QStringLiteral("Editar"));
    auto *menu = new QMenu(botMenu);
    menu->addAction(QStringLiteral("Copiar"));
    menu->addAction(QStringLiteral("Colar"));
    menu->addAction(QStringLiteral("Selecionar tudo"));
    menu->addSeparator();
    menu->addAction(QStringLiteral("Preferências…"));
    botMenu->setMenu(menu);
    dir->addWidget(botMenu, 0, Qt::AlignLeft);
    dir->addWidget(rotulo(QStringLiteral("LISTA")));
    auto *lista = new QListWidget;
    lista->addItems({QStringLiteral("Documentos"), QStringLiteral("Imagens"), QStringLiteral("Música")});
    lista->setCurrentRow(1);
    lista->setFixedSize(260, 130);
    dir->addWidget(lista);
    dir->addWidget(rotulo(QStringLiteral("ROLAGEM")));
    auto *area = new QScrollArea;
    auto *alto = new QLabel(QString(QStringLiteral("Texto\n")).repeated(40));
    area->setWidget(alto);
    area->setFixedSize(260, 120);
    dir->addWidget(area);
    dir->addStretch();

    jan->resize(790, 680);
    QTimer::singleShot(1000, [lista, area] {
        printf("ATHENA_COMPONENTES moldura_lista=%d largura=%d moldura_rolagem=%d estilo=%s\n", int(lista->frameShape()), lista->frameWidth(),
               int(area->frameShape()), qPrintable(QApplication::style()->name()));
        fflush(stdout);
    });
    jan->show();
    // --foco-menu: o botão "Editar" fica com o foco; o teste clica na janela e aperta espaço (assim o menu abre como
    // num clique de verdade: no Wayland um menu só abre de verdade em resposta a um clique ou tecla)
    if (a.contains(QStringLiteral("--foco-menu")))
        QTimer::singleShot(300, [botMenu] { botMenu->setFocus(Qt::OtherFocusReason); });
    if (a.contains(QStringLiteral("--menu")))
        QTimer::singleShot(800, [botMenu] { botMenu->showMenu(); });
    if (a.contains(QStringLiteral("--dica")))
        QTimer::singleShot(800, [botMenu] { QToolTip::showText(botMenu->mapToGlobal(QPoint(0, botMenu->height() + 8)), QStringLiteral("Dica: Ctrl+Shift+T abre uma aba"), botMenu); });
    const int ig = a.indexOf(QStringLiteral("--imagem"));
    if (ig >= 0) {
        c2->setFocus();
        QTimer::singleShot(1200, [jan, a, ig, menu] {
            const QString base = a.value(ig + 1);
            jan->grab().save(base);
            QString b2 = base;
            if (menu->isVisible()) menu->grab().save(b2.replace(QLatin1String(".png"), QLatin1String("-menu.png")));
            for (QWidget *t : QApplication::topLevelWidgets())
                if (t->isVisible() && t->inherits("QTipLabel")) { QString b3 = base; t->grab().save(b3.replace(QLatin1String(".png"), QLatin1String("-dica.png"))); }
            QApplication::quit();
        });
    }
    return app.exec();
}
