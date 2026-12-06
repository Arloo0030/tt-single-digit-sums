`timescale 1ns/1ps
module bus_test;
    reg clk=0, rst_n=0;
    always #62.5 clk=~clk;
    wire [7:0] oe,dout,uo;
    tri1 scl,sda;
    reg ack_low=0, stretch_low=0;
    assign scl=oe[1] ? dout[1] : 1'bz;
    assign scl=stretch_low ? 1'b0 : 1'bz;
    assign sda=oe[0] ? dout[0] : 1'bz;
    assign sda=ack_low ? 1'b0 : 1'bz;
    tt_um_nightheron_oled_duet dut(.ui_in(8'd0),.uo_out(uo),.uio_in({6'b0,scl,sda}),
        .uio_out(dout),.uio_oe(oe),.ena(1'b1),.clk(clk),.rst_n(rst_n));
    reg [7:0] golden[0:49151];
    reg [7:0] init_cmds[0:30];
    task wait_start;
        begin @(negedge sda); while (scl !== 1) @(negedge sda); end
    endtask
    task wait_stop;
        begin @(posedge sda); while (scl !== 1) @(posedge sda); end
    endtask
    task read_byte(input [7:0] expected,input integer ack,input integer stretch);
        integer n; reg [7:0] b;
        begin
            for(n=0;n<8;n=n+1) begin @(posedge scl); b[7-n]=sda; end
            if(b !== expected) $fatal(1,"byte mismatch time=%t expected=%h got=%h",$time,expected,b);
            @(negedge scl); ack_low=ack;
            if(stretch) begin
                stretch_low=1; #7000;
                if(oe[1] !== 0) $fatal(1,"master failed to release SCL");
                stretch_low=0;
            end
            @(posedge scl); @(negedge scl); ack_low=0;
        end
    endtask
    task init_panel;
        integer j;
        begin
            wait_start; read_byte(8'h78,1,0);read_byte(8'h00,1,0);
            for(j=0;j<31;j=j+1) read_byte(init_cmds[j],1,0);
            wait_stop;
        end
    endtask
    integer frame,idx; time prev_start;
    initial begin
        $readmemh("golden.hex",golden);$readmemh("init.hex",init_cmds);
        #500; @(negedge clk);rst_n=1;
        @(posedge uo[0]);
        if($time<1000000) $fatal(1,"panel reset too short");
        init_panel;
        // NACK inside a partially transmitted frame; next transaction must reinitialize.
        wait_start;read_byte(8'h78,1,0);read_byte(8'h40,1,0);
        read_byte(golden[0],1,0);read_byte(golden[1],0,0);wait_stop;
        init_panel;
        for(frame=0;frame<49;frame=frame+1) begin
            wait_start;
            if(frame>0 && $time-prev_start != 80000000) $fatal(1,"frame cadence");
            prev_start=$time;
            read_byte(8'h78,1,0);read_byte(8'h40,1,0);
            for(idx=0;idx<1024;idx=idx+1)
                read_byte(golden[(frame%48)*1024+idx],1,frame==1 && idx==71);
            wait_stop;
        end
        $display("PASS 48 frames plus wrap: 50176 payload bytes, 80 ms cadence, NACK and stretch");$finish;
    end
    initial begin #4500000000; $fatal(1,"timeout"); end
endmodule
