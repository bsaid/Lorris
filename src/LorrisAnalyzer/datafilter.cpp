/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#include <Python.h>
#include <QScrollArea>
#include <QApplication>

#include "datafilter.h"
#include "../misc/utils.h"
#include "labellayout.h"
#include "DataWidgets/datawidget.h"

DataFilter::DataFilter(quint8 type, quint32 id, QString name, QObject *parent) : QObject(parent)
{
    m_type = type;
    m_id = id;
    m_name = name;
    m_layout = NULL;
    m_area = NULL;
    m_lastIdx = 0;
}

DataFilter::~DataFilter()
{
    //delete m_layout; layout is child of area
    delete m_area;
}

DataFilter *DataFilter::createFilter(quint8 type, quint32 id, const QString &name, QObject *parent)
{
    switch(type)
    {
        case FILTER_CONDITION:
            return new ConditionFilter(id, name, parent);
        case FILTER_EMPTY:
            return new EmptyFilter(id, name, parent);
        default:
            return NULL;
    }
}

void DataFilter::connectWidget(DataWidget *w, bool exclusive)
{
    if(exclusive)
    {
        const data_widget_info& i = w->getInfo();
        if(!i.filter.isNull())
        {
            disconnect(i.filter.data(), 0, w, 0);
            disconnect(w, 0, i.filter.data(), 0);
        }
    }

    disconnect(this, 0, w, 0); // prevent double-connect
    disconnect(w, 0, this, 0);

    connect(this, SIGNAL(newData(analyzer_data*,quint32)), w, SLOT(newData(analyzer_data*,quint32)));
    connect(w,    SIGNAL(updateForMe()),                      SLOT(updateForWidget()));
    connect(w,    SIGNAL(mouseStatus(bool,data_widget_info,qint32)), SLOT(widgetMouseStatus(bool,data_widget_info,qint32)));
}

void DataFilter::updateForWidget()
{
    Q_ASSERT(sender() && sender()->inherits("DataWidget"));

    if(m_lastData.hasData())
        ((DataWidget*)sender())->newData(&m_lastData, m_lastIdx);
}

void DataFilter::sendLastData()
{
    if(m_lastData.hasData())
        emit newData(&m_lastData, m_lastIdx);
}

void DataFilter::clearLastData()
{
    m_lastData.setData(NULL);
}

void DataFilter::handleData(analyzer_data *data, quint32 idx)
{
    if(!m_layout || !isOkay(data))
        return;

    m_layout->SetData(data);
    m_lastData.copy(data);
    m_lastIdx = idx;

    emit newData(data, idx);
}

void DataFilter::setHeader(analyzer_header *header)
{
    if(m_layout)
        m_layout->setHeader(header);
}

void DataFilter::setAreaAndLayout(QScrollArea *a, ScrollDataLayout *l)
{
    delete m_area;
    //delete m_layout; layout is child of area

    m_area = a;
    m_layout = l;

    if(m_layout)
    {
        m_area->setContextMenuPolicy(Qt::CustomContextMenu);
        connect(m_area, SIGNAL(customContextMenuRequested(QPoint)), SLOT(layoutContextMenu(QPoint)));
        m_layout->setDividers(m_dividers);
    }
}

void DataFilter::setDividers(const std::vector<int>& dividers) {
    m_dividers = dividers;
    if(m_layout)
        m_layout->setDividers(m_dividers);
}

void DataFilter::save(DataFileParser *file)
{
    file->writeBlockIdentifier("dataFilter");
    file->writeVal(m_type);
    file->writeVal(m_id);
    file->writeString(m_name);
    file->writeVal(m_lastIdx);

    file->writeBlockIdentifier("dataFilterDividers");
    file->writeVal<quint32>(m_dividers.size());
    for(const auto idx : m_dividers) {
        file->writeVal<qint32>(idx);
    }
}

void DataFilter::load(DataFileParser *file)
{
    m_lastIdx = file->readVal<quint32>();

    m_dividers.clear();
    if(file->seekToNextBlock("dataFilterDividers", "dataFilter")) {
        const auto size = file->readVal<quint32>();
        for(quint32 i = 0; i < size; ++i) {
            m_dividers.push_back(file->readVal<qint32>());
        }
    }
}

void DataFilter::widgetMouseStatus(bool in, const data_widget_info& info, qint32 parent)
{
    if(parent != -1)
        return;

    if(m_layout)
        m_layout->setHightlightLabel(info.pos, in);

    if(in && (qApp->keyboardModifiers() & Qt::ShiftModifier))
        emit activateTab();
}

