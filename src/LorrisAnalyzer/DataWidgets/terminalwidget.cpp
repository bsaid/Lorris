/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#include "ScriptWidget/engines/scriptengine.h"
#include "terminalwidget.h"

#include "../../ui/terminal.h"

REGISTER_DATAWIDGET(WIDGET_TERMINAL, Terminal, NULL)
W_TR(QT_TRANSLATE_NOOP("DataWidget", "Terminal"))

TerminalWidget::TerminalWidget(QWidget *parent) : ScriptWidget(parent)
{

}

void TerminalWidget::setUp(Storage *storage)
{
    ScriptWidget::setUp(storage);

    QFile f(":/examples/terminal.py");
    if(!f.open(QIODevice::ReadOnly))
        return;

    m_engine->setSource(QString::fromUtf8(f.readAll()));
}

TerminalWidget::~TerminalWidget()
{

}

void TerminalWidget::newData(analyzer_data *data, quint32 index)
{
    if(this->isAssigned()) {
        QString str = data->getString(m_info.pos);
        if(!str.isEmpty())
            m_terminal->appendText(str);
    } else {
        ScriptWidget::newData(data, index);
    }
}
