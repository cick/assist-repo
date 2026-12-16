//
//  DIDailyForecast —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x1a744  -_DIDailyForecast_weekday_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIDailyForecast::__DIDailyForecast_weekday_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 8);
}

/* ---- 0x1a74c  -_DIDailyForecast_setWeekday:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIDailyForecast::__DIDailyForecast_setWeekday__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a754  -_DIDailyForecast_lowText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIDailyForecast::__DIDailyForecast_lowText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x1a75c  -_DIDailyForecast_setLowText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIDailyForecast::__DIDailyForecast_setLowText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a764  -_DIDailyForecast_highText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIDailyForecast::__DIDailyForecast_highText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x1a76c  -_DIDailyForecast_setHighText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIDailyForecast::__DIDailyForecast_setHighText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a774  -_DIDailyForecast_lowValue_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIDailyForecast::__DIDailyForecast_lowValue_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + 0x20);
}

/* ---- 0x1a77c  -_DIDailyForecast_setLowValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIDailyForecast::__DIDailyForecast_setLowValue__(ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + 0x20) = param_3;
  return;
}

/* ---- 0x1a784  -_DIDailyForecast_highValue_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIDailyForecast::__DIDailyForecast_highValue_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + 0x28);
}

/* ---- 0x1a78c  -_DIDailyForecast_setHighValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIDailyForecast::__DIDailyForecast_setHighValue__(ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + 0x28) = param_3;
  return;
}

/* ---- 0x1a794  -_DIDailyForecast_icon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIDailyForecast::__DIDailyForecast_icon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x30);
}

/* ---- 0x1a79c  -_DIDailyForecast_setIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIDailyForecast::__DIDailyForecast_setIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x30,param_3);
  return;
}

/* ---- 0x1a7a8  -_DIDailyForecast_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIDailyForecast::__DIDailyForecast__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x30,0);
  _objc_storeStrong(param_1 + 0x18,0);
  _objc_storeStrong(param_1 + 0x10,0);
  _objc_storeStrong(param_1 + 8,0);
  return;
}
