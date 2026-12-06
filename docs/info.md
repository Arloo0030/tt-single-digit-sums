## How it works

Each dedicated input selects one number. Driving `ui[0]` high adds 1, driving `ui[1]` high adds 2, and so on through `ui[7]`, which adds 8. Several inputs can be high at once. For example, selecting 2 and 3 displays 5. With all inputs low, the display reads 0.

The combinational logic recognizes the input combinations whose sum fits in one decimal digit and drives the corresponding seven-segment pattern. For sums of 10 or more, all segments are off. Outputs `uo[0]` through `uo[6]` drive segments A through G, respectively, with a high level lighting a segment. Output `uo[7]` holds the decimal point low. The circuit uses no clock or reset, and the bidirectional pins are unused.

## How to test

Select the project and set the eight dedicated inputs using the switches or a GPIO controller. Read the dedicated outputs after the inputs settle. In the table, bit 0 is the least significant bit of each byte. The display updates without a clock pulse.

| Input byte | Selected values | Display | Output byte |
| --- | --- | --- | --- |
| `0x00` | None | 0 | `0x3F` |
| `0x02` | 2 | 2 | `0x5B` |
| `0x03` | 1 + 2 | 3 | `0x4F` |
| `0x06` | 2 + 3 | 5 | `0x6D` |
| `0x80` | 8 | 8 | `0x7F` |
| `0x81` | 1 + 8 | 9 | `0x6F` |
| `0x82` | 2 + 8 | Blank | `0x00` |

## External hardware

The output byte can be read directly. For a visual test, use a common-cathode seven-segment display. Connect segments A through G to their corresponding outputs through individual current-limiting resistors and connect the common cathode to ground.
