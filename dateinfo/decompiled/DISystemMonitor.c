//
//  DISystemMonitor —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x17948  -_DISystemMonitor_init_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_init_(ID param_1,SEL param_2)

{
  undefined4 uVar1;
  ID IVar2;
  ID local_30;
  class_t *pcStack_28;
  
  pcStack_28 = &objc::class_t::DISystemMonitor;
  local_30 = param_1;
  IVar2 = _objc_msgSendSuper2(&local_30,"init");
  if (IVar2 != 0) {
    uVar1 = FUN_000179a0();
    *(undefined4 *)(IVar2 + 0xc) = uVar1;
    *(undefined8 *)(IVar2 + 0x60) = 0xbff0000000000000;
  }
  return IVar2;
}

/* ---- 0x17c80  -_DISystemMonitor_dealloc_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemMonitor::__DISystemMonitor_dealloc_(ID param_1,SEL param_2)

{
  ID local_30;
  class_t *pcStack_28;
  
  objcMsg_stop();
  pcStack_28 = &objc::class_t::DISystemMonitor;
  local_30 = param_1;
  _objc_msgSendSuper2(&local_30,"dealloc");
  return;
}

/* ---- 0x17cc4  -_DISystemMonitor_startWithMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_startWithMask__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  long lVar1;
  dispatch_time_t dVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 uVar3;
  undefined auVar4 [16];
  undefined *local_78;
  undefined8 local_70;
  code *local_68;
  undefined *puStack_60;
  undefined auStack_58 [8];
  long local_50;
  undefined auStack_48 [8];
  
  objcMsg_setActiveMask_();
  objcMsg_setStarted_(param_1,extraout_x1,1);
  objcMsg_setHasPrevCPUTicks_(param_1,extraout_x1_00,0);
  objcMsg_setLastCPUUsagePercent_(0xbff0000000000000,param_1);
  auVar4 = objcMsg_generation(param_1);
  lVar1 = auVar4._0_8_ + 1;
  objcMsg_setGeneration_(param_1,auVar4._8_8_,lVar1);
  uVar3 = extraout_x1_01;
  if (((uint)param_3 >> 5 & 1) != 0) {
    objcMsg_sampleCPUUsagePercent(param_1);
    _objc_initWeak(auStack_48,param_1);
    dVar2 = _dispatch_time(0,250000000);
    local_78 = PTR___NSConcreteStackBlock_00050238;
    local_70 = 0xc2000000;
    local_68 = FUN_00017de0;
    puStack_60 = &DAT_00050950;
    _objc_copyWeak(auStack_58,auStack_48);
    local_50 = lVar1;
    _dispatch_after(dVar2,PTR___dispatch_main_q_00050270,&local_78);
    _objc_destroyWeak(auStack_58);
    _objc_destroyWeak(auStack_48);
    uVar3 = extraout_x1_02;
  }
  if (((uint)param_3 >> 0xb & 1) != 0) {
    objcMsg_triggerStepsFetchIfNeededWithGeneration_(param_1,uVar3,lVar1);
  }
  return;
}

/* ---- 0x17eb4  -_DISystemMonitor_updateMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_updateMask__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  uint uVar1;
  uint uVar2;
  int iVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar4 [16];
  
  uVar1 = objcMsg_activeMask();
  uVar2 = objcMsg_activeMask(param_1);
  objcMsg_setActiveMask_(param_1,extraout_x1,param_3);
  iVar3 = objcMsg_started(param_1);
  if (iVar3 != 0) {
    if ((((uint)param_3 >> 5 & 1) != 0) && ((uVar1 >> 5 & 1) == 0)) {
      objcMsg_startWithMask_(param_1,extraout_x1_00,param_3);
      return;
    }
    if ((((uint)param_3 >> 0xb & 1) != 0) && ((uVar2 >> 0xb & 1) == 0)) {
      auVar4 = objcMsg_generation(param_1);
      objcMsg_triggerStepsFetchIfNeededWithGeneration_(param_1,auVar4._8_8_,auVar4._0_8_);
      return;
    }
  }
  return;
}

/* ---- 0x17f50  -_DISystemMonitor_stop_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemMonitor::__DISystemMonitor_stop_(ID param_1,SEL param_2)

{
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar1 [16];
  
  objcMsg_setStarted_(param_1,param_2,0);
  auVar1 = objcMsg_generation(param_1);
  objcMsg_setGeneration_(param_1,auVar1._8_8_,auVar1._0_8_ + 1);
  objcMsg_setActiveMask_(param_1,extraout_x1,0);
  objcMsg_setHasPrevCPUTicks_(param_1,extraout_x1_00,0);
  objcMsg_setLastCPUUsagePercent_(0xbff0000000000000,param_1);
  return;
}

/* ---- 0x17fa8  -_DISystemMonitor_populatePowerSourceInto:mask:_ ---- */
/* Function Stack Size: 0x20 bytes */

void DISystemMonitor::__DISystemMonitor_populatePowerSourceInto_mask__
               (ID param_1,SEL param_2,ID param_3,unsigned_long_long param_4)

