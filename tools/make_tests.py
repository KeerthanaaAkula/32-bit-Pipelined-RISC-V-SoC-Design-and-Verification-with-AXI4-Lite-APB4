#!/usr/bin/env python3
"""Generate deterministic RV32I programs and expected traces using a sequential ISA model."""
from pathlib import Path
import random, json
ROOT=Path(__file__).resolve().parents[1]
MASK=0xffffffff
def u32(n): return n&MASK
def sx(n,b): return n-(1<<b) if n&(1<<(b-1)) else n
def signed(n): return sx(n&MASK,32)
def r(rd,a,b,f=0,f7=0): return (f7<<25)|(b<<20)|(a<<15)|(f<<12)|(rd<<7)|0x33
def i(rd,a,imm,f=0,op=0x13): return ((imm&4095)<<20)|(a<<15)|(f<<12)|(rd<<7)|op
def s(a,b,imm,f=2):
    n=imm&4095
    return ((n>>5)<<25)|(b<<20)|(a<<15)|(f<<12)|((n&31)<<7)|0x23
def b(a,c,imm,f):
    n=imm&8191
    return ((n>>12)<<31)|(((n>>5)&63)<<25)|(c<<20)|(a<<15)|(f<<12)|(((n>>1)&15)<<8)|(((n>>11)&1)<<7)|0x63
def u(rd,imm,op=0x37): return (imm&0xfffff000)|(rd<<7)|op
def j(rd,imm):
    n=imm&0x1fffff
    return ((n>>20)<<31)|(((n>>1)&1023)<<21)|(((n>>11)&1)<<20)|(((n>>12)&255)<<12)|(rd<<7)|0x6f
