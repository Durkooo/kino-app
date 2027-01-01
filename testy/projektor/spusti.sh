#!/bin/bash
# Všetky skúšky na dve časti za sebou v pozadí; výsledok v vysledok.txt. Použitie: spusti.sh
cd "$(dirname "$0")"; ./vsetko.sh > vysledok.txt 2>&1; echo "KONIEC" >> vysledok.txt
