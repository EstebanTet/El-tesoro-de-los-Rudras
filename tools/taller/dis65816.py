"""Desensambla un trozo de una ROM sin cabecera.

    python3 dis65816.py juego.sfc <desde> <hasta> <A: 8 o 16> <X/Y: 8 o 16> [lorom]

Desde y hasta, en hexadecimal: dirección de la consola ($C02DFA en HiROM, $808000 en LoROM).
"""
import sys
if len(sys.argv)<6:sys.exit(__doc__)
lo='lorom' in sys.argv[6:]
def place(t):
    a=int(t.strip('$'),16)
    return (a>>16&0x7f)<<15|a&0x7fff if lo else a&0x3fffff
def shown(o):return 0x808000|(o>>15)<<16|o&0x7fff if lo else 0xC00000+o
d=open(sys.argv[1],'rb').read();s=place(sys.argv[2]);e=place(sys.argv[3])
m,x=1 if sys.argv[4]=='8' else 0,1 if sys.argv[5]=='8' else 0
N={}
g="ORA AND EOR ADC STA LDA CMP SBC".split()
for i,n in enumerate(g):
    b=i<<5
    for o,md in((1,'(dp,X)'),(3,'sr'),(5,'dp'),(7,'[dp]'),(9,'#m'),(0xd,'abs'),(0xf,'long'),(0x11,'(dp),Y'),(0x12,'(dp)'),(0x13,'(sr),Y'),(0x15,'dp,X'),(0x17,'[dp],Y'),(0x19,'abs,Y'),(0x1d,'abs,X'),(0x1f,'long,X')):N[b+o]=(n,md)
N[0x89]=('BIT','#m')
for i,n in enumerate("ASL ROL LSR ROR".split()):
    b=i<<5
    for o,md in((6,'dp'),(0xa,''),(0xe,'abs'),(0x16,'dp,X'),(0x1e,'abs,X')):N[b+o]=(n,md)
for t in """00 BRK #8|02 COP #8|04 TSB dp|0c TSB abs|14 TRB dp|1c TRB abs|10 BPL r|30 BMI r|50 BVC r|70 BVS r|90 BCC r|b0 BCS r|d0 BNE r|f0 BEQ r|80 BRA r|82 BRL rl|20 JSR abs|22 JSL long|4c JMP abs|5c JML long|6c JMP (abs)|7c JMP (abs,X)|fc JSR (abs,X)|dc JML [abs]|24 BIT dp|2c BIT abs|34 BIT dp,X|3c BIT abs,X|84 STY dp|8c STY abs|94 STY dp,X|86 STX dp|8e STX abs|96 STX dp,Y|64 STZ dp|74 STZ dp,X|9c STZ abs|9e STZ abs,X|a0 LDY #x|a4 LDY dp|ac LDY abs|b4 LDY dp,X|bc LDY abs,X|a2 LDX #x|a6 LDX dp|ae LDX abs|b6 LDX dp,Y|be LDX abs,Y|c0 CPY #x|c4 CPY dp|cc CPY abs|e0 CPX #x|e4 CPX dp|ec CPX abs|c6 DEC dp|ce DEC abs|d6 DEC dp,X|de DEC abs,X|e6 INC dp|ee INC abs|f6 INC dp,X|fe INC abs,X|c2 REP #8|e2 SEP #8|f4 PEA abs|d4 PEI dp|62 PER rl|44 MVP mv|54 MVN mv""".split('|'):
    p=t.split();N[int(p[0],16)]=(p[1],p[2])
q="08 PHP 0b PHD 18 CLC 1a INC 1b TCS 28 PLP 2b PLD 38 SEC 3a DEC 3b TSC 40 RTI 48 PHA 4b PHK 58 CLI 5a PHY 5b TCD 60 RTS 68 PLA 6b RTL 78 SEI 7a PLY 7b TDC 88 DEY 8a TXA 8b PHB 98 TYA 9a TXS 9b TXY a8 TAY aa TAX ab PLB b8 CLV ba TSX bb TYX c8 INY ca DEX cb WAI d8 CLD da PHX db STP e8 INX ea NOP eb XBA f8 SED fa PLX fb XCE".split()
for k in range(0,len(q),2):N[int(q[k],16)]=(q[k+1],'')
N[0x42]=('WDM','#8')
while s<min(e,len(d)):
    o=d[s];n,md=N[o]
    if md=='':L=1
    elif md=='#m':L=2 if m else 3
    elif md=='#x':L=2 if x else 3
    elif md.startswith('abs') or md in('(abs)','(abs,X)','[abs]','rl','mv'):L=3
    elif md.startswith('long'):L=4
    else:L=2
    v=int.from_bytes(d[s+1:s+L],'little')
    if md=='r':v=(shown(s)+2+(v^128)-128)&0xffff
    if md=='rl':v=(shown(s)+3+v)&0xffff
    if n=='REP':m&=~(v>>5&1);x&=~(v>>4&1)
    if n=='SEP':m|=v>>5&1;x|=v>>4&1
    print('%06x %-12s %s %s'%(shown(s),d[s:s+L].hex(),n,('$%0*x '%(2*(L-1),v)+md) if L>1 else ''));s+=L
