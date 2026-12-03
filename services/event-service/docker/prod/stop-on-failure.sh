#!/bin/sh
set -eu

# A child exit or startup failure makes the container unusable.
printf 'READY\n'
IFS= read -r event
kill -TERM "$PPID"
