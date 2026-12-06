## How it works

The controller streams a 48-tick, 128×64 monochrome animation into SSD1306 display RAM. It computes eight vertical pixels per byte, starting with the top pixel in bit zero. The pixel generator is the 960-byte asset version implemented as fixed logic. Clock the project at 8 MHz. The register transfer logic uses a 1 µs enable, a nominal 333 kHz SCL during contiguous bits, and an 80 ms frame period. The master samples ACK and supports clock stretching. A NACK restarts panel initialization and the animation at the next frame slot.

## How to test

Select the project and supply an 8 MHz clock. Assert rst_n low, then release it. The panel reset output stays low for about 1 ms after release. The first I²C transaction starts at 80 ms and the first pixel frame at 160 ms.

## External hardware

Use a 128×64 SSD1306 module with an internal charge pump and 7-bit I²C address 0x3c. Connect uio[0] to SDA and uio[1] to SCL, with external pull-ups to the appropriate I/O voltage. Connect uo[0] to the active-low panel reset if exposed. Use a common ground.