void DataFilter::layoutContextMenu(const QPoint &pos)
{
    QMenu menu;

    QAction *title = menu.addAction(tr("Data format"));
    title->setEnabled(false);
    menu.addSeparator();

    QAction *act[] = {
        menu.addAction(tr("Hexadecimal")),
        menu.addAction(tr("Decimal")),
        menu.addAction(tr("ASCII"))
    };

    size_t curr = m_layout->getCurrentFmt();
    for(size_t i = 0; i < sizeof_array(act); ++i)
    {
        act[i]->setCheckable(true);
        act[i]->setChecked(i == curr);
    }

    QAction *res = menu.exec(m_area->mapToGlobal(pos));
    if(!res)
        return;

    for(size_t i = 0; i < sizeof_array(act); ++i)
    {
        if(act[i] != res)
            continue;

        if(i == curr)
            break;

        m_layout->fmtChanged(i);
        if(m_lastData.hasData())
            m_layout->SetData(&m_lastData);
        break;
    }
}

ConditionFilter::ConditionFilter(quint32 id, QString name, QObject *parent) :
    DataFilter(FILTER_CONDITION, id, name, parent)
{
}

ConditionFilter::~ConditionFilter()
{
    delete_vect(m_conditions);
}

bool ConditionFilter::isOkay(analyzer_data *data)
{
    for(quint32 i = 0; i < m_conditions.size(); ++i)
        if(!m_conditions[i]->isOkay(data))
            return false;
    return !m_conditions.empty();
}

void ConditionFilter::removeCondition(FilterCondition *c)
{
    for(std::vector<FilterCondition*>::iterator itr = m_conditions.begin(); itr != m_conditions.end(); ++itr)
    {
        if(*itr == c)
        {
            delete *itr;
            m_conditions.erase(itr);
            return;
        }
    }
}

void ConditionFilter::save(DataFileParser *file)
{
    DataFilter::save(file);

    file->writeBlockIdentifier("conditionFilter");
    file->writeVal((quint32)m_conditions.size());

    for(quint32 i = 0; i < m_conditions.size(); ++i)
        m_conditions[i]->save(file);
}

void ConditionFilter::load(DataFileParser *file)
{
    DataFilter::load(file);

    if(file->seekToNextBlock("conditionFilter", "dataFilter"))
    {
        quint32 count = file->readVal<quint32>();
        for(quint32 i = 0; i < count; ++i)
        {
            if(!file->seekToNextBlock("filterCondition", "dataFilter"))
                break;

            FilterCondition *c = FilterCondition::createCondition(file->readVal<quint8>());
            if(c)
            {
                c->load(file);
                m_conditions.push_back(c);
            }
        }
    }
}

EmptyFilter::EmptyFilter(quint32 id, QString name, QObject *parent) :
    DataFilter(FILTER_EMPTY, id, name, parent)
{
}

FilterCondition *FilterCondition::createCondition(quint8 type)
{
    switch(type)
    {
        case COND_DEV:
            return new DevFilterCondition(0);
        case COND_CMD:
            return new CmdFilterCondition(0);
        case COND_BYTE:
            return new ByteFilterCondition(0, 0);
        case COND_SCRIPT:
            return new ScriptFilterCondition(0);
        default:
            return NULL;
    }
}

void FilterCondition::save(DataFileParser *file)
{
    file->writeBlockIdentifier("filterCondition");
    file->writeVal(m_type);
}

void FilterCondition::load(DataFileParser* /*file*/)
{

}

bool DevFilterCondition::isOkay(analyzer_data *data)
{
    quint8 id;
    return data->getDeviceId(id) && id == m_dev;
}

QString DevFilterCondition::getDesc() const
{
    return QObject::tr("Device == 0x%1").arg(m_dev, 2, 16, QChar('0'));
}

void DevFilterCondition::save(DataFileParser *file)
{
    FilterCondition::save(file);

    file->writeBlockIdentifier("devCondition");
    file->writeVal(m_dev);
}

void DevFilterCondition::load(DataFileParser *file)
{
    FilterCondition::load(file);

    if(file->seekToNextBlock("devCondition", "filterCondition"))
        m_dev = file->readVal<qint16>();
}

bool CmdFilterCondition::isOkay(analyzer_data *data)
{
    quint8 cmd;
    return data->getCmd(cmd) && cmd == m_cmd;
}

QString CmdFilterCondition::getDesc() const
{
    return QObject::tr("Command == 0x%1").arg(m_cmd, 2, 16, QChar('0'));
}

void CmdFilterCondition::save(DataFileParser *file)
{
    FilterCondition::save(file);

    file->writeBlockIdentifier("cmdCondition");
    file->writeVal(m_cmd);
}

void CmdFilterCondition::load(DataFileParser *file)
{
    FilterCondition::load(file);

    if(file->seekToNextBlock("cmdCondition", "filterCondition"))
        m_cmd = file->readVal<qint16>();
}

bool ByteFilterCondition::isOkay(analyzer_data *data)
{
    try {
        if(m_pos < (quint32)data->getData().length())
            return data->getUInt8(m_pos) == m_byte;
    }
    catch(const char*) {
    }
    return false;
}

