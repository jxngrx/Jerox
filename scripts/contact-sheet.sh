#!/bin/sh
# contact-sheet.sh <folder>: joins the pictures in a folder into sheet.png (needs ffmpeg).
cd "$1" && rm -f sheet.png && ffmpeg -loglevel error -y -pattern_type glob -i '*.png' \
  -vf "scale=1000:-1,pad=1004:ih+4:2:2:gray,tile=2x7" -frames:v 1 -update 1 sheet.png