{
  uint uVar1;
  undefined4 uVar2;
  long lVar3;
  int iVar4;
  uint uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  ulong uVar8;
  long lVar9;
  long lVar10;
  long lVar11;
  undefined8 uVar12;
  long lVar13;
  undefined8 uVar14;
  long lVar15;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  undefined8 extraout_x1_07;
  undefined8 extraout_x1_08;
  undefined8 extraout_x1_09;
  undefined8 extraout_x1_10;
  undefined8 extraout_x1_11;
  undefined8 extraout_x1_12;
  undefined8 extraout_x1_13;
  undefined8 extraout_x1_14;
  undefined8 extraout_x1_15;
  undefined8 extraout_x1_16;
  undefined8 extraout_x1_17;
  undefined8 extraout_x1_18;
  undefined8 extraout_x1_19;
  undefined8 extraout_x1_20;
  undefined8 extraout_x1_21;
  undefined8 extraout_x1_22;
  undefined8 extraout_x1_23;
  undefined8 extraout_x1_24;
  undefined8 extraout_x1_25;
  undefined8 extraout_x1_26;
  undefined8 extraout_x1_27;
  undefined8 extraout_x1_28;
  undefined8 extraout_x1_29;
  undefined8 extraout_x1_30;
  undefined8 extraout_x1_31;
  undefined8 extraout_x1_32;
  undefined8 extraout_x1_33;
  undefined8 extraout_x1_34;
  undefined8 extraout_x1_35;
  undefined8 extraout_x1_36;
  undefined8 extraout_x1_37;
  cfstringStruct *pcVar16;
  uint uVar17;
  double dVar18;
  double dVar19;
  double dVar20;
  undefined auVar21 [16];
  long local_98;
  
  uVar6 = _objc_retain(param_3);
  uVar2 = *(undefined4 *)PTR__kIOMasterPortDefault_000503a0;
  uVar7 = _IOServiceMatching("IOPMPowerSource");
  auVar21 = _IOServiceGetMatchingService(uVar2,uVar7);
  uVar7 = auVar21._8_8_;
  uVar17 = (uint)param_4;
  if (auVar21._0_4_ != 0) {
    local_98 = 0;
    iVar4 = _IORegistryEntryCreateCFProperties
                      (auVar21._0_8_,&local_98,*(undefined8 *)PTR__kCFAllocatorDefault_00050398,0);
    _IOObjectRelease(auVar21._0_8_);
    lVar3 = local_98;
    uVar7 = extraout_x1;
    if (iVar4 == 0 && local_98 != 0) {
      objcMsg_objectForKeyedSubscript_(local_98,extraout_x1,&cf_ExternalConnected);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      uVar8 = objcMsg_boolValue();
      _objc_release(uVar7);
      objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_00,&cf_IsCharging);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      uVar5 = objcMsg_boolValue();
      _objc_release(uVar7);
      objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_01,&cf_CurrentCapacity);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      lVar9 = objcMsg_integerValue();
      _objc_release(uVar7);
      objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_02,&cf_Voltage);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      lVar10 = objcMsg_longLongValue();
      _objc_release(uVar7);
      objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_03,&cf_InstantAmperage);
      auVar21 = _objc_retainAutoreleasedReturnValue();
      lVar13 = auVar21._0_8_;
      if (lVar13 == 0) {
        objcMsg_objectForKeyedSubscript_(lVar3,auVar21._8_8_,&cf_Amperage);
        auVar21 = _objc_retainAutoreleasedReturnValue();
        uVar7 = auVar21._8_8_;
        lVar13 = auVar21._0_8_;
        if (lVar13 != 0) goto LAB_00018150;
        lVar11 = 0;
      }
      else {
LAB_00018150:
        lVar11 = objcMsg_longLongValue(lVar13);
        _objc_release(lVar13);
        uVar7 = extraout_x1_04;
      }
      if ((uVar17 >> 2 & 1) != 0) {
        objcMsg_setIsExternalConnected_(uVar6,uVar7,uVar8);
        objcMsg_setIsCharging_(uVar6,extraout_x1_05,(uint)uVar8 & uVar5);
        if ((uVar8 & 1) == 0) {
          objcMsg_setChargingText_(uVar6,extraout_x1_06,&cf__gEQ5u);
          objcMsg_setChargingModeText_(uVar6,extraout_x1_07,&cf_e);
          objcMsg_setChargingActualWattsText_(uVar6,extraout_x1_08,0);
          objcMsg_setChargingVoltageText_(uVar6,extraout_x1_09,0);
          uVar7 = extraout_x1_10;
        }
        else {
          objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_06,&cf_AdapterDetails);
          uVar7 = _objc_retainAutoreleasedReturnValue();
          uVar12 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
          auVar21 = _objc_opt_isKindOfClass(uVar7,uVar12);
          if ((auVar21 & (undefined  [16])0x1) == (undefined  [16])0x0) {
            lVar13 = 0;
          }
          else {
            objcMsg_objectForKeyedSubscript_(lVar3,auVar21._8_8_,&cf_AdapterDetails);
            lVar13 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar7);
          objcMsg_objectForKeyedSubscript_(lVar13,extraout_x1_11,&cf_Description);
          uVar7 = _objc_retainAutoreleasedReturnValue();
          uVar12 = _objc_opt_class(&_OBJC_CLASS___NSString);
          auVar21 = _objc_opt_isKindOfClass(uVar7,uVar12);
          if ((auVar21 & (undefined  [16])0x1) == (undefined  [16])0x0) {
            uVar12 = 0;
          }
          else {
            objcMsg_objectForKeyedSubscript_(lVar13,auVar21._8_8_,&cf_Description);
            uVar14 = _objc_retainAutoreleasedReturnValue();
            objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            objcMsg_stringByTrimmingCharactersInSet_(uVar14,auVar21._8_8_,auVar21._0_8_);
            uVar12 = _objc_retainAutoreleasedReturnValue();
            _objc_release(auVar21._0_8_);
            _objc_release(uVar14);
          }
          _objc_release(uVar7);
          auVar21 = objcMsg_length(uVar12);
          if (auVar21._0_8_ == 0) {
            objcMsg_objectForKeyedSubscript_(lVar13,auVar21._8_8_,&cf_IsWireless);
            uVar7 = _objc_retainAutoreleasedReturnValue();
            iVar4 = objcMsg_boolValue();
            _objc_release(uVar7);
            if (iVar4 == 0) {
              pcVar16 = &cf_g_EQ5u;
            }
            else {
              pcVar16 = &cf_e_EQ5u;
            }
            objcMsg_setChargingModeText_(uVar6,extraout_x1_13,pcVar16);
            uVar7 = extraout_x1_14;
          }
          else {
            objcMsg_setChargingModeText_(uVar6,auVar21._8_8_,uVar12);
            uVar7 = extraout_x1_12;
          }
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar7,&cf___1fW);
          auVar21 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setChargingActualWattsText_(uVar6,auVar21._8_8_,auVar21._0_8_);
          _objc_release(auVar21._0_8_);
          if (lVar10 < 1) {
            objcMsg_setChargingVoltageText_(uVar6,extraout_x1_15,&cf___);
            uVar7 = extraout_x1_17;
          }
          else {
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_15,&cf___2fV);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setChargingVoltageText_(uVar6,auVar21._8_8_,auVar21._0_8_);
            _objc_release(auVar21._0_8_);
            uVar7 = extraout_x1_16;
          }
          uVar1 = uVar5;
          if (lVar9 < 100) {
            uVar1 = 1;
          }
          if ((uVar1 & 1) == 0) {
            pcVar16 = &cf__EQn;
LAB_0001850c:
            objcMsg_setChargingText_(uVar6,uVar7,pcVar16);
          }
          else {
            objcMsg_objectForKeyedSubscript_(lVar13,uVar7,&cf_Watts);
            uVar7 = _objc_retainAutoreleasedReturnValue();
            dVar18 = (double)objcMsg_doubleValue();
            _objc_release(uVar7);
            uVar7 = extraout_x1_18;
            if ((dVar18 <= 0.0) && (lVar13 != 0)) {
              objcMsg_objectForKeyedSubscript_(lVar13,extraout_x1_18,&cf_Voltage);
              uVar7 = _objc_retainAutoreleasedReturnValue();
              dVar19 = (double)objcMsg_doubleValue();
              _objc_release(uVar7);
              objcMsg_objectForKeyedSubscript_(lVar13,extraout_x1_19,&cf_Current);
              uVar7 = _objc_retainAutoreleasedReturnValue();
              dVar20 = (double)objcMsg_doubleValue();
              _objc_release(uVar7);
              uVar7 = extraout_x1_20;
              if ((0.0 < dVar19) && (0.0 < dVar20)) {
                dVar18 = (dVar19 / 1000.0) * (dVar20 / 1000.0);
              }
            }
            if (dVar18 <= 0.0) {
              dVar18 = ABS(((double)lVar10 / 1000.0) * ((double)lVar11 / 1000.0));
            }
            if (dVar18 < 0.05) {
              pcVar16 = &cf_EQ5u_N;
              if (uVar5 == 0) {
                pcVar16 = &cf__c;
              }
              goto LAB_0001850c;
            }
            if (0.05 <= ABS(dVar18 - (double)(long)dVar18)) {
              pcVar16 = &cf___1fW;
            }
            else {
              pcVar16 = &cf___0fW;
            }
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar7,pcVar16);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setChargingText_(uVar6,auVar21._8_8_,auVar21._0_8_);
            _objc_release(auVar21._0_8_);
          }
          _objc_release(uVar12);
          _objc_release(lVar13);
          uVar7 = extraout_x1_21;
        }
      }
      if ((uVar17 >> 3 & 1) != 0) {
        objcMsg_setBatteryLevelPercent_(uVar6,uVar7,lVar9);
        objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_22,&cf_Temperature);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        dVar18 = (double)objcMsg_doubleValue();
        _objc_release(uVar7);
        objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_23,&cf_AppleRawMaxCapacity);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        lVar10 = objcMsg_integerValue();
        _objc_release(uVar7);
        objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_24,&cf_NominalChargeCapacity);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        lVar9 = objcMsg_integerValue();
        _objc_release(uVar7);
        objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_25,&cf_DesignCapacity);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        lVar13 = objcMsg_integerValue();
        _objc_release(uVar7);
        objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_26,&cf_CycleCount);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        lVar15 = objcMsg_integerValue();
        _objc_release(uVar7);
        if (lVar9 < 1) {
          lVar9 = lVar10;
        }
        if ((lVar13 < 1) || (lVar9 < 1)) {
          objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_27,&cf_MaximumCapacityPercent);
          lVar10 = _objc_retainAutoreleasedReturnValue();
          _objc_release();
          if (lVar10 == 0) {
            dVar19 = 0.0;
            uVar7 = extraout_x1_28;
          }
          else {
            objcMsg_objectForKeyedSubscript_(lVar3,extraout_x1_28,&cf_MaximumCapacityPercent);
            uVar7 = _objc_retainAutoreleasedReturnValue();
            dVar19 = (double)objcMsg_doubleValue();
            _objc_release(uVar7);
            uVar7 = extraout_x1_29;
          }
        }
        else {
          dVar19 = ((double)lVar9 / (double)lVar13) * 100.0;
          uVar7 = extraout_x1_27;
        }
        dVar20 = 100.0;
        if (dVar19 <= 100.0) {
          dVar20 = dVar19;
        }
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar7,&cf__ld__);
        auVar21 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setBatteryLevelText_(uVar6,auVar21._8_8_,auVar21._0_8_);
        _objc_release(auVar21._0_8_);
        if (99.95 <= dVar20) {
          pcVar16 = &cf_100_;
LAB_000187ac:
          objcMsg_setBatteryHealthText_(uVar6,extraout_x1_30,pcVar16);
          uVar7 = extraout_x1_32;
        }
        else {
          if (dVar20 <= 0.0) {
            pcVar16 = &cf___;
            goto LAB_000187ac;
          }
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_30,&cf___1f__);
          auVar21 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setBatteryHealthText_(uVar6,auVar21._8_8_,auVar21._0_8_);
          _objc_release(auVar21._0_8_);
          uVar7 = extraout_x1_31;
        }
        if (dVar18 / 100.0 <= 0.0) {
          objcMsg_setBatteryTempText_(uVar6,uVar7,&cf___);
          uVar7 = extraout_x1_34;
        }
        else {
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar7,&cf__);
          auVar21 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setBatteryTempText_(uVar6,auVar21._8_8_,auVar21._0_8_);
          _objc_release(auVar21._0_8_);
          uVar7 = extraout_x1_33;
        }
        if (lVar15 < 1) {
          objcMsg_setBatteryCycleText_(uVar6,uVar7,&cf___);
          uVar7 = extraout_x1_36;
        }
        else {
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar7,&cf__);
          auVar21 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setBatteryCycleText_(uVar6,auVar21._8_8_,auVar21._0_8_);
          _objc_release(auVar21._0_8_);
          uVar7 = extraout_x1_35;
        }
        pcVar16 = &cf__lldmA;
        if (0 < lVar11) {
          pcVar16 = &cf___lldmA;
        }
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar7,pcVar16);
        auVar21 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setBatteryCurrentText_(uVar6,auVar21._8_8_,auVar21._0_8_);
        _objc_release(auVar21._0_8_);
        if (lVar9 < 1) {
          objcMsg_setBatteryRemainText_(uVar6,extraout_x1_37,&cf___);
        }
        else {
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_37,&cf__ldmAh);
          auVar21 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setBatteryRemainText_(uVar6,auVar21._8_8_,auVar21._0_8_);
          _objc_release(auVar21._0_8_);
        }
      }
      _objc_release(lVar3);
      goto LAB_000188f0;
    }
  }
  if ((uVar17 >> 2 & 1) != 0) {
    objcMsg_setChargingText_(uVar6,uVar7,&cf__gEQ5u);
  }
