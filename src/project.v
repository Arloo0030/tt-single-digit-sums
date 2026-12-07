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
    wire host_sda_low;
    wire isolated;
    assign uio_oe = {5'b0, host_sda_low, scl_low && !isolated, sda_low && !isolated} & {8{rst_n && ena}};
    assign uo_out = {7'b0, panel_reset_n && rst_n && ena && !isolated};
    wire _unused = &{1'b0, ui_in, uio_in[7:4]};

    // At 8 MHz each enable is 1 us. 80,000 enables give a 12.5 Hz frame clock.
    reg [2:0] prescaler;
    wire advance = &prescaler;
    reg [16:0] frame_time;
    wire frame_due = frame_time == 17'd79999;
    reg [5:0] tick;
    reg [9:0] address;
    reg [2:0] row_bit;
    wire pixel;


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
    reg configured, playing, waiting_window, waiting_packet, failed;
    reg [3:0] packet_index;
    wire play, pause, window, send_packet;
    wire [4:0] packet_length;
    wire [7:0] packet_byte;
    wire [6:0] x0,x1;
    wire [2:0] p0,p1;
    wire [5:0] resource_frame, first_frame;
    wire [10:0] cursor;
    reg [2:0] resource_row;
    reg [7:0] frame_byte;
    wire select_raw;
    wire refill_frame;
    reg filling;
    wire [7:0] rom_byte;
    reg [7:0] raw_byte;
    wire screen_pixel=advance && state==PACK && playing;
    duet_pixel picture(.tick(screen_pixel ? tick : resource_frame),
        .x(screen_pixel ? address[6:0] : cursor[6:0]),
        .y(screen_pixel ? {address[9:7],row_bit} : {cursor[9:7],resource_row}), .raw_select(select_raw && !screen_pixel), .raw_address(cursor[9:0]),
        .rom_byte(rom_byte),.pixel(pixel));
    always @(posedge clk) begin
        if(!rst_n || !ena) begin resource_row<=0;filling<=0;end
        else if(refill_frame) begin resource_row<=0;filling<=1;end
        else if(!screen_pixel) begin
            raw_byte<=rom_byte;
            if(filling) begin
                frame_byte[resource_row]<=pixel;
                resource_row<=resource_row+1'b1;
                if(&resource_row) filling<=0;
            end
        end
    end
    host_regs host(clk,!rst_n || !ena,uio_in[3],uio_in[2],host_sda_low,
        playing,state!=WAIT_FRAME || waiting_window || waiting_packet,failed,packet_index,packet_byte,
        packet_length,play,pause,window,send_packet,first_frame,x0,x1,p0,p1,resource_frame,cursor,frame_byte,raw_byte,select_raw,refill_frame,
        state,role,bus_in,isolated);
    function [7:0] panel_command(input [4:0] index);
        begin
            panel_command=init_byte(index);
            if(!playing) case(index)
                25: panel_command={1'b0,x0}; 26: panel_command={1'b0,x1};
                28: panel_command={5'b0,p0}; 29: panel_command={5'b0,p1};
                default: panel_command=init_byte(index);
            endcase
        end
    endfunction

    always @(posedge clk) begin
        if (!rst_n || !ena || isolated) begin
            playing<=1;waiting_window<=0;waiting_packet<=0;packet_index<=0;failed<=0;
            prescaler <= 0; frame_time <= 0; state <= WAIT_FRAME;
            panel_reset_n <= 0; configured <= 0; tick <= 0;
            sda_low <= 0; scl_low <= 0; bit_no <= 0; role <= ADDR;
            address <= 0; row_bit <= 0; shift <= 0; cmd_index <= 0;
        end else begin
            failed<=0;
            prescaler <= prescaler + 1'b1;
            if (advance) begin
                frame_time <= frame_due ? 17'd0 : frame_time + 1'b1;
                if (frame_time == 17'd1023) panel_reset_n <= 1;
                case (state)
                    WAIT_FRAME: if ((playing && frame_due) || (panel_reset_n && (waiting_window || waiting_packet))) state <= START;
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
                                configured <= 0; tick <= 0; state <= STOP_LOW; failed<=1;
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
                            role <= DATA; row_bit <= 0;
                            if(playing) state<=PACK;
                            else begin shift<=packet_byte;state<=SETUP;end
                        end else begin
                            role <= COMMAND; shift <= init_byte(0); state <= SETUP;
                        end
                        COMMAND: if (cmd_index == 30) begin
                            configured <= 1; state <= STOP_LOW;
                        end else begin
                            cmd_index <= cmd_index + 1'b1;
                            shift <= panel_command(cmd_index + 1'b1); state <= SETUP;
                        end
                        DATA: if(!playing) begin
                            if({1'b0,packet_index}+5'd1==packet_length) state<=STOP_LOW;
                            else begin packet_index<=packet_index+1'b1;state<=PACK;end
                        end else if (&address) begin
                            tick <= tick == 47 ? 6'd0 : tick+1'b1;
                            state <= STOP_LOW;
                        end else begin
                            address <= address+1'b1; row_bit <= 0; state <= PACK;
                        end
                    endcase
                    PACK: if(!playing) begin shift<=packet_byte;state<=SETUP;end else begin
                        shift <= {pixel,shift[7:1]};
                        row_bit <= row_bit+1'b1;
                        if (&row_bit) state <= SETUP;
                    end
                    STOP_LOW: begin sda_low <= 1; state <= STOP_RISE; end
                    STOP_RISE: begin scl_low <= 0; state <= STOP_RELEASE; end
                    STOP_RELEASE: if (bus_in[1]) begin sda_low <= 0; state <= WAIT_FRAME; waiting_window<=0; waiting_packet<=0; end
                    default: begin state <= WAIT_FRAME; sda_low <= 0; scl_low <= 0; configured <= 0; end
                endcase
            end
            if(play || pause) begin
                playing<=play; configured<=0;state<=WAIT_FRAME;
                if(play) tick<=first_frame;
            end
            if(window) begin configured<=0;waiting_window<=1;end
            if(send_packet) begin waiting_packet<=1;packet_index<=0;end
        end
    end
endmodule
`default_nettype wire
