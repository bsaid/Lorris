/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
#include <QtQml/QJSEngine>
#else
#include <QScriptEngine>
#endif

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

#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
    QJSEngine eng;
    QJSValue res = eng.evaluate(exp.arg(10));
    if(res.isError())
    {
        Utils::showErrorBox(tr("There is an error in the formula, following exception was thrown:\n\n%1")
                            .arg(res.toString()));
        return;
    }
#else
    QScriptEngine eng;
    eng.evaluate(exp.arg(10));
    if(eng.hasUncaughtException())
    {
        Utils::showErrorBox(tr("There is an error in the formula, following exception was thrown:\n\n%1")
                            .arg(eng.uncaughtException().toString()));
        return;
    }
#endif
    QDialog::accept();
}
