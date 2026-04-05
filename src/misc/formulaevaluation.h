/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#ifndef FORMULAEVALUATION_H
#define FORMULAEVALUATION_H

#include <QObject>

#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
// Forward declare to avoid needing QtQml framework header
class QJSEngine;
class QJSValue;
#else
class QScriptEngine;
#endif

class FormulaEvaluation : public QObject
{
    Q_OBJECT

Q_SIGNALS:
    void setError(bool error, QString text = QString());

public:
    FormulaEvaluation(QObject *parent = NULL);

    QVariant evaluate(const QString& val);
    bool isActive() const { return m_script_eng != NULL; }

public slots:
    void setFormula(const QString& formula);
    QString getFormula();
    void showFormulaDialog();

private:
#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
    QJSEngine *m_script_eng;
#else
    QScriptEngine *m_script_eng;
#endif
    QString m_formula;
    bool m_error;
};
#endif // FORMULAEVALUATION_H
