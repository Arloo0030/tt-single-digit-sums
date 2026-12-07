// A byte captures the bus only in the low clock phase following an ACK.
// Address, write strobe and data all originate in rising-edge registers.
module byte_store(input clk, write_byte, input [7:0] data, output [7:0] value);
    wire enable_word = !clk && write_byte;
`ifdef DUET_RTL_SIM
    reg [7:0] held;
    always @(enable_word or data) if(enable_word) held = data;
    assign value=held;
`else
    genvar bit_index;
    generate for(bit_index=0; bit_index<8; bit_index=bit_index+1) begin: storage
        gf180mcu_fd_sc_mcu7t5v0__latq_1 cell_latch(.D(data[bit_index]),.E(enable_word),.Q(value[bit_index]));
    end endgenerate
`endif
endmodule
