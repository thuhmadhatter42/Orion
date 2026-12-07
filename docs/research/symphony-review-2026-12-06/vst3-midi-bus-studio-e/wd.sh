#!/bin/sh
# kills Ableton Plugin Scanner when idle (<3% cpu) 3 samples in a row; exits after 90 s with no scanner
L="$HOME/Downloads/beatkey temp/wd.log"; low=0; none=0
while [ $none -lt 18 ]; do
  p=$(pgrep -f "Ableton Plugin Scanner" | head -1)
  if [ -z "$p" ]; then none=$((none+1)); low=0; sleep 5; continue; fi
  none=0; c=$(ps -o pcpu= -p $p | awk '{print int($1)}')
  if [ "${c:-0}" -lt 3 ]; then low=$((low+1)); else low=0; fi
  if [ $low -ge 3 ]; then echo "$(date +%T) kill $p cpu=$c" >> "$L"; kill $p; low=0; fi
  sleep 5
done
echo "$(date +%T) wd exit" >> "$L"