LAB_000188f0:
  _objc_release(uVar6);
  return;
}

/* ---- 0x18924  -_DISystemMonitor_sampleCPUUsagePercent_ ---- */
/* Function Stack Size: 0x10 bytes */

double DISystemMonitor::__DISystemMonitor_sampleCPUUsagePercent_(ID param_1,SEL param_2)

{
  mach_port_t host;
  kern_return_t kVar1;
  long lVar2;
  undefined8 extraout_x1;
  undefined8 uVar3;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  int iVar4;
  ulong uVar5;
  ulong uVar6;
  ulong uVar7;
  double dVar8;
  double dVar9;
  undefined auVar10 [16];
  uint local_54;
  processor_info_array_t local_50;
  uint local_44;
  
  local_44 = 0;
  local_50 = (processor_info_array_t)0x0;
  local_54 = 0;
  host = _mach_host_self();
  kVar1 = _host_processor_info(host,2,&local_44,&local_50,&local_54);
  if ((kVar1 == 0) && (local_50 != (processor_info_array_t)0x0)) {
    if (local_44 == 0) {
      uVar6 = 0;
      uVar7 = 0;
    }
    else {
      uVar5 = 0;
      uVar7 = 0;
      uVar6 = 0;
      do {
        iVar4 = (int)uVar5;
        lVar2 = (long)local_50[iVar4 + 1] + (long)local_50[uVar5 & 0xffffffff] +
                (long)local_50[iVar4 + 3];
        uVar7 = lVar2 + uVar7;
        uVar6 = uVar6 + (long)local_50[iVar4 + 2] + lVar2;
        uVar5 = uVar5 + 4;
      } while ((ulong)local_44 * 4 - uVar5 != 0);
    }
    _vm_deallocate(*(vm_map_t *)PTR__mach_task_self__000503c0,(vm_address_t)local_50,
                   (ulong)local_54 << 2);
    auVar10 = objcMsg_hasPrevCPUTicks(param_1);
    uVar3 = auVar10._8_8_;
    if ((auVar10 & (undefined  [16])0x1) != (undefined  [16])0x0) {
      auVar10 = objcMsg_prevCPUTotal(param_1);
      uVar3 = auVar10._8_8_;
      if (auVar10._0_8_ < uVar6) {
        uVar5 = objcMsg_prevCPUActive(param_1);
        dVar9 = 0.0;
        if (uVar5 <= uVar7) {
          lVar2 = objcMsg_prevCPUActive(param_1);
          dVar9 = (double)(unkuint9)(uVar7 - lVar2);
        }
        lVar2 = objcMsg_prevCPUTotal(param_1);
        dVar9 = (dVar9 / (double)(unkuint9)(uVar6 - lVar2)) * 100.0;
        if (dVar9 <= 0.0) {
          dVar9 = 0.0;
        }
        dVar8 = 100.0;
        if (dVar9 <= 100.0) {
          dVar8 = dVar9;
        }
        objcMsg_setLastCPUUsagePercent_(dVar8,param_1);
        uVar3 = extraout_x1;
      }
    }
    objcMsg_setPrevCPUActive_(param_1,uVar3,uVar7);
    objcMsg_setPrevCPUTotal_(param_1,extraout_x1_00,uVar6);
    objcMsg_setHasPrevCPUTicks_(param_1,extraout_x1_01,1);
  }
  dVar9 = (double)objcMsg_lastCPUUsagePercent(param_1);
  return dVar9;
}

