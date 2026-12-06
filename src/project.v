`default_nettype none
module tt_um_nightheron_oled_duet (
    input wire [7:0] ui_in, output wire [7:0] uo_out,
    input wire [7:0] uio_in, output wire [7:0] uio_out,
    output wire [7:0] uio_oe, input wire ena, input wire clk, input wire rst_n
);
    reg [1:0] bus_meta, bus_in;
    always @(posedge clk) begin
        bus_meta <= uio_in[1:0];
        bus_in <= bus_meta;
    end

    reg sda_low, scl_low, panel_reset_n;
    assign uio_out = 8'b0;
    assign uio_oe = {6'b0, scl_low, sda_low} & {8{rst_n && ena}};
    assign uo_out = {7'b0, panel_reset_n && rst_n && ena};
    wire _unused = &{1'b0, ui_in, uio_in[7:2]};

    // At 8 MHz each enable is 1 us. 80,000 enables give a 12.5 Hz frame clock.
    reg [2:0] prescaler;
    wire advance = &prescaler;
    reg [16:0] frame_time;
    wire frame_due = frame_time == 17'd79999;
    reg [5:0] tick;
    reg [9:0] address;
    reg [2:0] row_bit;
    wire pixel;
    duet_pixel picture(.tick(tick), .x(address[6:0]), .y({address[9:7],row_bit}), .pixel(pixel));

    function [7:0] init_byte(input [4:0] index);
        begin
            case (index)
                0: init_byte=8'hae; // display off
                1: init_byte=8'hd5;  2: init_byte=8'h80;
                3: init_byte=8'ha8;  4: init_byte=8'h3f;
                5: init_byte=8'hd3;  6: init_byte=8'h00;
                7: init_byte=8'h40;
                8: init_byte=8'h8d;  9: init_byte=8'h14; // charge pump
                10: init_byte=8'h20; 11: init_byte=8'h00; // horizontal addressing
                12: init_byte=8'ha1; 13: init_byte=8'hc8;
                14: init_byte=8'hda; 15: init_byte=8'h12;
                16: init_byte=8'h81; 17: init_byte=8'h7f;
                18: init_byte=8'hd9; 19: init_byte=8'hf1;
                20: init_byte=8'hdb; 21: init_byte=8'h40;
                22: init_byte=8'ha4; 23: init_byte=8'ha6;
                24: init_byte=8'h21; 25: init_byte=8'h00; 26: init_byte=8'h7f;
                27: init_byte=8'h22; 28: init_byte=8'h00; 29: init_byte=8'h07;
                default: init_byte=8'haf;
            endcase
        end
    endfunction

    localparam [3:0] WAIT_FRAME=0, START=1, START_LOW=2, SETUP=3,
        RELEASE_CLOCK=4, SAMPLE_HIGH=5, DISPATCH=6, PACK=7,
        STOP_LOW=8, STOP_RISE=9, STOP_RELEASE=10;
    localparam [1:0] ADDR=0, CONTROL=1, COMMAND=2, DATA=3;
    reg [3:0] state, bit_no;
    reg [1:0] role;
    reg [7:0] shift;
    reg [4:0] cmd_index;
    reg configured;

    always @(posedge clk) begin
        if (!rst_n || !ena) begin
            prescaler <= 0; frame_time <= 0; state <= WAIT_FRAME;
            panel_reset_n <= 0; configured <= 0; tick <= 0;
            sda_low <= 0; scl_low <= 0; bit_no <= 0; role <= ADDR;
            address <= 0; row_bit <= 0; shift <= 0; cmd_index <= 0;
        end else begin
            prescaler <= prescaler + 1'b1;
            if (advance) begin
                frame_time <= frame_due ? 17'd0 : frame_time + 1'b1;
                if (frame_time == 17'd1023) panel_reset_n <= 1;
                case (state)
                    WAIT_FRAME: if (frame_due) state <= START;
                    START: if (&bus_in) begin
                        sda_low <= 1; state <= START_LOW;
                    end
                    START_LOW: begin
                        scl_low <= 1; shift <= 8'h78; role <= ADDR;
                        bit_no <= 0; cmd_index <= 0; address <= 0; state <= SETUP;
                    end
                    SETUP: begin
                        sda_low <= bit_no != 8 && !shift[7];
                        state <= RELEASE_CLOCK;
                    end
                    RELEASE_CLOCK: begin scl_low <= 0; state <= SAMPLE_HIGH; end
                    SAMPLE_HIGH: if (bus_in[1]) begin
                        scl_low <= 1;
                        if (bit_no == 8) begin
                            bit_no <= 0;
                            if (bus_in[0]) begin
                                // A partial transfer leaves the panel address unknown.
                                // Reinitialize the address window on the next frame slot.
                                configured <= 0; tick <= 0; state <= STOP_LOW;
                            end else state <= DISPATCH;
                        end else begin
                            shift <= {shift[6:0],1'b0};
                            bit_no <= bit_no + 1'b1; state <= SETUP;
                        end
                    end
                    DISPATCH: case (role)
                        ADDR: begin
                            shift <= configured ? 8'h40 : 8'h00;
                            role <= CONTROL; state <= SETUP;
                        end
                        CONTROL: if (configured) begin
                            role <= DATA; row_bit <= 0; state <= PACK;
                        end else begin
                            role <= COMMAND; shift <= init_byte(0); state <= SETUP;
                        end
                        COMMAND: if (cmd_index == 30) begin
                            configured <= 1; state <= STOP_LOW;
                        end else begin
                            cmd_index <= cmd_index + 1'b1;
                            shift <= init_byte(cmd_index + 1'b1); state <= SETUP;
                        end
                        DATA: if (&address) begin
                            tick <= tick == 47 ? 6'd0 : tick+1'b1;
                            state <= STOP_LOW;
                        end else begin
                            address <= address+1'b1; row_bit <= 0; state <= PACK;
                        end
                    endcase
                    PACK: begin
                        shift <= {pixel,shift[7:1]};
                        row_bit <= row_bit+1'b1;
                        if (&row_bit) state <= SETUP;
                    end
                    STOP_LOW: begin sda_low <= 1; state <= STOP_RISE; end
                    STOP_RISE: begin scl_low <= 0; state <= STOP_RELEASE; end
                    STOP_RELEASE: if (bus_in[1]) begin sda_low <= 0; state <= WAIT_FRAME; end
                    default: begin state <= WAIT_FRAME; sda_low <= 0; scl_low <= 0; configured <= 0; end
                endcase
            end
        end
    end
endmodule
`default_nettype wire
