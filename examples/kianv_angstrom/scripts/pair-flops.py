"""Give standalone Gowin flip-flops a local LUT that nextpnr can pair."""

import json
import sys
from pathlib import Path


def pair_flops(source, destination):
    design = json.loads(source.read_text())
    top = design['modules']['tangnano1k_kianv_top']
    cells = top['cells']
    lut_outputs = {
        cell['connections']['F'][0]
        for cell in cells.values()
        if cell['type'] in ('LUT1', 'LUT2', 'LUT3', 'LUT4')
    }
    next_bit = 1 + max(
        bit
        for cell in cells.values()
        for bits in cell['connections'].values()
        for bit in bits
        if isinstance(bit, int)
    )

    for name, cell in list(cells.items()):
        if not cell['type'].startswith('DFF'):
            continue
        old_bit = cell['connections']['D'][0]
        if old_bit in lut_outputs:
            lut_outputs.remove(old_bit)
            continue
        lut_name = f'{name}_local_lut'
        cells[lut_name] = {
            'hide_name': 0,
            'type': 'LUT1',
            'parameters': {'INIT': '10'},
            'attributes': {},
            'port_directions': {'I0': 'input', 'F': 'output'},
            'connections': {'I0': [old_bit], 'F': [next_bit]},
        }
        top['netnames'][lut_name] = {'hide_name': 0, 'bits': [next_bit], 'attributes': {}}
        cell['connections']['D'] = [next_bit]
        next_bit += 1

    destination.write_text(json.dumps(design))


if __name__ == '__main__':
    pair_flops(Path(sys.argv[1]), Path(sys.argv[2]))
