"""Generate portable constant lookup tables from the two golden assets."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
def gen(name,data,k):
    width=(len(data)-1).bit_length();n=1<<k; groups=(len(data)+n-1)//n
    out=[f'module {name}(input [{width-1}:0] address, output [7:0] value);']
    pats={}
    for bit in range(8):
        terms=[]
        buckets={}
        for group in range(groups):
            mask=sum(((b>>bit)&1)<<i for i,b in enumerate(data[group*n:group*n+n]))
            if mask:buckets.setdefault(mask,[]).append(group)
        for mask,gs in buckets.items():
            if mask not in pats:
                nm=f'pattern_{mask:x}';pats[mask]=nm
                out.append(f"    localparam [{n-1}:0] mask_{mask:x} = {n}'h{mask:x};")
                out.append(f"    wire {nm} = mask_{mask:x}[address[{k-1}:0]];")
            terms.append('('+' | '.join(f"(address[{width-1}:{k}]=={width-k}'d{g})" for g in gs)+') & '+pats[mask])
        out.append(f'    assign value[{bit}] = '+(' | '.join(terms) or "1'b0")+';')
    return '\n'.join(out+['endmodule',''])

for module,k,data in [
    ("ascii_rom",2,bytes.fromhex((root/"test/ascii5x7.hex").read_text())),
    ("costume_rom",3,(root/"test/costume.bin").read_bytes()),
]:
    (root/"src"/(module+".v")).write_text(gen(module,data,k))
