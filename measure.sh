#!/bin/bash
# Measures how much CPU and memory Refrain uses for two minutes, and writes it to performance.txt.
# Start it, then lock the Mac with music playing. It changes nothing.
cd "$(dirname "$0")"
PERCH="$(ps -axco pid,command | awk '$2 == "Refrain" { print $1; exit }')"
if [ -z "$PERCH" ]; then echo "Refrain isn't running. Open it first."; exit 1; fi
SCREEN="$(ps -axco pid,command | awk '$2 == "WindowServer" { print $1; exit }')"
{
    date
    sysctl -n machdep.cpu.brand_string hw.ncpu
    echo "Refrain is $PERCH, the part of macOS that draws the screen is $SCREEN"
} > performance.txt
echo "Measuring for two minutes. Lock the Mac now (Control-Command-Q) and play a song."
for PART in 1 2 3 4 5 6 7 8 9 10 11 12; do
    sleep 5
    LOCKED="$(ioreg -n Root -d1 -a 2> /dev/null | grep -A1 CGSSessionScreenIsLocked | grep -c true)"
    echo "sample $PART locked=$LOCKED" >> performance.txt
    # The first answer of "top" is always empty, so the second one counts.
    top -l 2 -s 4 -pid "$PERCH" -pid "${SCREEN:-$PERCH}" -stats pid,command,cpu,mem,threads 2> /dev/null | tail -n 2 >> performance.txt
done
echo "Done. The numbers are in performance.txt."