QString ByteFilterCondition::getDesc() const
{
    return QObject::tr("Byte at idx %1 == 0x%2").arg(m_pos).arg(m_byte, 2, 16, QChar('0'));
}

void ByteFilterCondition::save(DataFileParser *file)
{
    FilterCondition::save(file);

    file->writeBlockIdentifier("byteCondition");
    file->writeVal(m_byte);
    file->writeVal(m_pos);
}

void ByteFilterCondition::load(DataFileParser *file)
{
    FilterCondition::load(file);

    if(file->seekToNextBlock("byteCondition", "filterCondition"))
    {
        m_byte = file->readVal<quint8>();
        m_pos = file->readVal<quint32>();
    }
}

ScriptFilterCondition::ScriptFilterCondition(int engine) : FilterCondition(COND_SCRIPT)
{
    m_lang = engine;
    m_pyFunc = NULL;
    m_pyGlobals = NULL;
    m_script = "# Return True if okay, False to filter out\n"
               "def dataPass(data, dev, cmd):\n"
               "    return False\n";
}

void ScriptFilterCondition::setScript(const QString &script)
{
    m_error.clear();
    m_script = script;
    m_pyFunc = NULL;

    Py_XDECREF(m_pyGlobals);
    m_pyGlobals = NULL;

    if(!Py_IsInitialized())
        Py_Initialize();

    // Create a fresh namespace dict for this script
    PyObject *builtins = PyEval_GetBuiltins();
    m_pyGlobals = PyDict_New();
    PyDict_SetItemString(m_pyGlobals, "__builtins__", builtins);

    QByteArray scriptUtf8 = script.toUtf8();
    PyObject *result = PyRun_String(scriptUtf8.constData(), Py_file_input, m_pyGlobals, m_pyGlobals);
    if(!result)
    {
        PyObject *ptype, *pvalue, *ptraceback;
        PyErr_Fetch(&ptype, &pvalue, &ptraceback);
        PyErr_NormalizeException(&ptype, &pvalue, &ptraceback);
        if(pvalue)
        {
            PyObject *str = PyObject_Str(pvalue);
            if(str)
            {
                m_error = QString::fromUtf8(PyUnicode_AsUTF8(str));
                Py_DECREF(str);
            }
        }
        Py_XDECREF(ptype);
        Py_XDECREF(pvalue);
        Py_XDECREF(ptraceback);
        Py_XDECREF(m_pyGlobals);
        m_pyGlobals = NULL;
        return;
    }
    Py_DECREF(result);

    m_pyFunc = PyDict_GetItemString(m_pyGlobals, "dataPass");
    if(!m_pyFunc || !PyCallable_Check(m_pyFunc))
    {
        m_error = QObject::tr("Could not find dataPass function!");
        m_pyFunc = NULL;
        return;
    }

    // Test call with empty args to catch syntax errors early
    PyObject *emptyList = PyList_New(0);
    PyObject *testResult = PyObject_CallFunction(m_pyFunc, "Oii", emptyList, -1, -1);
    Py_DECREF(emptyList);
    if(!testResult)
    {
        PyErr_Clear(); // ignore runtime errors on test call
    }
    else
    {
        Py_DECREF(testResult);
    }
}

bool ScriptFilterCondition::isOkay(analyzer_data *data)
{
    if(!m_pyFunc || !m_pyGlobals)
        return false;

    const QByteArray& pkt_data = data->getData();

    // Build a Python list of byte values
    PyObject *pyData = PyList_New(pkt_data.size());
    for(qint32 i = 0; i < pkt_data.size(); ++i)
        PyList_SET_ITEM(pyData, i, PyLong_FromLong((quint8)pkt_data[i]));

    quint8 devId = 0, cmd = 0;
    int dev = data->getDeviceId(devId) ? (int)devId : -1;
    int cmdVal = data->getCmd(cmd) ? (int)cmd : -1;

    PyObject *val = PyObject_CallFunction(m_pyFunc, "Oii", pyData, dev, cmdVal);
    Py_DECREF(pyData);

    if(!val)
    {
        PyErr_Clear();
        return false;
    }

    bool ok = PyObject_IsTrue(val) == 1;
    Py_DECREF(val);
    return ok;
}

QString ScriptFilterCondition::getDesc() const
{
    return QObject::tr("Script");
}

void ScriptFilterCondition::save(DataFileParser *file)
{
    FilterCondition::save(file);

    file->writeBlockIdentifier("scriptCondition");
    file->writeVal(m_lang);
    file->writeString(m_script);
}

void ScriptFilterCondition::load(DataFileParser *file)
{
    FilterCondition::load(file);

    if(file->seekToNextBlock("scriptCondition", "filterCondition"))
    {
        m_lang = file->readVal<int>();
        setScript(file->readString());
    }
}
