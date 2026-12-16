//
//  DIWeatherSnapshot —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x1a7f0  -_DIWeatherSnapshot_currentTempText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_currentTempText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x1a7f8  -_DIWeatherSnapshot_setCurrentTempText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setCurrentTempText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a800  -_DIWeatherSnapshot_conditionText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_conditionText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x1a808  -_DIWeatherSnapshot_setConditionText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setConditionText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a810  -_DIWeatherSnapshot_highLowText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_highLowText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x20);
}

/* ---- 0x1a818  -_DIWeatherSnapshot_setHighLowText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setHighLowText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a820  -_DIWeatherSnapshot_aqiText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_aqiText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x28);
}

/* ---- 0x1a828  -_DIWeatherSnapshot_setAqiText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setAqiText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a830  -_DIWeatherSnapshot_aqiColor_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_aqiColor_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x30);
}

/* ---- 0x1a838  -_DIWeatherSnapshot_setAqiColor:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setAqiColor__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x30,param_3);
  return;
}

/* ---- 0x1a844  -_DIWeatherSnapshot_conditionIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_conditionIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x38);
}

/* ---- 0x1a84c  -_DIWeatherSnapshot_setConditionIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setConditionIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x38,param_3);
  return;
}

/* ---- 0x1a858  -_DIWeatherSnapshot_hasData_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherSnapshot::__DIWeatherSnapshot_hasData_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 8);
}

/* ---- 0x1a860  -_DIWeatherSnapshot_setHasData:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setHasData__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 8) = (char)param_3;
  return;
}

/* ---- 0x1a868  -_DIWeatherSnapshot_updatedAt_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_updatedAt_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x40);
}

/* ---- 0x1a870  -_DIWeatherSnapshot_setUpdatedAt:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setUpdatedAt__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x40,param_3);
  return;
}

/* ---- 0x1a87c  -_DIWeatherSnapshot_statusText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_statusText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x48);
}

/* ---- 0x1a884  -_DIWeatherSnapshot_setStatusText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setStatusText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a88c  -_DIWeatherSnapshot_dailyForecasts_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_dailyForecasts_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x50);
}

/* ---- 0x1a894  -_DIWeatherSnapshot_setDailyForecasts:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setDailyForecasts__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a89c  -_DIWeatherSnapshot_trendText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherSnapshot::__DIWeatherSnapshot_trendText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x58);
}

/* ---- 0x1a8a4  -_DIWeatherSnapshot_setTrendText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot_setTrendText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a8ac  -_DIWeatherSnapshot_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherSnapshot::__DIWeatherSnapshot__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x58,0);
  _objc_storeStrong(param_1 + 0x50,0);
  _objc_storeStrong(param_1 + 0x48,0);
  _objc_storeStrong(param_1 + 0x40,0);
  _objc_storeStrong(param_1 + 0x38,0);
  _objc_storeStrong(param_1 + 0x30,0);
  _objc_storeStrong(param_1 + 0x28,0);
  _objc_storeStrong(param_1 + 0x20,0);
  _objc_storeStrong(param_1 + 0x18,0);
  _objc_storeStrong(param_1 + 0x10,0);
  return;
}