/* ---- 0x18aa4  -_DISystemMonitor_sampleCPUText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_sampleCPUText_(ID param_1,SEL param_2)

{
  int iVar1;
  cfstringStruct *pcVar2;
  ID IVar3;
  undefined8 extraout_x1;
  double dVar4;
  
  iVar1 = objcMsg_maxCPUMHz();
  if (iVar1 == 0) {
    iVar1 = FUN_000179a0();
  }
  dVar4 = (double)objcMsg_sampleCPUUsagePercent(param_1);
  if ((iVar1 == 0) || (dVar4 < 0.0)) {
    if (iVar1 == 0) {
      if (dVar4 < 0.0) {
        pcVar2 = &cf___;
        goto LAB_00018b40;
      }
      pcVar2 = &cf___1f__;
    }
    else {
      pcVar2 = &cf__uMHz_____;
    }
  }
  else {
    pcVar2 = &cf__uMHz___1f__;
  }
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1,pcVar2);
  pcVar2 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
LAB_00018b40:
  IVar3 = _objc_autoreleaseReturnValue(pcVar2);
  return IVar3;
}

/* ---- 0x18b5c  -_DISystemMonitor_sampleMemoryText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_sampleMemoryText_(ID param_1,SEL param_2)

{
  mach_port_t mVar1;
  kern_return_t kVar2;
  cfstringStruct *pcVar3;
  ID IVar4;
  mach_msg_type_number_t local_d4;
  integer_t local_d0 [38];
  vm_size_t local_38;
  
  local_38 = 0;
  mVar1 = _mach_host_self();
  kVar2 = _host_page_size(mVar1,&local_38);
  if ((kVar2 != 0) || (local_38 == 0)) {
    local_38 = 0x4000;
  }
  local_d4 = 0x26;
  mVar1 = _mach_host_self();
  kVar2 = _host_statistics64(mVar1,4,local_d0,&local_d4);
  if (kVar2 == 0) {
    if (DAT_000662d0 != -1) {
      _dispatch_once(&DAT_000662d0,&PTR___NSConcreteGlobalBlock_00050c90);
    }
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString);
    pcVar3 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
  }
  else {
    pcVar3 = &cf___;
  }
  IVar4 = _objc_autoreleaseReturnValue(pcVar3);
  return IVar4;
}

/* ---- 0x18c80  -_DISystemMonitor_sampleStorageTextWithForce:_ ---- */
/* Function Stack Size: 0x14 bytes */

ID DISystemMonitor::__DISystemMonitor_sampleStorageTextWithForce__
             (ID param_1,SEL param_2,bool param_3)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  cfstringStruct *pcVar4;
  cfstringStruct *pcVar5;
  ID IVar6;
  SEL extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  cfstringStruct *pcVar7;
  long lVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  double dVar11;
  double dVar12;
  undefined auVar13 [16];
  undefined auVar14 [16];
  undefined8 local_88;
  undefined8 local_80;
  undefined8 uStack_78;
  undefined8 local_70;
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  if ((param_3 & 1) == 0) {
    objcMsg_cachedStorageText(param_1);
    lVar1 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    param_2 = extraout_x1;
    if (lVar1 != 0) {
      objcMsg_cachedStorageText(param_1);
      uVar2 = _objc_retainAutoreleasedReturnValue();
      goto LAB_00018f30;
    }
  }
  objcMsg_fileURLWithPath_(&_OBJC_CLASS___NSURL,param_2,&cf__var);
  auVar13 = _objc_retainAutoreleasedReturnValue();
  uVar10 = *(undefined8 *)PTR__NSURLVolumeTotalCapacityKey_000501c8;
  uVar9 = *(undefined8 *)PTR__NSURLVolumeAvailableCapacityForImportantUsageKey_000501b8;
  uVar2 = *(undefined8 *)PTR__NSURLVolumeAvailableCapacityKey_000501c0;
  local_80 = uVar10;
  uStack_78 = uVar9;
  local_70 = uVar2;
  objcMsg_arrayWithObjects_count_(&_OBJC_CLASS___NSArray,auVar13._8_8_,&local_80,3);
  auVar14 = _objc_retainAutoreleasedReturnValue();
  local_88 = 0;
  objcMsg_resourceValuesForKeys_error_(auVar13._0_8_,auVar14._8_8_,auVar14._0_8_,&local_88);
  lVar1 = _objc_retainAutoreleasedReturnValue();
  uVar3 = _objc_retain(local_88);
  _objc_release(auVar14._0_8_);
  if (lVar1 == 0) {
    objcMsg_cachedStorageText(param_1);
    pcVar4 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    pcVar7 = &cf___;
    if (pcVar4 != (cfstringStruct *)0x0) {
      pcVar7 = pcVar4;
    }
    uVar2 = _objc_retain(pcVar7);
  }
  else {
    objcMsg_objectForKeyedSubscript_(lVar1,extraout_x1_00,uVar10);
    uVar10 = _objc_retainAutoreleasedReturnValue();
    dVar11 = (double)objcMsg_doubleValue();
    _objc_release(uVar10);
    objcMsg_objectForKeyedSubscript_(lVar1,extraout_x1_01,uVar9);
    auVar14 = _objc_retainAutoreleasedReturnValue();
    lVar8 = auVar14._0_8_;
    if (lVar8 == 0) {
      objcMsg_objectForKeyedSubscript_(lVar1,auVar14._8_8_,uVar2);
      pcVar4 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    }
    else {
      pcVar4 = (cfstringStruct *)_objc_retain(lVar8);
    }
    _objc_release(lVar8);
    dVar12 = (double)objcMsg_doubleValue(pcVar4);
    if (dVar11 <= 0.0) {
      objcMsg_cachedStorageText(param_1);
      pcVar5 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar7 = &cf___;
      if (pcVar5 != (cfstringStruct *)0x0) {
        pcVar7 = pcVar5;
      }
      uVar2 = _objc_retain(pcVar7);
    }
    else {
      dVar11 = dVar11 / 1000000000.0;
      if (dVar11 <= 0.0) {
        auVar14._8_8_ = extraout_x1_02;
        auVar14._0_8_ = &cf__;
      }
      else if ((dVar11 < 900.0) || (1100.0 < dVar11)) {
        if ((dVar11 < 1800.0) || (2200.0 < dVar11)) {
          lVar8 = 0;
          do {
            if (ABS(dVar11 - (double)*(int *)((long)&DAT_00033640 + lVar8)) <=
                (double)*(int *)((long)&DAT_00033640 + lVar8) * 0.06) {
              pcVar7 = &cf__dGB;
              goto LAB_00018ff4;
            }
            lVar8 = lVar8 + 4;
          } while (lVar8 != 0x18);
          pcVar7 = &cf___0fGB;
LAB_00018ff4:
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_02,pcVar7);
          auVar14 = _objc_retainAutoreleasedReturnValue();
        }
        else {
          auVar14._8_8_ = extraout_x1_02;
          auVar14._0_8_ = &cf_2TB;
        }
      }
      else {
        auVar14._8_8_ = extraout_x1_02;
        auVar14._0_8_ = &cf_1TB;
      }
      pcVar5 = auVar14._0_8_;
      pcVar7 = &cf___2fGB___;
      if (100.0 <= dVar12 / 1000000000.0) {
        pcVar7 = &cf___1fGB___;
      }
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar14._8_8_,pcVar7);
      auVar14 = _objc_retainAutoreleasedReturnValue();
      uVar2 = auVar14._0_8_;
      objcMsg_setCachedStorageText_(param_1,auVar14._8_8_,uVar2);
    }
    _objc_release(pcVar5);
  }
  _objc_release(pcVar4);
  _objc_release(lVar1);
  _objc_release(uVar3);
  _objc_release(auVar13._0_8_);
