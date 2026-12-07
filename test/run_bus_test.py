"""Run the pin-level SSD1306 regression using Icarus Verilog and the 960 B reference."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

def reference_pages(asset):
    base = list(asset[:4])
    counts = asset[4:8]
    ticks = asset[8:152]
    cursor = 152
    banks = []
    for group, count in enumerate(counts):
        height = (22, 10)[group % 2]
        bank = []
        for _ in range(count):
            rows = [int.from_bytes(asset[p:p+4], 'big')
                    for p in range(cursor, cursor + 4*height, 4)]
            cursor += 4*height
            bank.append(rows)
        banks.append(bank)
    assert cursor == len(asset) == 960
    for j in range(48):
        slots, bird, cat = ticks[3*j:3*j+3]
        frame = bytearray(1024)
        for a, delta in enumerate((bird, cat)):
            ox = 64*a + 2*(base[2*a]+(delta >> 4)-8)
            oy = 2*(base[2*a+1]+(delta & 15)-8)
            for half in range(2):
                group = 2*a+half
                rows = banks[group][(slots >> (2*group)) & 3]
                for row, mask in enumerate(rows):
                    for col in range(32):
                        if mask & (1 << (31-col)):
                            for sy in range(2):
                                y = oy + 2*(row+22*half) + sy
                                for sx in range(2):
                                    x = ox + 2*col + sx
                                    assert 0 <= x < 128 and 0 <= y < 64
                                    frame[128*(y//8)+x] |= 1 << (y%8)
        yield from frame

def main():
    test = ROOT/'test'
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)
        (path/'golden.hex').write_text(''.join(f'{n:02x}\n' for n in reference_pages((test/'costume.bin').read_bytes())))
        commands = 'ae d5 80 a8 3f d3 00 40 8d 14 20 00 a1 c8 da 12 81 7f d9 f1 db 40 a4 a6 21 00 7f 22 00 07 af'
        (path/'init.hex').write_text(commands.replace(' ','\n')+'\n')
        subprocess.run(['iverilog','-g2012','-DDUET_RTL_SIM','-s','bus_test','-o','sim.vvp',str(test/'bus_test.v'),
                        *map(str,sorted((ROOT/'src').glob('*.v')))],cwd=tmp,check=True)
        subprocess.run(['vvp','sim.vvp'],cwd=tmp,check=True)

if __name__=='__main__':
    main()
