/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#include "pythonengine.h"

#include <QTimer>

#include "../../../widgetarea.h"
#include "../../datawidget.h"
#include "scriptengine.h"
#include "../scriptstorage.h"
#include "../scriptwidget.h"

ScriptEngine::ScriptEngine(WidgetArea *area, quint32 w_id, ScriptWidget *parent) :
    QObject(parent)
{
    m_x = m_y = 0;
    m_storage = new ScriptStorage(this);
    m_area = area;
    m_widget_id = w_id;
}

ScriptEngine::~ScriptEngine()
{
    delete m_storage;
}

QStringList ScriptEngine::getEngineList()
{
    static const QStringList list = (QStringList() << "Python 3");
    return list;
}

ScriptEngine *ScriptEngine::getEngine(int idx, WidgetArea *area, quint32 w_id, ScriptWidget *parent)
{
    switch(idx)
    {
        case ENGINE_PYTHON: return new PythonEngine(area, w_id, parent);
    }
    return NULL;
}

QString ScriptEngine::sanitizeWidgetName(QString const & name)
{
    if (name.isEmpty())
        return QString();

    if (!name[0].isLetter() && name[0] != '_')
       return QString();

    for (int i = 1; i < name.size(); ++i)
    {
        if (!name[i].isLetterOrNumber() && name[i] != '_')
            return QString();
    }

    return name;
}

Storage *ScriptEngine::getStorage() const
{
    return m_area->getStorage();
}
