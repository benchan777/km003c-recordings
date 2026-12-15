# Run with Python and Unicorn, passing the signed Contents/MacOS directory.
import sys,struct
from pathlib import Path
from unicorn import *
from unicorn.arm64_const import *
from unicorn.x86_const import *
for csv in (False,True):
 data=(Path(sys.argv[1])/('offline-log-csv' if csv else 'offline-log')).read_bytes()
 for n in range(2):
  cpu,_,offset,size,_=struct.unpack_from('>5I',data,8+n*20)
  arm=cpu==0x100000c
  for charge,energy in [(398440,4745834),(398974,4745834),(398974,4752193)]:
   u=Uc(UC_ARCH_ARM64,UC_MODE_ARM) if arm else Uc(UC_ARCH_X86,UC_MODE_64)
   u.mem_map(0,0x400000)
   u.mem_write(0,data[offset:offset+size])
   samples,meta,out,stack=0x300000,0x310000,0x320000,0x330000
   u.mem_write(samples,struct.pack('<iiii',11900000,1920000,charge,energy))
   info=bytearray(72)
   struct.pack_into('<dd',info,32,398974*.0036,4752193*.0036)
   u.mem_write(meta,bytes(info))
   if arm:
    regs={UC_ARM64_REG_X9:1,UC_ARM64_REG_X8:meta,UC_ARM64_REG_X21:1,UC_ARM64_REG_X20:samples,UC_ARM64_REG_X19:out,UC_ARM64_REG_X29:stack}
    start,end,err=0x6b820,0x6b8b4,[0x6b8b8,0x6b8d8]
   else:
    regs={UC_X86_REG_RAX:1,UC_X86_REG_RSI:meta,UC_X86_REG_R12:1,UC_X86_REG_R14:samples,UC_X86_REG_RBX:out,UC_X86_REG_RBP:stack,UC_X86_REG_EFLAGS:2}
    start,end,err=0x7e7d4,0x7e8a4,[0x7e8a9,0x7e8f2]
   for r,v in regs.items(): u.reg_write(r,v)
   def stop(u,pc,size,_):
    if pc in err: u.emu_stop()
   u.hook_add(UC_HOOK_CODE,stop)
   u.emu_start(start,end,count=150)
   pc=u.reg_read(UC_ARM64_REG_PC if arm else UC_X86_REG_RIP)
   if csv or (charge,energy)==(398974,4752193):
    assert pc==end and u.mem_read(out,96)==struct.pack('<QQQ',1,samples,1)+info,hex(pc)
   else: assert pc in err,hex(pc)
   print(arm,csv,charge,energy,hex(pc))
