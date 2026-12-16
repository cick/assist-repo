//
//  host —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x2b2bc  _host_page_size ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

kern_return_t _host_page_size(host_t host,vm_size_t *out_page_size)

{
  kern_return_t kVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2c4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  kVar1 = (*(code *)PTR__host_page_size_00050368)(host);
  return kVar1;
}

/* ---- 0x2b2c8  _host_processor_info ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

kern_return_t
_host_processor_info
          (host_t host,processor_flavor_t flavor,natural_t *out_processor_count,
          processor_info_array_t *out_processor_info,mach_msg_type_number_t *out_processor_infoCnt)

{
  kern_return_t kVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2d0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  kVar1 = (*(code *)PTR__host_processor_info_00050370)(host,flavor);
  return kVar1;
}

/* ---- 0x2b2d4  _host_statistics64 ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

kern_return_t
_host_statistics64(host_t host_priv,host_flavor_t flavor,host_info64_t host_info64_out,
                  mach_msg_type_number_t *host_info64_outCnt)

{
  kern_return_t kVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2dc. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  kVar1 = (*(code *)PTR__host_statistics64_00050378)(host_priv,flavor);
  return kVar1;
}
