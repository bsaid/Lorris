# Python 3 is always required
unix {
    # Use helper script to extract Python include path (avoids qmake shell quoting issues)
    PY_INCDIR = $$system($$PWD/get_python_inc.sh)
    INCLUDEPATH += $$PY_INCDIR

    # Get linker flags
    PY_LIBS = $$system(python3-config --ldflags --embed 2>/dev/null)
    LIBS += $$PY_LIBS
}
win32 {
    # Update PYTHON_HOME to point to your Python 3 installation
    isEmpty(PYTHON_HOME): PYTHON_HOME = "C:/Python3"
    INCLUDEPATH += "$$PYTHON_HOME/include"
    LIBS += -L"$$PYTHON_HOME/libs" -lpython3
}
