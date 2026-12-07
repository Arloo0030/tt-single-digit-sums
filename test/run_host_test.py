from pathlib import Path
import tempfile,subprocess,sys
from run_bus_test import reference_pages,ROOT
test=ROOT/'test'
font=bytes.fromhex((test/'ascii5x7.hex').read_text())
raw=(test/'costume.bin').read_bytes()
frames=bytes(reference_pages(raw))
def wr(*bs):
    return 'start_bus;'+''.join(f'wr(8\'h{x:02x});' for x in (0x84,*bs))+'stop_bus;'
def select(kind,id,frame,offset):
    return wr(16,kind,id,0,frame,offset&255,offset>>8)
program=wr(32,2)+wr(32,3,10,14,2,2)+'#4000000;'+wr(33,*font[165:170])+'#500000;'+wr(32,1,0,0,0)
program+="""
start_bus;wr('h84);wr(0);start_bus;wr('h85);
rd(1,1);rd(1,7);rd(1,1);rd(1,32);rd(1,95);rd(0,0);stop_bus;
for(j=0;j<95;j=j+1) begin sel(0,j+32,0,0);reader;for(i=0;i<5;i=i+1)rd(i!=4,font[j*5+i]);stop_bus;end
sel(3,0,0,0);reader;for(i=0;i<960;i=i+1)rd(i!=959,raw[i]);stop_bus;
for(f=0;f<48;f=f+1) begin sel(2,0,f,0);
 for(j=0;j<8;j=j+1) begin reader;for(i=0;i<128;i=i+1)rd(i!=127,golden[f*1024+j*128+i]);stop_bus;end
end
reader;rd(0,0);stop_bus;sel(2,0,17,276);reader;rd(0,golden[17*1024+276]);stop_bus;
if(!panel_pass)$fatal(1,"no panel packet");
start_bus;wr('h84);wr('h20);wr(5);wr(1);stop_bus;
if(oe[1:0]!==0 || uo[0]!==0)$fatal(1,"isolation clamp");
start_bus;wr('h84);wr(2);start_bus;wr('h85);rd(1,'hcc);rd(0,0);stop_bus;
start_bus;wr('h84);wr('h20);wr(4);stop_bus;
start_bus;wr('h84);wr(2);start_bus;wr('h85);rd(1,'h8c);rd(0,0);stop_bus;
sel(0,65,0,0);reader;rd(0,font[165]);stop_bus;
start_bus;wr('h84);wr('h20);wr(5);wr(0);stop_bus;
#1100000;if(uo[0]!==1)$fatal(1,"panel failed to wake");
$display("PASS host: 475 font bytes, 960 raw bytes, 49152 frame bytes, EOF, seek and direct OLED");$finish;"""
prefix=(test/'bus_test.v').read_text().split('    integer frame,idx;')[0]
prefix=prefix.replace("6'b0,scl,sda","4'd0,hscl,hsda,scl,sda").replace('    tt_um_', '    reg hscl=1,release_sda=1;wire hsda=release_sda && !oe[2];\n    tt_um_')
tb=prefix+"""
reg [7:0] font[0:474],raw[0:959];integer i,j,f,k;reg panel_pass=0;
task start_bus;begin release_sda=1;#1250;hscl=1;#1250;release_sda=0;#1250;hscl=0;end endtask
task stop_bus;begin release_sda=0;#1250;hscl=1;#1250;release_sda=1;#1250;end endtask
task wr(input [7:0] b);integer n;begin
 for(n=7;n>=0;n=n-1)begin release_sda=b[n];#1250;hscl=1;#1250;hscl=0;end
 release_sda=1;#1250;hscl=1;#625;if(hsda!==0)$fatal(1,"NACK %h",b);#625;hscl=0;
end endtask
task rd(input more,input [7:0] expected);integer n;reg [7:0] b;begin
 release_sda=1;for(n=7;n>=0;n=n-1)begin #1250;hscl=1;#625;b[n]=hsda;#625;hscl=0;end
 release_sda=!more;#1250;hscl=1;#1250;hscl=0;release_sda=1;
 if(b!==expected)$fatal(1,"got %h expected %h i %d j %d f %d time %t",b,expected,i,j,f,$time);
end endtask
task reader;begin start_bus;wr('h84);wr(17);start_bus;wr('h85);end endtask
task sel(input [7:0] typ,id,frame,input [15:0] off);begin
 start_bus;wr('h84);wr(16);wr(typ);wr(id);wr(0);wr(frame);wr(off[7:0]);wr(off[15:8]);stop_bus;
end endtask
initial begin
 $readmemh("init.hex",init_cmds);init_cmds[25]=10;init_cmds[26]=14;init_cmds[28]=2;init_cmds[29]=2;
 init_panel;wait_start;read_byte('h78,1,0);read_byte('h40,1,0);
 for(k=0;k<5;k=k+1)read_byte(font[165+k],1,0);wait_stop;
 $readmemh("init.hex",init_cmds);init_panel;
 for(k=0;k<2048;k=k+1)begin
   if(k%1024==0)begin wait_start;read_byte('h78,1,0);read_byte('h40,1,0);end
   read_byte(golden[k],1,0);if(k%1024==1023)wait_stop;
 end
 panel_pass=1;
end
initial begin
 $readmemh("golden.hex",golden);$readmemh("raw.hex",raw);$readmemh("font.hex",font);
 #1000;rst_n=1;
"""+program+' end\ninitial begin #1800000000;$fatal(1,"timeout");end\nendmodule'
with tempfile.TemporaryDirectory() as tmp:
    b=Path(tmp)
    for name,data in [('golden',frames),('font',font),('raw',raw),('init',bytes.fromhex('ae d5 80 a8 3f d3 00 40 8d 14 20 00 a1 c8 da 12 81 7f d9 f1 db 40 a4 a6 21 00 7f 22 00 07 af'))]:
        (b/(name+'.hex')).write_text(''.join(f'{x:02x}\n' for x in data))
    (b/'host.v').write_text(tb)
    subprocess.run(['iverilog','-g2012','-DDUET_RTL_SIM','-s','bus_test','-o','host.vvp','host.v',*map(str,sorted((ROOT/'src').glob('*.v')))],cwd=b,check=True)
    subprocess.run(['vvp','host.vvp'],cwd=b,check=True)
