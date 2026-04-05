/**********************************************
**    This file is part of Lorris
**    http://tasssadar.github.com/Lorris/
**
**    See README and COPYING
***********************************************/

#ifndef FORMULAEVALUATION_H
#define FORMULAEVALUATION_H

#include <QObject>

class FormulaEvaluation : public QObject
{
    Q_OBJECT

Q_SIGNALS:
    void setError(bool error, QString text = QString());

public:
    FormulaEvaluation(QObject *parent = NULL);

    QVariant evaluate(const QString& val);
    bool isActive() const { return m_active; }

public slots:
    void setFormula(const QString& formula);
    QString getFormula();
    void showFormulaDialog();

private:
    QString m_formula;   // stored with %1 placeholder
    bool m_active;
    bool m_error;
};
#endif // FORMULAEVALUATION_H
