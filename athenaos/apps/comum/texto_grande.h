#pragma once
// O TextEdit só desenha o pedaço que está na tela se souber que o texto é grande, e o Qt só confere isso quando o texto chega pela
// propriedade "text". Aqui o texto chega pelo documento: sem este aviso, 1 MB de texto gastava 700 MB de memória.
#include <QQuickItem>
#include <QQuickTextDocument>
#include <QTextDocument>

struct TextoGrande : QQuickItem {
    static void conferir(QQuickTextDocument *d)
    {
        auto *i = d ? qobject_cast<QQuickItem *>(d->parent()) : nullptr;
        if (i && d->textDocument() && d->textDocument()->characterCount() > 6000 && !(i->flags() & QQuickItem::ItemObservesViewport)) (i->*(&TextoGrande::setFlag))(QQuickItem::ItemObservesViewport, true);
    }
};
