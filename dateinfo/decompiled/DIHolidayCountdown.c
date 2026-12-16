//
//  DIHolidayCountdown —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x24e0c  -_DIHolidayCountdown_name_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayCountdown::__DIHolidayCountdown_name_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 8);
}

/* ---- 0x24e14  -_DIHolidayCountdown_setName:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayCountdown::__DIHolidayCountdown_setName__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x24e1c  -_DIHolidayCountdown_detail_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayCountdown::__DIHolidayCountdown_detail_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x24e24  -_DIHolidayCountdown_setDetail:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayCountdown::__DIHolidayCountdown_setDetail__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x24e2c  -_DIHolidayCountdown_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayCountdown::__DIHolidayCountdown__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x10,0);
  _objc_storeStrong(param_1 + 8,0);
  return;
}
