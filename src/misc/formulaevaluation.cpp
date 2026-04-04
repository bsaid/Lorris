/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#include <Python.h>
#include "formulaevaluation.h"
#include "../ui/formuladialog.h"

FormulaEvaluation::FormulaEvaluation(QObject *parent) : QObject(parent)
{
    m_formula = "%n";
    m_active = false;
    m_error = false;
}

void FormulaEvaluation::setFormula(const QString &formula)
{
    m_formula = formula.trimmed();

    emit setError(false);
    m_error = false;
    m_active = false;

    if(m_formula == "%n")
    {
        // identity – no engine needed
    }
    else if(!m_formula.contains("%n"))
    {
        emit setError(true, tr("Formula must contain \"%n\" expression!"));
        m_error = true;
    }
    else
    {
        m_formula.replace("%1", "%%1");
        m_formula.replace("%n", "%1");
        m_active = true;
    }
}

QString FormulaEvaluation::getFormula()
{
    QString res = m_formula;
    res.replace("%1", "%n");
    return res;
}

void FormulaEvaluation::showFormulaDialog()
{
    FormulaDialog d(m_formula);

    if(d.exec() == QDialog::Rejected)
        return;

    setFormula(d.getFormula());
}

QVariant FormulaEvaluation::evaluate(const QString& val)
{
    if(!m_active)
        return QVariant();

    // Build the expression string with the value substituted
    QString exp = m_formula.arg(val);

    if(!Py_IsInitialized())
        Py_Initialize();

    // Evaluate the expression using Python's eval()
    PyObject *mainModule = PyImport_AddModule("__main__");
    PyObject *globals = PyModule_GetDict(mainModule);

    QByteArray expUtf8 = exp.toUtf8();
    PyObject *result = PyRun_String(expUtf8.constData(), Py_eval_input, globals, globals);

    if(!result)
    {
        PyObject *ptype, *pvalue, *ptraceback;
        PyErr_Fetch(&ptype, &pvalue, &ptraceback);
        PyErr_NormalizeException(&ptype, &pvalue, &ptraceback);

        QString errMsg;
        if(pvalue)
        {
            PyObject *str = PyObject_Str(pvalue);
            if(str)
            {
                errMsg = QString::fromUtf8(PyUnicode_AsUTF8(str));
                Py_DECREF(str);
            }
        }
        Py_XDECREF(ptype);
        Py_XDECREF(pvalue);
        Py_XDECREF(ptraceback);

        if(!m_error)
        {
            m_error = true;
            emit setError(true, errMsg);
        }
        return QVariant();
    }

    if(m_error)
    {
        m_error = false;
        emit setError(false);
    }

    QVariant ret;
    if(PyFloat_Check(result))
        ret = QVariant(PyFloat_AsDouble(result));
    else if(PyLong_Check(result))
        ret = QVariant((qlonglong)PyLong_AsLongLong(result));
    else if(PyBool_Check(result))
        ret = QVariant(result == Py_True);
    else
    {
        PyObject *str = PyObject_Str(result);
        if(str)
        {
            ret = QVariant(QString::fromUtf8(PyUnicode_AsUTF8(str)));
            Py_DECREF(str);
        }
    }

    Py_DECREF(result);
    return ret;
}
