//
//  vm —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x2b5a4  _vm_deallocate ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

kern_return_t _vm_deallocate(vm_map_t target_task,vm_address_t address,vm_size_t size)

{
  kern_return_t kVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b5ac. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  kVar1 = (*(code *)PTR__vm_deallocate_00050580)(target_task);
  return kVar1;
}