LAB_00018f30:
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    IVar6 = _objc_autoreleaseReturnValue(uVar2);
    return IVar6;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x1900c  -_DISystemMonitor_sampleUptimeText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_sampleUptimeText_(ID param_1,SEL param_2)

{
  long lVar1;
  time_t tVar2;
  cfstringStruct *pcVar3;
  ID IVar4;
  
  if (DAT_000662e0 != -1) {
    _dispatch_once(&DAT_000662e0,&PTR___NSConcreteGlobalBlock_00050cb0);
  }
  lVar1 = DAT_000662d8;
  if (DAT_000662d8 < 1) {
    pcVar3 = &cf___;
  }
  else {
    tVar2 = _time((time_t *)0x0);
    if (lVar1 < tVar2) {
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString);
      pcVar3 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    }
    else {
      pcVar3 = &cf_0;
    }
  }
  IVar4 = _objc_autoreleaseReturnValue(pcVar3);
  return IVar4;
}

/* ---- 0x19178  -_DISystemMonitor_sampleBluetoothDevices_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_sampleBluetoothDevices_(ID param_1,SEL param_2)

{
  int iVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 uVar4;
  long lVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined *puVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  cfstringStruct *pcVar13;
  long lVar14;
  cfstringStruct *pcVar15;
  ID IVar16;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  long lVar17;
  undefined8 uVar18;
  long lVar19;
  undefined auVar20 [16];
  undefined auVar21 [16];
  undefined8 local_130;
  long lStack_128;
  long *local_120;
  undefined8 uStack_118;
  undefined8 local_110;
  undefined8 uStack_108;
  undefined8 uStack_100;
  undefined8 uStack_f8;
  undefined auStack_f0 [128];
  long local_70;
  
  auVar20._8_8_ = param_2;
  auVar20._0_8_ = param_1;
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  if (DAT_000662b8 != -1) {
    auVar20 = _dispatch_once(&DAT_000662b8,&PTR___NSConcreteGlobalBlock_00050c10);
  }
  uVar3 = auVar20._0_8_;
  puVar9 = PTR____NSArray0__struct_00050248;
  if (DAT_000662b0 != 0) {
    uVar2 = _NSSelectorFromString(&cf_connectedDevices,auVar20._8_8_);
    uVar3 = _objc_opt_respondsToSelector(DAT_000662b0,uVar2);
    puVar9 = PTR____NSArray0__struct_00050248;
    if ((uVar3 & 1) != 0) {
      _objc_msgSend(DAT_000662b0,uVar2);
      uVar2 = _objc_retainAutoreleasedReturnValue();
      uVar4 = _objc_opt_class(&_OBJC_CLASS___NSArray);
      uVar3 = _objc_opt_isKindOfClass(uVar2,uVar4);
      puVar9 = PTR____NSArray0__struct_00050248;
      if (((uVar3 & 1) != 0) &&
         (lVar5 = objcMsg_count(uVar2), puVar9 = PTR____NSArray0__struct_00050248, lVar5 != 0)) {
        uVar4 = _NSSelectorFromString(&cf_isInternal);
        uVar6 = _NSSelectorFromString(&cf_isConnected);
        uVar7 = _NSSelectorFromString(&cf_percentCharge);
        uVar8 = _NSSelectorFromString(&cf_name);
        auVar20 = _NSSelectorFromString(&cf_parts);
        objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar20._8_8_,4);
        puVar9 = (undefined *)_objc_retainAutoreleasedReturnValue();
        lStack_128 = 0;
        local_130 = 0;
        uStack_118 = 0;
        local_120 = (long *)0x0;
        uStack_108 = 0;
        local_110 = 0;
        uStack_f8 = 0;
        uStack_100 = 0;
        auVar21 = _objc_retain(uVar2);
        uVar10 = auVar21._0_8_;
        lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar10,auVar21._8_8_,&local_130,auStack_f0,0x10);
        if (lVar5 != 0) {
          lVar19 = *local_120;
          do {
            lVar17 = 0;
            do {
              if (*local_120 != lVar19) {
                _objc_enumerationMutation(uVar10);
              }
              uVar18 = *(undefined8 *)(lStack_128 + lVar17 * 8);
              uVar3 = _objc_opt_respondsToSelector(uVar18,uVar4);
              if ((uVar3 & 1) == 0) {
LAB_0001931c:
                uVar3 = _objc_opt_respondsToSelector(uVar18,uVar6);
                if (((uVar3 & 1) == 0) ||
                   (iVar1 = _objc_msgSend(uVar18,uVar6), uVar11 = extraout_x1, iVar1 != 0)) {
                  auVar21 = _objc_opt_respondsToSelector(uVar18,uVar7);
                  uVar11 = auVar21._8_8_;
                  if ((auVar21 & (undefined  [16])0x1) != (undefined  [16])0x0) {
                    auVar21 = _objc_msgSend(uVar18,uVar7);
                    uVar11 = auVar21._8_8_;
                    if (auVar21._0_8_ < 0x65) {
                      uVar3 = _objc_opt_respondsToSelector(uVar18,uVar8);
                      if ((uVar3 & 1) == 0) {
                        pcVar13 = (cfstringStruct *)0x0;
                      }
                      else {
                        _objc_msgSend(uVar18,uVar8);
                        uVar11 = _objc_retainAutoreleasedReturnValue();
                        uVar12 = _objc_opt_class(&_OBJC_CLASS___NSString);
                        uVar3 = _objc_opt_isKindOfClass(uVar11,uVar12);
                        if ((uVar3 & 1) == 0) {
                          pcVar13 = (cfstringStruct *)0x0;
                        }
                        else {
                          objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
                          auVar21 = _objc_retainAutoreleasedReturnValue();
                          objcMsg_stringByTrimmingCharactersInSet_(uVar11,auVar21._8_8_,auVar21._0_8_);
                          pcVar13 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
                          _objc_release(auVar21._0_8_);
                        }
                        _objc_release(uVar11);
                      }
                      lVar14 = objcMsg_length(pcVar13);
                      if (lVar14 == 0) {
                        _objc_release(pcVar13);
                        pcVar13 = &cf_YrY;
                      }
                      uVar3 = _objc_opt_respondsToSelector(uVar18,auVar20._0_8_);
                      if ((uVar3 & 1) != 0) {
                        auVar21 = _objc_msgSend(uVar18,auVar20._0_8_);
                        uVar18 = auVar21._8_8_;
                        lVar14 = auVar21._0_8_;
                        if (lVar14 == 4) {
                          auVar21 = objcMsg_rangeOfString_(pcVar13,uVar18,&cf_v);
                          pcVar15 = &cf__;
joined_r0x000194b0:
                          if (auVar21._0_8_ == 0x7fffffffffffffff) {
                            objcMsg_stringByAppendingString_(pcVar13,auVar21._8_8_,pcVar15);
                            pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
                            _objc_release(pcVar13);
                            pcVar13 = pcVar15;
                          }
                        }
                        else if (lVar14 == 2) {
                          auVar21 = objcMsg_rangeOfString_(pcVar13,uVar18,&cf_S);
                          if (auVar21._0_8_ == 0x7fffffffffffffff) {
                            auVar21 = objcMsg_rangeOfString_(pcVar13,auVar21._8_8_,&cf_<a);
                            pcVar15 = &cf__;
                            goto joined_r0x000194b0;
                          }
                        }
                        else if (lVar14 == 1) {
                          auVar21 = objcMsg_rangeOfString_(pcVar13,uVar18,&cf__);
                          if (auVar21._0_8_ == 0x7fffffffffffffff) {
                            auVar21 = objcMsg_rangeOfString_(pcVar13,auVar21._8_8_,&cf_<[);
                            pcVar15 = &cf__;
                            goto joined_r0x000194b0;
                          }
                        }
                      }
                      auVar21 = _objc_alloc_init(&objc::class_t::DIBluetoothBatteryItem);
                      uVar18 = auVar21._0_8_;
                      objcMsg_setName_(uVar18,auVar21._8_8_,pcVar13);
                      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_00,&cf__ld__);
                      auVar21 = _objc_retainAutoreleasedReturnValue();
                      objcMsg_setPercentText_(uVar18,auVar21._8_8_,auVar21._0_8_);
                      _objc_release(auVar21._0_8_);
                      objcMsg_addObject_(puVar9,extraout_x1_01,uVar18);
                      uVar3 = objcMsg_count(puVar9);
                      _objc_release(uVar18);
                      _objc_release(pcVar13);
                      uVar11 = extraout_x1_02;
                      if (3 < uVar3) goto LAB_000195bc;
                    }
                  }
                }
              }
              else {
                auVar21 = _objc_msgSend(uVar18,uVar4);
                uVar11 = auVar21._8_8_;
                if ((auVar21 & (undefined  [16])0x1) == (undefined  [16])0x0) goto LAB_0001931c;
              }
              lVar17 = lVar17 + 1;
            } while (lVar5 != lVar17);
            lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar10,uVar11,&local_130,auStack_f0,0x10);
          } while (lVar5 != 0);
        }
LAB_000195bc:
        _objc_release(uVar10);
      }
      uVar3 = _objc_release(uVar2);
    }
  }
  if (*(long *)PTR____stack_chk_guard_00050260 != local_70) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail(uVar3);
  }
  IVar16 = _objc_autoreleaseReturnValue(puVar9);
  return IVar16;
}

/* ---- 0x1970c  -_DISystemMonitor_populateThermalInto:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_populateThermalInto__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  
  uVar1 = _objc_retain(param_3);
  objcMsg_processInfo(&_OBJC_CLASS___NSProcessInfo);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar3 = objcMsg_thermalState();
  _objc_release(uVar2);
  if (uVar3 < 4) {
    objcMsg_setThermalText_(uVar1,extraout_x1,(&PTR_cf_ck8__00050ce0)[uVar3]);
    objcMsg_setThermalLevel_(uVar1,extraout_x1_00,uVar3);
  }
  _objc_release(uVar1);
  return;
}

/* ---- 0x1978c  -_DISystemMonitor_populateNetworkIPInto:force:_ ---- */
/* Function Stack Size: 0x1c bytes */

