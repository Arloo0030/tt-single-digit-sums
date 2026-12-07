// Single-clock, oversampled I2C target. Data changes only during SCL low.
module i2c_target(input clk, reset, scl, sda, input accept_byte,
    input [7:0] read_data, output reg pull_sda,
    output reg begin_write, put, consumed, commit, abort_write,
    output [7:0] incoming);
    reg [2:0] sc, sd;
    always @(posedge clk) begin sc <= {sc[1:0],scl}; sd <= {sd[1:0],sda}; end
    wire rise = sc[1] && !sc[2], fall = !sc[1] && sc[2];
    wire start_bit = sc[1] && sd[2] && !sd[1];
    wire stop_bit = sc[1] && !sd[2] && sd[1];
    localparam IDLE=0, RX=1, ACK_ON=2, ACK_OFF=3, TX=4, TX_RELEASE=5,
               MASTER_ACK=6, NEXT_TX=7;
    reg [2:0] state, count;
    reg [7:0] shift;
    reg address_phase, reading, accepted, writing;
    assign incoming = shift;
    always @(posedge clk) begin
        begin_write<=0; put<=0; consumed<=0; commit<=0; abort_write<=0;
        if(reset || start_bit || stop_bit) begin
            if(!reset && writing) begin commit<=stop_bit; abort_write<=start_bit; end
            state<=(!reset && start_bit) ? RX : IDLE;
            count<=0; pull_sda<=0; address_phase<=1; reading<=0; writing<=0;
        end else case(state)
            RX: if(rise) begin
                shift<={shift[6:0],sd[1]}; count<=count+1'b1;
                if(&count) state<=ACK_ON;
            end
            ACK_ON: if(fall) begin
                accepted<=address_phase ? shift[7:1]==7'h42 : accept_byte;
                pull_sda<=address_phase ? shift[7:1]==7'h42 : accept_byte;
                if(address_phase) begin
                    reading<=shift[0];
                    writing<=shift==8'h84; begin_write<=shift==8'h84;
                end else if(accept_byte) put<=1;
                else begin abort_write<=1; writing<=0; end
                state<=ACK_OFF;
            end
            ACK_OFF: if(fall) begin
                address_phase<=0; pull_sda<=0;
                if(!accepted) state<=IDLE;
                else if(reading) begin shift<=read_data; pull_sda<=!read_data[7]; state<=TX; end
                else state<=RX;
            end
            TX: begin
                if(rise && &count) begin consumed<=1; state<=TX_RELEASE; end
                if(fall) begin count<=count+1'b1; shift<={shift[6:0],1'b0}; pull_sda<=!shift[6]; end
            end
            TX_RELEASE: if(fall) begin pull_sda<=0; count<=0; state<=MASTER_ACK; end
            MASTER_ACK: if(rise) state<=sd[1] ? IDLE : NEXT_TX;
            NEXT_TX: if(fall) begin shift<=read_data; pull_sda<=!read_data[7]; state<=TX; end
            default: pull_sda<=0;
        endcase
    end
endmodule
