/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#include <Python.h>

#include "formuladialog.h"
#include "../misc/utils.h"

FormulaDialog::FormulaDialog(QString formula, QWidget *parent) :
    QDialog(parent), ui(new Ui::FormulaDialog)
{
    ui->setupUi(this);

    formula.replace("%1", "%n");

    ui->formula->setText(formula);
    ui->formula->setDefaultValue(formula);
}

FormulaDialog::~FormulaDialog()
{
    delete ui;
}

QString FormulaDialog::getFormula() const
{
    return ui->formula->text();
}

void FormulaDialog::accept()
{
    QString exp = ui->formula->text();
    exp.replace("%1", "%%1");
    exp.replace("%n", "%1");

    // Validate the formula using Python 3 by evaluating it with a test value of 10
    QString testExp = exp.arg(10);

    if(!Py_IsInitialized())
        Py_Initialize();

    PyObject *mainModule = PyImport_AddModule("__main__");
    PyObject *globals = PyModule_GetDict(mainModule);

    QByteArray testUtf8 = testExp.toUtf8();
    PyObject *result = PyRun_String(testUtf8.constData(), Py_eval_input, globals, globals);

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

        Utils::showErrorBox(tr("There is an error in the formula, following exception was thrown:\n\n%1")
                            .arg(errMsg));
        return;
    }
    Py_DECREF(result);

    QDialog::accept();
}