void DISystemMonitor::__DISystemMonitor_populateNetworkIPInto_force__
               (ID param_1,SEL param_2,ID param_3,bool param_4)

{
  long lVar1;
  cfstringStruct *pcVar2;
  int iVar3;
  undefined8 uVar4;
  long lVar5;
  char *pcVar6;
  cfstringStruct *pcVar7;
  undefined8 extraout_x1;
  sockaddr *psVar8;
  long lVar9;
  ifaddrs *piVar10;
  undefined auVar11 [16];
  ifaddrs *local_80;
  long local_78;
  undefined8 uStack_70;
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  uVar4 = _objc_retain(param_3);
  if ((param_4 & 1) == 0) {
    objcMsg_cachedNetworkIPText(param_1);
    lVar5 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar5 != 0) {
      objcMsg_cachedNetworkIPText(param_1);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setNetworkIPText_(uVar4,auVar11._8_8_,auVar11._0_8_);
      _objc_release(auVar11._0_8_);
      auVar11 = objcMsg_cachedHasValidIP(param_1);
      objcMsg_setHasValidNetworkIP_(uVar4,auVar11._8_8_,auVar11._0_8_);
      goto LAB_000199f4;
    }
  }
  local_80 = (ifaddrs *)0x0;
  iVar3 = _getifaddrs(&local_80);
  lVar5 = 0;
  if (iVar3 == 0) {
    lVar9 = 0;
    if (local_80 != (ifaddrs *)0x0) {
      lVar9 = 0;
      lVar5 = 0;
      piVar10 = local_80;
      do {
        psVar8 = piVar10->ifa_addr;
        if ((((psVar8 != (sockaddr *)0x0) && (psVar8->sa_family == '\x02')) &&
            ((piVar10->ifa_flags & 9) == 1)) && (piVar10->ifa_name != (char *)0x0)) {
          local_78 = 0;
          uStack_70 = 0;
          pcVar6 = _inet_ntop(2,psVar8->sa_data + 2,(char *)&local_78,0x10);
          if (((pcVar6 != (char *)0x0) && ((int)local_78 != 0x2e373231)) &&
             (local_78 != 0x2e3435322e393631)) {
            pcVar6 = piVar10->ifa_name;
            iVar3 = _strcmp(pcVar6,"en0");
            if ((iVar3 == 0) && (lVar5 == 0)) {
              objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString);
              lVar5 = _objc_retainAutoreleasedReturnValue();
            }
            else {
              iVar3 = _strncmp(pcVar6,"pdp_ip",6);
              if ((iVar3 == 0) && (lVar9 == 0)) {
                objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString);
                lVar9 = _objc_retainAutoreleasedReturnValue();
              }
            }
          }
        }
        piVar10 = piVar10->ifa_next;
      } while (piVar10 != (ifaddrs *)0x0);
      _freeifaddrs(local_80);
    }
  }
  else {
    lVar9 = 0;
  }
  lVar1 = lVar9;
  if (lVar5 != 0) {
    lVar1 = lVar5;
  }
  pcVar7 = (cfstringStruct *)_objc_retain(lVar1);
  auVar11 = objcMsg_length();
  objcMsg_setCachedHasValidIP_(param_1,auVar11._8_8_,auVar11._0_8_ != 0);
  iVar3 = objcMsg_cachedHasValidIP(param_1);
  pcVar2 = pcVar7;
  if (iVar3 == 0) {
    pcVar2 = &cf__gc;
  }
  objcMsg_setCachedNetworkIPText_(param_1,extraout_x1,pcVar2);
  objcMsg_cachedNetworkIPText(param_1);
  auVar11 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setNetworkIPText_(uVar4,auVar11._8_8_,auVar11._0_8_);
  _objc_release(auVar11._0_8_);
  auVar11 = objcMsg_cachedHasValidIP(param_1);
  objcMsg_setHasValidNetworkIP_(uVar4,auVar11._8_8_,auVar11._0_8_);
  _objc_release(pcVar7);
  _objc_release(lVar9);
  _objc_release(lVar5);
