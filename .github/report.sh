#!/usr/bin/env bash
# Usage: report.sh <title> <command...>  -  runs the command and publishes its output as a check annotation.
title="$1"; shift
"$@" > out.log 2>&1; code=$?
cat out.log
msg=$(grep -vE '^\s*$|^\s*(\+|!|<|>) |Downloading|^Resolving' out.log | tail -n 60 | tail -c 6000)
msg=${msg//'%'/%25}; msg=${msg//$'\r'/}; msg=${msg//$'\n'/%0A}
level=notice; [ $code -ne 0 ] && level=error
echo "::$level title=$title (exit $code)::$msg"
exit $code