NOP=i(0,0,0)
EBREAK=0x00100073
def interpret(p):
    regs=[0]*32; mem={}; mmio={0x40000000:0,0x40000004:0,0x40000008:0x52563332}
    pc=0; trace=[]; stores=[]; seen=set()
    for _ in range(10000):
        cur=pc
        ins=p[pc//4] if pc%4==0 and 0<=pc//4<len(p) else 0
        op=ins&127; rd=(ins>>7)&31; f=(ins>>12)&7; a=regs[(ins>>15)&31]; c=regs[(ins>>20)&31]; f7=ins>>25
        imm=sx(ins>>20,12); npc=u32(pc+4); we=False; value=0; fault=None; kind='?'
        if op in (0x33,0x13):
            we=True; operand=c if op==0x33 else u32(imm)
            if op==0x33 and f7 not in (0,32): fault=1
            if op==0x33 and f7==32 and f not in (0,5):fault=1
            if op==0x13 and f in (1,5) and f7 not in ((0,) if f==1 else (0,32)):fault=1
            if f==0:
                sub=op==0x33 and f7==32; value=a-operand if sub else a+operand; kind='SUB' if sub else ('ADD' if op==0x33 else 'ADDI')
            elif f==1: value=a<<(operand&31);kind='SLL' if op==0x33 else 'SLLI'
            elif f==2: value=int(signed(a)<signed(operand));kind='SLT' if op==0x33 else 'SLTI'
            elif f==3: value=int(a<operand);kind='SLTU' if op==0x33 else 'SLTIU'
            elif f==4: value=a^operand;kind='XOR' if op==0x33 else 'XORI'
            elif f==5:
                ar=f7==32; value=(signed(a) if ar else a)>>(operand&31)
                kind=('SRA' if ar else 'SRL')+('I' if op==0x13 else '')
            elif f==6:value=a|operand;kind='OR' if op==0x33 else 'ORI'
            elif f==7:value=a&operand;kind='AND' if op==0x33 else 'ANDI'
        elif op in (0x37,0x17):
            we=True; value=(ins&0xfffff000)+(pc if op==0x17 else 0);kind='AUIPC' if op==0x17 else 'LUI'
        elif op==0x6f:
            ju=sx(((ins>>31)<<20)|(((ins>>12)&255)<<12)|(((ins>>20)&1)<<11)|(((ins>>21)&1023)<<1),21)
            we=True;value=pc+4;npc=u32(pc+ju);kind='JAL'
            if npc%4:fault=2
        elif op==0x67:
            we=True;value=pc+4;npc=u32(a+imm)&~1;kind='JALR'
            if f!=0:fault=1
            elif npc%4:fault=2
        elif op==0x63:
            bi=sx(((ins>>31)<<12)|(((ins>>7)&1)<<11)|(((ins>>25)&63)<<5)|(((ins>>8)&15)<<1),13)
            tests={0:('BEQ',a==c),1:('BNE',a!=c),4:('BLT',signed(a)<signed(c)),5:('BGE',signed(a)>=signed(c)),6:('BLTU',a<c),7:('BGEU',a>=c)}
            if f not in tests:fault=1
            else:
                kind,taken=tests[f];seen.add(kind+('_taken' if taken else '_not_taken'))
                if taken:
                    npc=u32(pc+bi)
                    if npc%4:fault=2
        elif op in (0x03,0x23):
            load=op==3
            if not load:imm=sx((f7<<5)|rd,12)
            kinds={0:'LB',1:'LH',2:'LW',4:'LBU',5:'LHU'} if load else {0:'SB',1:'SH',2:'SW'}
            if f not in kinds:fault=1
            else:
                kind=kinds[f]; width=1<<(f&3);addr=u32(a+imm);aligned=addr&~3
                if addr%width:fault=3
                elif not (0<=addr and addr+width<=1024) and aligned not in mmio:fault=4
                elif not load and aligned==0x40000008:fault=4
                else:
                    shift=(addr&3)*8; mask=(1<<(width*8))-1
                    if load:
                        if aligned in mmio: raw=(mmio[aligned]>>shift)&mask
                        else:
                            assert all(addr+k in mem for k in range(width)),('uninitialized data',pc,addr)
                            raw=sum(mem[addr+k]<<(8*k) for k in range(width))
                        value=raw if (f&4) or width==4 else sx(raw,width*8);we=True
                    else:
                        stores.append((addr,u32(c<<shift),((1<<width)-1)<<(addr&3)))
                        if aligned in mmio:mmio[aligned]=u32((mmio[aligned]&~(mask<<shift))|((c&mask)<<shift))
                        else:
                            for k in range(width):mem[addr+k]=(c>>(k*8))&255
        elif op==0x0f and f==0:kind='FENCE'
        elif ins==EBREAK:fault=0
        elif ins==0x73:fault=5
        else:fault=1
        if fault is not None:
            return trace,stores,{'fault':fault,'fault_pc':cur,'gpio':mmio[0x40000000],'retired':len(trace),'stores':len(stores),'operations':sorted(seen)}
        seen.add(kind)
        we=we and rd!=0;value=u32(value)
        if we:regs[rd]=value
        trace.append((cur,ins,int(we),rd,value if we else 0))
        pc=npc
    raise RuntimeError('reference timeout')

def directed():
    p=[i(5,0,5),i(6,0,3),r(7,5,6),r(8,7,5,0,32),r(9,7,8),i(0,9,99),i(10,0,-1),
       i(11,0,-2048),u(12,0x80000000),r(13,12,10,2),r(14,12,10,3),r(15,11,6,1),
       r(16,12,6,5),r(17,12,6,5,32),r(18,8,10,4),r(19,8,10,6),r(20,8,10,7),
       i(21,10,1,2),i(22,0,-1,3),i(23,8,-1,4),i(24,8,16,6),i(25,10,7,7),
       i(26,6,3,1),i(27,12,4,5),i(28,12,0x404,5),u(29,0x1000,0x17),
       u(1,0x89abc000),i(1,1,-273),s(0,1,0),i(2,0,0,2,3),r(3,2,2),s(0,3,4),
       i(4,0,4,2,3),s(0,4,8), # load to store
       i(6,0,0,0,3),i(6,0,0,4,3),i(7,0,2,1,3),i(8,0,2,5,3),
       s(0,10,1,0),s(0,11,2,1),i(9,0,0,2,3),i(0,0,0,2,3)]
    # Both directions for every branch kind. At taken branch, skip a WRONG-path store.
    # x10=-1; x0=0. Signed and unsigned comparisons differ.
    for f,(taken_a,taken_b,not_a,not_b) in {0:(0,0,10,0),1:(10,0,0,0),4:(10,0,0,10),5:(0,10,10,0),6:(0,10,10,0),7:(10,0,0,10)}.items():
        p += [b(taken_a,taken_b,8,f),s(0,10,0),b(not_a,not_b,8,f),i(30,30,1)]
    # backward loop, jump/link, odd JALR address must have bit 0 cleared
    p += [i(6,0,4),i(6,6,-1),b(6,0,-4,1),j(31,8),s(0,10,0),
          u(20,0,0x17),i(20,20,13),i(21,20,0,0,0x67),s(0,10,0)]
    # JALR above targets AUIPC + 12 (wrong path store!) -> use +17 for +16.
    p[-3]=i(20,20,17)
    # MMIO: multiple dependent stores/loads, byte strobes, waits, readonly ID.
    p += [u(12,0x40000000),i(13,0,42),s(12,13,0),i(14,12,0,2,3),r(15,14,13),
          i(16,0,0x56),s(12,16,1,0),i(17,12,0,2,3),s(12,17,4),i(18,12,4,2,3),
          i(19,12,8,2,3),r(20,19,18),s(12,20,4),i(21,12,4,2,3),i(22,0,3),
          i(23,12,4,2,3),r(24,22,23), # WB forwarding over wait + load-use
          i(25,0,7),i(26,12,4,2,3),r(27,25,25), # independent EX parked behind MMIO
          0x0000000f,s(12,13,0),EBREAK]
    return p
def random_program(seed):
    rng=random.Random(seed)
    def randreg():return rng.randrange(1,29)
    p=[i(x,0,rng.randrange(-2048,2048)) for x in range(1,29)]+[u(29,0x40000000)]
    p += [s(0,0,off) for off in range(0,64,4)]
    for _ in range(180):
        a,b_,rd=randreg(),randreg(),randreg()
        k=rng.randrange(8)
        if k==0:
            f=rng.randrange(8);p.append(r(rd,a,b_,f,32 if f in (0,5) and rng.randrange(2) else 0))
        elif k==1:
            f=rng.randrange(8);imm=rng.randrange(-2048,2048)
            if f in (1,5):imm=rng.randrange(32)+(0x400 if f==5 and rng.randrange(2) else 0)
            p.append(i(rd,a,imm,f))
        elif k==2:
            f=rng.randrange(3);off=rng.randrange(64//(1<<f))*(1<<f)
            p.extend([s(0,b_,off,f),i(rd,0,off,f,3),r(randreg(),rd,a)])
        elif k==3:
            f=rng.choice([0,1,2,4,5]);off=rng.randrange(64//(1<<(f&3)))*(1<<(f&3))
            p.extend([i(rd,0,off,f,3),r(randreg(),rd,b_)])
        elif k==4:
            p.extend([b(a,b_,8,rng.choice([0,1,4,5,6,7])),i(rd,rd,1)])
        elif k==5:
            p.extend([s(29,b_,4),i(rd,29,4,2,3),r(randreg(),rd,a)])
        elif k==6:p.extend([u(rd,rng.getrandbits(32)),r(rd,rd,a)])
        else:p.extend([i(rd,a,4),i(rd,rd,-4)])
    return p+[s(29,1,0),EBREAK]
def main():
    cases={'directed':directed(),**{f'random_{s}':random_program(s) for s in range(100,110)},
           'illegal':[0xffffffff,s(0,0,0),EBREAK],'misaligned_load':[i(1,0,1,2,3),EBREAK],
           'misaligned_store':[s(0,0,1,1),EBREAK],
           'misaligned_jump':[j(1,2),EBREAK],
           'misaligned_branch':[b(0,0,2,0),EBREAK],
           'unmapped_load':[u(1,0x50000000),i(2,1,0,2,3),EBREAK],
           'apb_error':[u(1,0x40000000),s(1,0,12),EBREAK],
           'readonly':[u(1,0x40000000),s(1,0,8),EBREAK],
           'apb_read_error':[u(1,0x40000000),i(0,1,12,2,3),EBREAK],
           'ecall':[0x73,EBREAK],
           'unsupported_mul':[r(3,1,2,0,1),EBREAK],
           'reserved_shift':[i(1,0,0x800,1),EBREAK],
           'misaligned_jalr':[i(2,0,3),i(1,2,0,0,0x67),s(0,2,0),EBREAK],
           'not_taken_misaligned_branch':[b(0,0,2,1),EBREAK],
           'wrong_path_fault':[j(1,12),0x73,s(0,1,0),EBREAK],
           'precise_mmio_fault':[u(1,0x40000000),i(2,0,42),s(1,2,0),
                                 i(3,1,12,2,3),s(1,0,0),EBREAK],
           'load_from_byte_lanes':[u(1,0x80fe8000),i(1,1,0x17f),s(0,1,0),
                                   *[i(2+n,0,n,0,3) for n in range(4)],
                                   *[i(6+n,0,n,4,3) for n in range(4)],
                                   i(10,0,0,1,3),i(11,0,2,1,3),
                                   i(12,0,0,5,3),i(13,0,2,5,3),EBREAK],
           'register_hazards':[i(5,0,1),i(5,5,2),r(6,5,5),s(0,6,0),
                               i(5,0,0,2,3),i(7,5,1),i(0,7,31),r(8,0,7),EBREAK]}
    manifest={}
    for name,program in cases.items():
        assert len(program)<=1024,(name,len(program))
        trace,stores,result=interpret(program)
        path=ROOT/'programs'/name;path.mkdir(parents=True,exist_ok=True)
        (path/'program.hex').write_text(''.join(f'{word:08x}\n' for word in program))
        (path/'trace.txt').write_text(''.join(f'{pc:08x} {ins:08x} {we:d} {rd:02x} {data:08x}\n' for pc,ins,we,rd,data in trace))
        (path/'stores.txt').write_text(''.join(f'{addr:08x} {data:08x} {mask:x}\n' for addr,data,mask in stores))
        (path/'expected.txt').write_text(f"{result['fault']:x} {result['fault_pc']:08x} {result['gpio']:08x} {result['retired']} {result['stores']}\n")
        manifest[name]={**result,'program_words':len(program)}
    # Short standalone FPGA demonstration, LED result eight after APB roundtrip.
    demo=[i(5,0,5),i(6,0,3),r(7,5,6),u(8,0x40000000),s(8,7,4),i(9,8,4,2,3),s(8,9,0),EBREAK]
    (ROOT/'programs/demo.hex').write_text(''.join(f'{word:08x}\n' for word in demo))
    print(f'Generated {len(cases)} programs; operations: {len(set().union(*(set(m["operations"]) for m in manifest.values())))}')
    (ROOT/'programs/manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
if __name__=='__main__':main()
