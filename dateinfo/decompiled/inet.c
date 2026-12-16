//
//  inet —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x2b2ec  _inet_ntop ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

char * _inet_ntop(int param_1,void *param_2,char *param_3,socklen_t param_4)

{
  char *pcVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2f4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pcVar1 = (char *)(*(code *)PTR__inet_ntop_00050388)(param_1,param_2,param_3,param_4);
  return pcVar1;
}
