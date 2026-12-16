//
//  DISystemSnapshot —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x176e8  -_DISystemSnapshot_chargingText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_chargingText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x176f0  -_DISystemSnapshot_setChargingText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setChargingText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x176f8  -_DISystemSnapshot_chargingModeText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_chargingModeText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x17700  -_DISystemSnapshot_setChargingModeText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setChargingModeText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17708  -_DISystemSnapshot_chargingActualWattsText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_chargingActualWattsText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x20);
}

/* ---- 0x17710  -_DISystemSnapshot_setChargingActualWattsText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setChargingActualWattsText__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17718  -_DISystemSnapshot_chargingVoltageText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_chargingVoltageText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x28);
}

/* ---- 0x17720  -_DISystemSnapshot_setChargingVoltageText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setChargingVoltageText__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17728  -_DISystemSnapshot_isCharging_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemSnapshot::__DISystemSnapshot_isCharging_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 8);
}

/* ---- 0x17730  -_DISystemSnapshot_setIsCharging:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemSnapshot::__DISystemSnapshot_setIsCharging__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 8) = (char)param_3;
  return;
}

/* ---- 0x17738  -_DISystemSnapshot_isExternalConnected_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemSnapshot::__DISystemSnapshot_isExternalConnected_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 9);
}

/* ---- 0x17740  -_DISystemSnapshot_setIsExternalConnected:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemSnapshot::__DISystemSnapshot_setIsExternalConnected__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 9) = (char)param_3;
  return;
}

/* ---- 0x17748  -_DISystemSnapshot_batteryLevelText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_batteryLevelText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x30);
}

/* ---- 0x17750  -_DISystemSnapshot_setBatteryLevelText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryLevelText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17758  -_DISystemSnapshot_batteryHealthText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_batteryHealthText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x38);
}

/* ---- 0x17760  -_DISystemSnapshot_setBatteryHealthText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryHealthText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17768  -_DISystemSnapshot_batteryTempText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_batteryTempText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x40);
}

/* ---- 0x17770  -_DISystemSnapshot_setBatteryTempText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryTempText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17778  -_DISystemSnapshot_batteryCycleText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_batteryCycleText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x48);
}

/* ---- 0x17780  -_DISystemSnapshot_setBatteryCycleText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryCycleText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17788  -_DISystemSnapshot_batteryCurrentText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_batteryCurrentText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x50);
}

/* ---- 0x17790  -_DISystemSnapshot_setBatteryCurrentText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryCurrentText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17798  -_DISystemSnapshot_batteryRemainText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_batteryRemainText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x58);
}

/* ---- 0x177a0  -_DISystemSnapshot_setBatteryRemainText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryRemainText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x177a8  -_DISystemSnapshot_batteryLevelPercent_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DISystemSnapshot::__DISystemSnapshot_batteryLevelPercent_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x60);
}

/* ---- 0x177b0  -_DISystemSnapshot_setBatteryLevelPercent:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBatteryLevelPercent__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x60) = param_3;
  return;
}

/* ---- 0x177b8  -_DISystemSnapshot_bluetoothDevices_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_bluetoothDevices_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x68);
}

/* ---- 0x177c0  -_DISystemSnapshot_setBluetoothDevices:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setBluetoothDevices__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x177c8  -_DISystemSnapshot_cpuText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_cpuText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x70);
}

/* ---- 0x177d0  -_DISystemSnapshot_setCpuText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setCpuText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x177d8  -_DISystemSnapshot_memoryText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_memoryText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x78);
}

/* ---- 0x177e0  -_DISystemSnapshot_setMemoryText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setMemoryText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x177e8  -_DISystemSnapshot_storageText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_storageText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x80);
}

/* ---- 0x177f0  -_DISystemSnapshot_setStorageText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setStorageText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x177f8  -_DISystemSnapshot_thermalText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_thermalText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x88);
}

/* ---- 0x17800  -_DISystemSnapshot_setThermalText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setThermalText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17808  -_DISystemSnapshot_thermalLevel_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DISystemSnapshot::__DISystemSnapshot_thermalLevel_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x90);
}

/* ---- 0x17810  -_DISystemSnapshot_setThermalLevel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setThermalLevel__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x90) = param_3;
  return;
}

/* ---- 0x17818  -_DISystemSnapshot_networkIPText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_networkIPText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x98);
}

/* ---- 0x17820  -_DISystemSnapshot_setNetworkIPText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setNetworkIPText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17828  -_DISystemSnapshot_hasValidNetworkIP_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemSnapshot::__DISystemSnapshot_hasValidNetworkIP_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 10);
}

/* ---- 0x17830  -_DISystemSnapshot_setHasValidNetworkIP:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemSnapshot::__DISystemSnapshot_setHasValidNetworkIP__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 10) = (char)param_3;
  return;
}

/* ---- 0x17838  -_DISystemSnapshot_stepsText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_stepsText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0xa0);
}

/* ---- 0x17840  -_DISystemSnapshot_setStepsText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setStepsText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17848  -_DISystemSnapshot_uptimeText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemSnapshot::__DISystemSnapshot_uptimeText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0xa8);
}

/* ---- 0x17850  -_DISystemSnapshot_setUptimeText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemSnapshot::__DISystemSnapshot_setUptimeText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17858  -_DISystemSnapshot_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemSnapshot::__DISystemSnapshot__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0xa8,0);
  _objc_storeStrong(param_1 + 0xa0,0);
  _objc_storeStrong(param_1 + 0x98,0);
  _objc_storeStrong(param_1 + 0x88,0);
  _objc_storeStrong(param_1 + 0x80,0);
  _objc_storeStrong(param_1 + 0x78,0);
  _objc_storeStrong(param_1 + 0x70,0);
  _objc_storeStrong(param_1 + 0x68,0);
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