LAB_000199f4:
  _objc_release(uVar4);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x19a38  -_DISystemMonitor_triggerStepsFetchIfNeededWithGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_triggerStepsFetchIfNeededWithGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  ulong uVar1;
  long lVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  double dVar6;
  double dVar7;
  undefined auVar8 [16];
  undefined *local_98;
  undefined8 local_90;
  code *local_88;
  undefined *puStack_80;
  undefined8 local_78;
  undefined auStack_70 [8];
  long local_68;
  unsigned_long_long uStack_60;
  undefined auStack_58 [8];
  
  uVar1 = objcMsg_stepsFetching();
  if ((uVar1 & 1) == 0) {
    lVar2 = FUN_00019bb4();
    dVar6 = (double)_CFAbsoluteTimeGetCurrent();
    lVar3 = objcMsg_cachedStepsDayKey(param_1);
    if (lVar3 == lVar2) {
      objcMsg_cachedStepsText(param_1);
      lVar3 = _objc_retainAutoreleasedReturnValue();
      if (lVar3 != 0) {
        dVar7 = (double)objcMsg_cachedStepsUpdatedAt(param_1);
        _objc_release(lVar3);
        if (dVar6 - dVar7 < 30.0) {
          return;
        }
      }
    }
    FUN_00019c68();
    uVar4 = _objc_retainAutoreleasedReturnValue();
    auVar8 = objcMsg_length();
    if (auVar8._0_8_ == 0) {
      _DIWeatherLog(&cf_Neekpe);
    }
    else {
      objcMsg_setStepsFetching_(param_1,auVar8._8_8_,1);
      _objc_initWeak(auStack_58,param_1);
      _dispatch_get_global_queue(0x11,0);
      uVar5 = _objc_retainAutoreleasedReturnValue();
      local_98 = PTR___NSConcreteStackBlock_00050238;
      local_90 = 0xc2000000;
      local_88 = FUN_00019edc;
      puStack_80 = &DAT_00050c60;
      local_78 = _objc_retain(uVar4);
      _objc_copyWeak(auStack_70,auStack_58);
      local_68 = lVar2;
      uStack_60 = param_3;
      _dispatch_async(uVar5,&local_98);
      _objc_release(uVar5);
      _objc_destroyWeak(auStack_70);
      _objc_release(local_78);
      _objc_destroyWeak(auStack_58);
    }
    _objc_release(uVar4);
  }
  return;
}

/* ---- 0x1a2d0  -_DISystemMonitor_sampleWithMask:forceStatic:_ ---- */
/* WARNING: Type propagation algorithm not settling */
/* Function Stack Size: 0x1c bytes */

ID DISystemMonitor::__DISystemMonitor_sampleWithMask_forceStatic__
             (ID param_1,SEL param_2,unsigned_long_long param_3,bool param_4)

