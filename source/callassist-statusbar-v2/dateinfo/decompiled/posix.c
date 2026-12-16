//
//  posix —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x2b4f0  _posix_spawn ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _posix_spawn(pid_t *param_1,char *param_2,posix_spawn_file_actions_t *param_3,
                posix_spawnattr_t *param_4,char **__argv,char **__envp)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b4f8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__posix_spawn_00050508)((int)param_1);
  return iVar1;
}

/* ---- 0x2b4fc  _posix_spawn_file_actions_addclose ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _posix_spawn_file_actions_addclose(posix_spawn_file_actions_t *param_1,int param_2)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b504. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__posix_spawn_file_actions_addclose_00050510)((int)param_1,param_2);
  return iVar1;
}

/* ---- 0x2b508  _posix_spawn_file_actions_adddup2 ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _posix_spawn_file_actions_adddup2(posix_spawn_file_actions_t *param_1,int param_2,int param_3)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b510. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__posix_spawn_file_actions_adddup2_00050518)((int)param_1,param_2,param_3);
  return iVar1;
}

/* ---- 0x2b514  _posix_spawn_file_actions_destroy ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _posix_spawn_file_actions_destroy(posix_spawn_file_actions_t *param_1)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b51c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__posix_spawn_file_actions_destroy_00050520)((int)param_1);
  return iVar1;
}

/* ---- 0x2b520  _posix_spawn_file_actions_init ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _posix_spawn_file_actions_init(posix_spawn_file_actions_t *param_1)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b528. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__posix_spawn_file_actions_init_00050528)((int)param_1);
  return iVar1;
}
