//
//  DIBluetoothBatteryItem —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x17698  -_DIBluetoothBatteryItem_name_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBluetoothBatteryItem::__DIBluetoothBatteryItem_name_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 8);
}

/* ---- 0x176a0  -_DIBluetoothBatteryItem_setName:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBluetoothBatteryItem::__DIBluetoothBatteryItem_setName__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x176a8  -_DIBluetoothBatteryItem_percentText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBluetoothBatteryItem::__DIBluetoothBatteryItem_percentText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x176b0  -_DIBluetoothBatteryItem_setPercentText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBluetoothBatteryItem::__DIBluetoothBatteryItem_setPercentText__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x176b8  -_DIBluetoothBatteryItem_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIBluetoothBatteryItem::__DIBluetoothBatteryItem__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x10,0);
  _objc_storeStrong(param_1 + 8,0);
  return;
}
