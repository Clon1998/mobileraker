#!/usr/bin/env python3
"""Turns a sliced G-code into a harmless "dummy print" for the live store screenshots.

Keeps the slicer header (thumbnail, layer count) and the footer (estimates, config) so Moonraker reports the same
metadata, but replaces every command between EXECUTABLE_BLOCK_START/END with dwells (G4) and layer markers. Printing
it heats nothing and moves no axis, Klipper still reports "printing" with growing progress and layers.

The one exception: it extrudes 0.02 mm right at the start, because Klipper only counts print time (print_duration,
and with it every ETA in the app) once filament was extruded. tool/store_live.sh heats the nozzle before starting it;
started cold, Klipper refuses the extrusion and the print ends with an error. (No TEMPERATURE_WAIT: it holds Klipper's
G-code lock, so nothing, not even SDCARD_RESET_FILE, could stop the print while waiting.)

  tool/store_live/make_dummy_print.py SOURCE.gcode OUT.gcode [--minutes 20]
"""
import argparse
import re

ap = argparse.ArgumentParser()
ap.add_argument('source')
ap.add_argument('out')
ap.add_argument('--minutes', type=float, default=20)
args = ap.parse_args()

lines = open(args.source, encoding='utf-8').read().split('\n')
start = next(i for i, l in enumerate(lines) if l.startswith('; EXECUTABLE_BLOCK_START'))
end = next(i for i, l in enumerate(lines) if l.startswith('; EXECUTABLE_BLOCK_END'))
header, footer = lines[: start + 1], lines[end:]

layers = 150
for l in header + footer:
    m = re.match(r'; total layers? (?:number|count)\s*[:=]\s*(\d+)', l)
    if m:
        layers = int(m.group(1))
        break

seconds_per_layer = max(1, round(args.minutes * 60 / layers))
body = ['; Dummy print for store screenshots: no heating, no movement, only dwells.',
        f'SET_PRINT_STATS_INFO TOTAL_LAYER={layers}',
        'M83',
        'G1 E0.02 F60',
        'G1 F6000']  # only sets the speed the app shows (100 mm/s), no move
for layer in range(1, layers + 1):
    body.append(f'SET_PRINT_STATS_INFO CURRENT_LAYER={layer}')
    body.append(f'M73 P{round((layer - 1) * 100 / layers)}')
    body.extend(['G4 P1000'] * seconds_per_layer)
body.append('M73 P100')

for l in body:
    assert l.startswith(('G4 ', 'M73 ', 'SET_PRINT_STATS_INFO ', ';')) or l in (
        'M83', 'G1 E0.02 F60', 'G1 F6000'), l
open(args.out, 'w', encoding='utf-8').write('\n'.join(header + body + footer))
print(f'{args.out}: {layers} layers, {seconds_per_layer}s each, ~{layers * seconds_per_layer / 60:.0f} min')
