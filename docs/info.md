## How it works

An original heron and a kitten with a bow beside its ear dance together. The controller streams a 48-tick, 128×64 monochrome animation into SSD1306 display RAM. It computes eight vertical pixels per byte, starting with the top pixel in bit zero. The pixel generator is the 960-byte asset version implemented as fixed logic. Clock the project at 8 MHz. The register transfer logic uses a 1 µs enable, a nominal 333 kHz SCL during contiguous bits, and an 80 ms frame period. The master samples ACK and supports clock stretching. A NACK restarts panel initialization and the animation at the next frame slot.

## How to test

The GF26f 1×2 version adds an upstream I²C target at 7-bit address 0x42.
The MCU can select any printable ASCII character (0x20–0x7E), a decoded
animation frame (0–47), or the 960-byte source asset. The independent
downstream master addresses the OLED at 0x3C. Register reads can continue
during playback, including when the OLED is disconnected.

To read the letter A, send bytes `10 00 41 00 00 00 00` to 0x42 and
issue STOP. Write `11`, issue a repeated START, read five column bytes,
then NACK and STOP. Bit zero is the top pixel. To select frame 17 at offset
zero, send `10 02 00 00 11 00 00` and STOP. Read 1,024 bytes through port
0x11 in one or several transactions. To start autonomous playback at frame
zero, write `20 01 00 00 00` and STOP while STATUS bit 0 is clear.
The [register protocol](gf26f-1x2-i2c.md) covers status polling, short writes,
direct display windows, packet acknowledgment and recovery.

Select the project and supply an 8 MHz clock. Assert rst_n low, then release it. The panel reset output stays low for about 1 ms after release. The first I²C transaction starts at 80 ms and the first pixel frame at 160 ms.

## External hardware

Use a 128×64 SSD1306 module with an internal charge pump and 7-bit I²C address 0x3c. Connect uio[0] to SDA and uio[1] to SCL, with external pull-ups to the appropriate I/O voltage. Connect uo[0] to the active-low panel reset if exposed. Use a common ground.

Connect MCU SDA and SCL to uio[2] and uio[3] respectively. Provide separate
pull-ups on the MCU bus. Use a 100 or 400 kHz MCU clock on SCL. The ASIC
samples upstream SCL and drives upstream SDA open-drain. The two buses have
independent addresses and pull-ups.

## Physical integration

Upstream port 0x02 is a two-byte diagnostic read. Byte 0 bit 7 reports OLED
isolation, bit 6 is the sticky downstream NACK, bits 5:4 latch the phase of
the last NACK (address, control, command, data), and bits 3:2 sample downstream
SCL and SDA. Byte 1 bits 5:4 show the current phase and bits 3:0 the OLED state
(0 idle, 1–2 start, 3 data setup, 4 clock release, 5 sample/clock stretch,
6 byte dispatch, 7 pixel pack, 8–10 stop). Each byte samples live state
independently. Write 20 04 to clear the sticky indication.

Write 20 05 01 followed by STOP to isolate the display, including during a
stalled transfer. Its bus pins release, RES# asserts, and display sequencing
resets while MCU resource reads remain available. Write 20 05 00 to restart
panel initialization and playback at frame zero. This is digital isolation
on the existing supply grid. The macro has one supply domain.

The GF26f macro is 346.640 × 325.360 µm with origin at the lower left.
Use the LEF generated with the matching GDS. The pin and supply shapes use
the GF26f 1×2 template. The Metal4 obstruction from (297,17) to (329,53) µm
protects the artwork and its 1 µm routing guard. The drawing itself uses
electrically isolated Metal4 with no vias or ports. Viewed from above with
the LEF origin at lower left, the original night heron faces right.
See the [floorplan and mask preview](gf26f-dual-floorplan.md) for placement
of the upstream controller, both ROMs, frame decoder and OLED interface.
