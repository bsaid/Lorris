#!/bin/sh
python3-config --includes 2>/dev/null | sed 's/-I//g' | tr ' ' '\n' | head -1 | tr -d '\n'
