# Night Heron OLED

GF26f 1×2, 8 MHz. The MCU reads 95 ASCII glyphs, 48 decoded frames or the
960-byte source asset from I²C target 0x42. An independent I²C master plays
the heron and bow-wearing kitten on an SSD1306 at 0x3C. The Metal4 artwork
depicts the original night heron.

* [Datasheet and wiring](docs/info.md)
* [MCU register protocol](docs/gf26f-1x2-i2c.md)
* [Partition plan and macro integration](docs/gf26f-dual-floorplan.md)

The ROM and 5-column glyphs can be regenerated with
`python test/generate_resource_rom.py`. Run `python test/run_host_test.py`
and `python test/run_bus_test.py` with Icarus Verilog on PATH.
