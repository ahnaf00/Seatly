#!/bin/sh
set -eu
python -m pip install --quiet --user --no-index --find-links=/wheels -r requirements-dev.txt
exec python -m main
