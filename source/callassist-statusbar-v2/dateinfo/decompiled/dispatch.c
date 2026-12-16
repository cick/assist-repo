//
//  dispatch —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x2b19c  _dispatch_after ---- */
void _dispatch_after(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b1a4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_after_000502a0)();
  return;
}

/* ---- 0x2b1a8  _dispatch_async ---- */
void _dispatch_async(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b1b0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_async_000502a8)();
  return;
}

/* ---- 0x2b1b4  _dispatch_get_global_queue ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

dispatch_queue_t _dispatch_get_global_queue(dispatch_queue_priority_t priority,ulong flags)

{
  dispatch_queue_t pdVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b1bc. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pdVar1 = (dispatch_queue_t)(*(code *)PTR__dispatch_get_global_queue_000502b0)();
  return pdVar1;
}

/* ---- 0x2b1c0  _dispatch_once ---- */
void _dispatch_once(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b1c8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_once_000502b8)();
  return;
}

/* ---- 0x2b1cc  _dispatch_once_f ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _dispatch_once_f(dispatch_once_t *predicate,void *context,dispatch_function_t function)

{
                    /* WARNING: Could not recover jumptable at 0x0002b1d4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_once_f_000502c0)();
  return;
}

/* ---- 0x2b1d8  _dispatch_queue_create ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

dispatch_queue_t _dispatch_queue_create(char *label,dispatch_queue_attr_t attr)

{
  dispatch_queue_t pdVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b1e0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pdVar1 = (dispatch_queue_t)(*(code *)PTR__dispatch_queue_create_000502c8)();
  return pdVar1;
}

/* ---- 0x2b1e4  _dispatch_resume ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _dispatch_resume(dispatch_object_t object)

{
                    /* WARNING: Could not recover jumptable at 0x0002b1ec. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_resume_000502d0)();
  return;
}

/* ---- 0x2b1f0  _dispatch_source_cancel ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _dispatch_source_cancel(dispatch_source_t source)

{
                    /* WARNING: Could not recover jumptable at 0x0002b1f8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_source_cancel_000502d8)();
  return;
}

/* ---- 0x2b1fc  _dispatch_source_create ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

dispatch_source_t
_dispatch_source_create
          (dispatch_source_type_t type,uintptr_t handle,ulong mask,dispatch_queue_t queue)

{
  dispatch_source_t pdVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b204. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pdVar1 = (dispatch_source_t)(*(code *)PTR__dispatch_source_create_000502e0)();
  return pdVar1;
}

/* ---- 0x2b208  _dispatch_source_set_event_handler ---- */
void _dispatch_source_set_event_handler(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b210. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_source_set_event_handler_000502e8)();
  return;
}

/* ---- 0x2b214  _dispatch_source_set_timer ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _dispatch_source_set_timer
               (dispatch_source_t source,dispatch_time_t start,uint64_t interval,uint64_t leeway)

{
                    /* WARNING: Could not recover jumptable at 0x0002b21c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dispatch_source_set_timer_000502f0)();
  return;
}

/* ---- 0x2b220  _dispatch_time ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

dispatch_time_t _dispatch_time(dispatch_time_t when,int64_t delta)

{
  dispatch_time_t dVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b228. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  dVar1 = (*(code *)PTR__dispatch_time_000502f8)();
  return dVar1;
}
