#!/bin/sh
# measure-all.sh <out folder> <label>: three timing runs for each style and screen. About 12 minutes; leave the Mac alone.
set -eu
for run in 1 2 3; do for screen in 0 1; do for style in solid glass; do
  "$(dirname "$0")/harness.sh" measure "$1" "$2-$style-screen$screen-$run" "$style" "$screen"
done; done; done
