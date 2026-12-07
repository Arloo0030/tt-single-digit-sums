module host_regs(input clk, reset, scl, sda, output pull_sda,
    input playing, busy, oled_failed, input [3:0] packet_index,
    output [7:0] packet_byte, output reg [4:0] packet_length,
    output reg play, pause, window, send_packet,
    output reg [5:0] first_frame, output reg [6:0] x0,x1, output reg [2:0] p0,p1,
    output reg [5:0] resource_frame, output reg [10:0] cursor,
    input [7:0] frame_byte, raw, output select_raw, output refill_frame,
    input [3:0] panel_state, input [1:0] phase, panel_lines, output reg isolated);
    wire begin_write, put, consumed, commit, aborted;
    wire [7:0] incoming;
    reg [7:0] read_data, port;
    reg [4:0] count, index;
    reg have_port, valid_selection, raw_resource, frame_resource;
    wire [7:0] args[0:5], packet[0:15];
    genvar word;
    generate
        for(word=0; word<16; word=word+1) begin: packet_store
            byte_store bytes(clk,put && have_port && port==8'h21 && count==word,incoming,packet[word]);
        end
        for(word=0; word<6; word=word+1) begin: argument_store
            byte_store bytes(clk,put && have_port && port!=8'h21 && count==word,incoming,args[word]);
        end
    endgenerate
    reg [8:0] glyph_base;
    reg [10:0] room;
    reg host_error, panel_error;
    reg [1:0] last_nack_phase;
    wire ready = !playing && !busy && room!=0;
    wire accept = !have_port || ((port==8'h21) ?
        (ready && count<16 && {6'd0,count}<room) :
        ((port==8'h10 && count<6) || (port==8'h20 && count<5)));
    i2c_target target(clk,reset,scl,sda,accept,read_data,pull_sda,
        begin_write,put,consumed,commit,aborted,incoming);
    assign packet_byte = packet[packet_index];
    wire [10:0] length = !valid_selection ? 0 : raw_resource ? 960 : frame_resource ? 1024 : 5;
    wire [7:0] glyph;
    ascii_rom font(glyph_base+{6'd0,cursor[2:0]},glyph);
    assign select_raw=raw_resource;
    assign refill_frame=(commit && have_port && port==8'h10 && count==6 && anim_ok && args[0]==2) ||
                        (consumed && port==8'h11 && frame_resource && cursor+11'd1<length);
    always @* begin
        read_data=0;
        case(port)
            0: case(index)
                0:read_data=1; 1:read_data=7; 2:read_data=1;
                3:read_data=32; 4:read_data=95; default:read_data=0;
            endcase
            1: if(index==0) read_data={2'b0,host_error,panel_error,cursor>=length,ready,playing,busy};
            2: case(index)
                0: read_data={isolated,panel_error,last_nack_phase,panel_lines,2'b0};
                1: read_data={2'b0,phase,panel_state};
                default: read_data=0;
            endcase
            8'h11: if(cursor<length) read_data=frame_resource ? frame_byte : raw_resource ? raw : glyph;
            8'h12: if(valid_selection) case(index)
                0:read_data=(raw_resource||frame_resource)?128:5;
                1:read_data=(raw_resource||frame_resource)?64:7;
                2:read_data=(raw_resource||frame_resource)?48:1;
                3:read_data=(raw_resource||frame_resource)?8:0;
                4:read_data=length[7:0]; 5:read_data={5'd0,length[10:8]};
                default:read_data=0;
            endcase
            default:read_data=0;
        endcase
    end
    wire [15:0] offset={args[5],args[4]};
    wire glyph_ok=args[0]==0 && args[2]==0 && args[1]>=32 && args[1]<=126 && args[3]==0 && offset<=5;
    wire anim_ok={args[2],args[1]}==0 && ((args[0]==2 && args[3]<48 && offset<=1024) ||
                                          (args[0]==3 && args[3]==0 && offset<=960));
    // Sum up to eight equal page runs using shifts rather than a general multiplier.
    wire [7:0] width_bytes=args[2]-args[1]+1'b1;
    wire [3:0] pages=args[4][2:0]-args[3][2:0]+4'd1;
    wire [10:0] window_size=width_bytes*pages;
    always @(posedge clk) begin
        play<=0;pause<=0;window<=0;send_packet<=0;
        if(reset) begin
            port<=0; count<=0; index<=0; have_port<=0; room<=0;
            valid_selection<=0;cursor<=0;resource_frame<=0;
            panel_error<=0;host_error<=0;isolated<=0;last_nack_phase<=0;
        end else begin
            if(begin_write) begin have_port<=0;count<=0;end
            if(put) begin
                if(!have_port) begin port<=incoming;have_port<=1;index<=0;end
                else begin
                    count<=count+1'b1;
                end
            end
            if(consumed) begin
                if(index<6) index<=index+1'b1;
                if(port==8'h11 && cursor<length) cursor<=cursor+1'b1;
            end
            if(aborted && have_port && count!=0) host_error<=1;
            if(commit && have_port && count!=0) case(port)
                8'h10: begin
                    valid_selection<=count==6 && (glyph_ok||anim_ok);
                    if(count!=6 || !(glyph_ok||anim_ok)) host_error<=1;
                    cursor<=offset[10:0]; resource_frame<=args[3][5:0];
                    glyph_base<=({2'b0,args[1][6:0]}-9'd32)*9'd5;
                    raw_resource<=args[0]==3;frame_resource<=args[0]==2;
                end
                8'h20: begin
                    if(args[0]==4 && count==1) begin host_error<=0;panel_error<=0;last_nack_phase<=0;end
                    else if(args[0]==5 && count==2 && args[1]<=1) begin isolated<=args[1][0];room<=0;end
                    else if(isolated) host_error<=1;
                    else if(busy) host_error<=1;
                    else if(args[0]==1 && count==4 && {args[2],args[1]}==0 && args[3]<48)
                        begin play<=1;first_frame<=args[3][5:0];room<=0;end
                    else if(args[0]==2 && count==1) begin pause<=1;room<=0;end
                    else if(args[0]==3 && count==5 && !playing && args[1]<=args[2] &&
                            args[2]<128 && args[3]<=args[4] && args[4]<8) begin
                        x0<=args[1][6:0];x1<=args[2][6:0];p0<=args[3][2:0];p1<=args[4][2:0];
                        room<=window_size;window<=1;
                    end else host_error<=1;
                end
                8'h21: if(ready) begin packet_length<=count;room<=room-{6'd0,count};send_packet<=1;end
                default:host_error<=1;
            endcase
            if(oled_failed) begin panel_error<=1;last_nack_phase<=phase;room<=0;end
        end
    end
endmodule
