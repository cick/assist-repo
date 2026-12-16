//
//  mach —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x2b310  _mach_host_self ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

mach_port_t _mach_host_self(void)

{
  mach_port_t mVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b318. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  mVar1 = (*(code *)PTR__mach_host_self_000503b8)();
  return mVar1;
}
