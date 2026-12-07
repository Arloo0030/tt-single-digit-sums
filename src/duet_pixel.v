module duet_pixel(input [5:0] tick, input [6:0] x, input [5:0] y, input raw_select, input [9:0] raw_address, output [7:0] rom_byte, output pixel);
reg [23:0] step;
always @* begin
  case (tick)
    6'd0: step = 24'h001434;
    6'd1: step = 24'h002434;
    6'd2: step = 24'h012434;
    6'd3: step = 24'h012434;
    6'd4: step = 24'h012434;
    6'd5: step = 24'h052434;
    6'd6: step = 24'h042434;
    6'd7: step = 24'h041434;
    6'd8: step = 24'h040434;
    6'd9: step = 24'h040434;
    6'd10: step = 24'h040434;
    6'd11: step = 24'h001434;
    6'd12: step = 24'h001434;
    6'd13: step = 24'h001434;
    6'd14: step = 24'h002434;
    6'd15: step = 24'h102434;
    6'd16: step = 24'hd02434;
    6'd17: step = 24'h502434;
    6'd18: step = 24'h402434;
    6'd19: step = 24'h402434;
    6'd20: step = 24'h001444;
    6'd21: step = 24'h001444;
    6'd22: step = 24'h001434;
    6'd23: step = 24'h001434;
    6'd24: step = 24'h002434;
    6'd25: step = 24'h002424;
    6'd26: step = 24'h802414;
    6'd27: step = 24'h802404;
    6'd28: step = 24'h802404;
    6'd29: step = 24'h802414;
    6'd30: step = 24'h202414;
    6'd31: step = 24'h002424;
    6'd32: step = 24'h002424;
    6'd33: step = 24'h002424;
    6'd34: step = 24'h002414;
    6'd35: step = 24'h102414;
    6'd36: step = 24'h102414;
    6'd37: step = 24'h102414;
    6'd38: step = 24'h002313;
    6'd39: step = 24'h2a2111;
    6'd40: step = 24'hea1020;
    6'd41: step = 24'hea1121;
    6'd42: step = 24'h001333;
    6'd43: step = 24'h102434;
    6'd44: step = 24'h112434;
    6'd45: step = 24'h112434;
    6'd46: step = 24'h002434;
    6'd47: step = 24'h001434;
    default: step = 24'h001434;
  endcase
end
wire cat = x[6];
wire [3:0] dx = cat ? step[7:4] : step[15:12];
wire [3:0] dy = cat ? step[3:0] : step[11:8];
wire [4:0] local_x = x[5:1] + (cat ? 5'd4 : 5'd0) - dx;
wire [4:0] local_y = y[5:1] + (cat ? 5'd5 : 5'd6) - dy;
wire lower = local_y >= 22;
wire [1:0] pose = cat ? (lower ? step[23:22] : step[21:20]) : (lower ? step[19:18] : step[17:16]);


// Four banks contain bird/cat upper and lower 32-pixel-wide silhouettes.
// All bank and pose offsets below are in four-byte rows.
reg [7:0] base_row;
always @* case ({cat,lower,pose})
    4'd0: base_row=8'd38;
    4'd1: base_row=8'd60;
    4'd2: base_row=8'd82;
    4'd4: base_row=8'd82;
    4'd5: base_row=8'd92;
    4'd6: base_row=8'd102;
    4'd8: base_row=8'd134;
    4'd9: base_row=8'd156;
    4'd10: base_row=8'd178;
    4'd12: base_row=8'd178;
    4'd13: base_row=8'd188;
    4'd14: base_row=8'd198;
    4'd15: base_row=8'd208;

    default: base_row=0;
endcase
wire [7:0] asset_row=base_row+{3'd0,local_y};
wire [9:0] asset_address={asset_row,local_x[4:3]};
costume_rom shared_costume(raw_select ? raw_address : asset_address,rom_byte);
assign pixel=rom_byte[~local_x[2:0]];
endmodule
