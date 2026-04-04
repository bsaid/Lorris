TEMPLATE = subdirs
CONFIG += ordered

include(../config.pri)

# Python 3 is always required
CONFIG += python

win32|!system_qwt:SUBDIRS += qwt
macx:SUBDIRS += qextserialport
python:SUBDIRS += pythonqt
qsci_editor:SUBDIRS += qscintilla2
