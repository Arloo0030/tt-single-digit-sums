# Night Heron OLED Duet on GF26f

This experimental branch routes the complete SSD1306 controller and its 48-frame animation in a 1x2 tile at 8 MHz. The Verilog and pin-level regression come from [the original OLED design](https://github.com/Night-Heron-code/ttgf-oled-duet/tree/d9efda02274928666c81e81de052aed511ba57f8). Placement uses the GF26f 1x2 template without the original single-tile artwork or region constraints.

See [the pinout](info.yaml) and [display setup](docs/info.md). Run `python3 test/run_bus_test.py` with Icarus Verilog on PATH to check the I²C bytes for all frames, loopback to frame zero, clock stretching, and recovery after NACK.
