//
//  DIHolidayPeriod —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x24d98  -_DIHolidayPeriod_name_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPeriod::__DIHolidayPeriod_name_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 8);
}

/* ---- 0x24da0  -_DIHolidayPeriod_setName:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPeriod::__DIHolidayPeriod_setName__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x24da8  -_DIHolidayPeriod_start_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPeriod::__DIHolidayPeriod_start_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x24db0  -_DIHolidayPeriod_setStart:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPeriod::__DIHolidayPeriod_setStart__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x10,param_3);
  return;
}

/* ---- 0x24dbc  -_DIHolidayPeriod_end_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPeriod::__DIHolidayPeriod_end_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x24dc4  -_DIHolidayPeriod_setEnd:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPeriod::__DIHolidayPeriod_setEnd__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x18,param_3);
  return;
}

/* ---- 0x24dd0  -_DIHolidayPeriod_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayPeriod::__DIHolidayPeriod__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x18,0);
  _objc_storeStrong(param_1 + 0x10,0);
  _objc_storeStrong(param_1 + 8,0);
  return;
}