{
  undefined8 uVar1;
  ID IVar2;
  long lVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 uVar4;
  uint uVar5;
  undefined auVar6 [16];
  
  auVar6 = _objc_alloc_init(&objc::class_t::DISystemSnapshot);
  uVar4 = auVar6._8_8_;
  uVar1 = auVar6._0_8_;
  if ((param_3 & 0xc) != 0) {
    objcMsg_populatePowerSourceInto_mask_(param_1,uVar4,uVar1,param_3);
    uVar4 = extraout_x1;
  }
  uVar5 = (uint)param_3;
  if ((uVar5 >> 4 & 1) != 0) {
    objcMsg_sampleBluetoothDevices(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setBluetoothDevices_(uVar1,auVar6._8_8_,auVar6._0_8_);
    _objc_release(auVar6._0_8_);
    uVar4 = extraout_x1_00;
  }
  if ((uVar5 >> 5 & 1) != 0) {
    objcMsg_sampleCPUText(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCpuText_(uVar1,auVar6._8_8_,auVar6._0_8_);
    _objc_release(auVar6._0_8_);
    uVar4 = extraout_x1_01;
  }
  if ((uVar5 >> 6 & 1) != 0) {
    objcMsg_sampleMemoryText(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setMemoryText_(uVar1,auVar6._8_8_,auVar6._0_8_);
    _objc_release(auVar6._0_8_);
    uVar4 = extraout_x1_02;
  }
  if ((uVar5 >> 7 & 1) != 0) {
    objcMsg_sampleStorageTextWithForce_(param_1,uVar4,param_4);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setStorageText_(uVar1,auVar6._8_8_,auVar6._0_8_);
    _objc_release(auVar6._0_8_);
    uVar4 = extraout_x1_03;
  }
  if ((uVar5 >> 8 & 1) != 0) {
    objcMsg_populateThermalInto_(param_1,uVar4,uVar1);
    uVar4 = extraout_x1_04;
  }
  if ((uVar5 >> 9 & 1) != 0) {
    objcMsg_populateNetworkIPInto_force_(param_1,uVar4,uVar1,param_4);
  }
  if ((uVar5 >> 0xb & 1) != 0) {
    lVar3 = FUN_00019bb4();
    auVar6 = objcMsg_cachedStepsDayKey(param_1);
    uVar4 = auVar6._8_8_;
    if (auVar6._0_8_ == lVar3) {
      objcMsg_cachedStepsText(param_1);
      lVar3 = _objc_retainAutoreleasedReturnValue();
      _objc_release();
      uVar4 = extraout_x1_05;
      if (lVar3 != 0) {
        objcMsg_cachedStepsText(param_1);
        auVar6 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setStepsText_(uVar1,auVar6._8_8_,auVar6._0_8_);
        _objc_release(auVar6._0_8_);
        goto joined_r0x0001a4ac;
      }
    }
    objcMsg_setStepsText_(uVar1,uVar4,&cf__);
  }
joined_r0x0001a4ac:
  if ((uVar5 >> 10 & 1) != 0) {
    objcMsg_sampleUptimeText(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setUptimeText_(uVar1,auVar6._8_8_,auVar6._0_8_);
    _objc_release(auVar6._0_8_);
  }
  IVar2 = _objc_autoreleaseReturnValue(uVar1);
  return IVar2;
}

/* ---- 0x1a4cc  -_DISystemMonitor_onAsyncUpdate_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_onAsyncUpdate_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x1a4d4  -_DISystemMonitor_setOnAsyncUpdate:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setOnAsyncUpdate__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a4dc  -_DISystemMonitor_activeMask_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DISystemMonitor::__DISystemMonitor_activeMask_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x18);
}

/* ---- 0x1a4e4  -_DISystemMonitor_setActiveMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setActiveMask__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x18) = param_3;
  return;
}

/* ---- 0x1a4ec  -_DISystemMonitor_started_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemMonitor::__DISystemMonitor_started_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 8);
}

/* ---- 0x1a4f4  -_DISystemMonitor_setStarted:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemMonitor::__DISystemMonitor_setStarted__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 8) = (char)param_3;
  return;
}

/* ---- 0x1a4fc  -_DISystemMonitor_generation_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DISystemMonitor::__DISystemMonitor_generation_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x20);
}

/* ---- 0x1a504  -_DISystemMonitor_setGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x20) = param_3;
  return;
}

/* ---- 0x1a50c  -_DISystemMonitor_cachedStorageText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_cachedStorageText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x28);
}

/* ---- 0x1a514  -_DISystemMonitor_setCachedStorageText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setCachedStorageText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a51c  -_DISystemMonitor_cachedNetworkIPText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_cachedNetworkIPText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x30);
}

/* ---- 0x1a524  -_DISystemMonitor_setCachedNetworkIPText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setCachedNetworkIPText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a52c  -_DISystemMonitor_cachedHasValidIP_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemMonitor::__DISystemMonitor_cachedHasValidIP_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 9);
}

/* ---- 0x1a534  -_DISystemMonitor_setCachedHasValidIP:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemMonitor::__DISystemMonitor_setCachedHasValidIP__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 9) = (char)param_3;
  return;
}

/* ---- 0x1a53c  -_DISystemMonitor_cachedStepsText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemMonitor::__DISystemMonitor_cachedStepsText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x38);
}

/* ---- 0x1a544  -_DISystemMonitor_setCachedStepsText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setCachedStepsText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x1a54c  -_DISystemMonitor_cachedStepsDayKey_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DISystemMonitor::__DISystemMonitor_cachedStepsDayKey_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x40);
}

/* ---- 0x1a554  -_DISystemMonitor_setCachedStepsDayKey:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setCachedStepsDayKey__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x40) = param_3;
  return;
}

/* ---- 0x1a55c  -_DISystemMonitor_cachedStepsUpdatedAt_ ---- */
/* Function Stack Size: 0x10 bytes */

double DISystemMonitor::__DISystemMonitor_cachedStepsUpdatedAt_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + 0x48);
}

/* ---- 0x1a564  -_DISystemMonitor_setCachedStepsUpdatedAt:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setCachedStepsUpdatedAt__
               (ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + 0x48) = param_3;
  return;
}

/* ---- 0x1a56c  -_DISystemMonitor_stepsFetching_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemMonitor::__DISystemMonitor_stepsFetching_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 10);
}

/* ---- 0x1a574  -_DISystemMonitor_setStepsFetching:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemMonitor::__DISystemMonitor_setStepsFetching__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 10) = (char)param_3;
  return;
}

/* ---- 0x1a57c  -_DISystemMonitor_maxCPUMHz_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_int DISystemMonitor::__DISystemMonitor_maxCPUMHz_(ID param_1,SEL param_2)

{
  return *(unsigned_int *)(param_1 + 0xc);
}

/* ---- 0x1a584  -_DISystemMonitor_setMaxCPUMHz:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemMonitor::__DISystemMonitor_setMaxCPUMHz__(ID param_1,SEL param_2,unsigned_int param_3)

{
  *(unsigned_int *)(param_1 + 0xc) = param_3;
  return;
}

/* ---- 0x1a58c  -_DISystemMonitor_prevCPUActive_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DISystemMonitor::__DISystemMonitor_prevCPUActive_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x50);
}

/* ---- 0x1a594  -_DISystemMonitor_setPrevCPUActive:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setPrevCPUActive__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x50) = param_3;
  return;
}

/* ---- 0x1a59c  -_DISystemMonitor_prevCPUTotal_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DISystemMonitor::__DISystemMonitor_prevCPUTotal_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x58);
}

/* ---- 0x1a5a4  -_DISystemMonitor_setPrevCPUTotal:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setPrevCPUTotal__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x58) = param_3;
  return;
}

/* ---- 0x1a5ac  -_DISystemMonitor_hasPrevCPUTicks_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemMonitor::__DISystemMonitor_hasPrevCPUTicks_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xb);
}

/* ---- 0x1a5b4  -_DISystemMonitor_setHasPrevCPUTicks:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemMonitor::__DISystemMonitor_setHasPrevCPUTicks__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xb) = (char)param_3;
  return;
}

/* ---- 0x1a5bc  -_DISystemMonitor_lastCPUUsagePercent_ ---- */
/* Function Stack Size: 0x10 bytes */

double DISystemMonitor::__DISystemMonitor_lastCPUUsagePercent_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + 0x60);
}

/* ---- 0x1a5c4  -_DISystemMonitor_setLastCPUUsagePercent:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemMonitor::__DISystemMonitor_setLastCPUUsagePercent__
               (ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + 0x60) = param_3;
  return;
}

/* ---- 0x1a5cc  -_DISystemMonitor_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemMonitor::__DISystemMonitor__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x38,0);
  _objc_storeStrong(param_1 + 0x30,0);
  _objc_storeStrong(param_1 + 0x28,0);
  _objc_storeStrong(param_1 + 0x10,0);
  return;
}
