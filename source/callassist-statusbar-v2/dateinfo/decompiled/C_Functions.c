//
//  C_Functions —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x4000  FUN_00004000 ---- */
void FUN_00004000(void)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar7 [16];
  
  uVar2 = _objc_autoreleasePoolPush();
  objcMsg_mainBundle(&_OBJC_CLASS___NSBundle);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bundleIdentifier();
  uVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  iVar1 = objcMsg_isEqualToString_(uVar4,extraout_x1,&cf_com_apple_springboard);
  DAT_000661d0 = (undefined)iVar1;
  if (iVar1 != 0) {
    uVar3 = _objc_getClass("UIApplication");
    _MSHookMessageEx(uVar3,"sendEvent:",FUN_00004318,&DAT_000661d8);
    _DISetEnabledChangeHandler(&PTR___NSConcreteGlobalBlock_000505b0);
    _DIStartConfigObservation();
    uVar3 = _CFNotificationCenterGetDarwinNotifyCenter();
    uVar5 = objcMsg_UTF8String(&cf_com_apple_springboard_lockstate);
    iVar1 = _notify_register_check(uVar5,&DAT_00066248);
    if (iVar1 == 0) {
      _CFNotificationCenterAddObserver
                (uVar3,0,thunk_FUN_00006608,&cf_com_apple_springboard_lockstate,0,4);
    }
    else {
      DAT_00066248 = 0;
    }
    uVar5 = objcMsg_UTF8String(&cf_com_apple_springboard_hasBlankedScreen);
    iVar1 = _notify_register_check(uVar5,&DAT_0006624c);
    if (iVar1 == 0) {
      _CFNotificationCenterAddObserver
                (uVar3,0,thunk_FUN_00006608,&cf_com_apple_springboard_hasBlankedScreen,0,4);
    }
    else {
      DAT_0006624c = 0;
    }
    uVar3 = _CFNotificationCenterGetDarwinNotifyCenter();
    _CFNotificationCenterAddObserver
              (uVar3,0,_DIWeatherLogClear,&cf_com_zhuifeng_dateinfo_ClearLog,0,4);
    DAT_000661e8 = FUN_00004ea4();
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setLockedOrBlanked_(auVar7._0_8_,auVar7._8_8_,DAT_000661e8);
    _objc_release(auVar7._0_8_);
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_startNetworkMonitoring();
    _objc_release(uVar3);
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setOnUpdate_(auVar7._0_8_,auVar7._8_8_,&PTR___NSConcreteGlobalBlock_00050670);
    _objc_release(auVar7._0_8_);
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    iVar1 = _DIEnabled();
    if (iVar1 == 0) {
      uVar5 = 0;
    }
    else {
      uVar5 = _DIWeatherEnabled();
    }
    uVar6 = _DIWeatherRefreshModeValue();
    _DIWeatherRefreshInterval();
    objcMsg_configureWithEnabled_mode_refreshInterval_(uVar3,extraout_x1_00,uVar5,uVar6);
    _objc_release(uVar3);
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setOnUpdate_(auVar7._0_8_,auVar7._8_8_,&PTR___NSConcreteGlobalBlock_000506b0);
    _objc_release(auVar7._0_8_);
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setOnLoadingChanged_(auVar7._0_8_,auVar7._8_8_,&PTR___NSConcreteGlobalBlock_000506d0);
    _objc_release(auVar7._0_8_);
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setLockedOrBlanked_(auVar7._0_8_,auVar7._8_8_,DAT_000661e8);
    _objc_release(auVar7._0_8_);
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_start();
    _objc_release(uVar3);
    DAT_000661e0 = _DIBubbleDismissModeValue();
    _DIEnabled();
    _DISetStatusBarHotspotEnabled();
    _DIAvoidActivity();
    _DISetAvoidActivity();
    _DIInstallStatusBarHotspot
              (&PTR___NSConcreteGlobalBlock_00050710,&PTR___NSConcreteGlobalBlock_00050750);
  }
  _objc_release(uVar4);
  _objc_autoreleasePoolPop(uVar2);
  return;
}

/* ---- 0x4318  FUN_00004318 ---- */
void FUN_00004318(undefined param_1 [16],double param_2,double param_3,double param_4,
                 undefined8 param_5,undefined8 param_6,undefined8 param_7)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  long lVar4;
  undefined8 uVar5;
  ulong uVar6;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar7;
  long lVar8;
  long lVar9;
  double dVar10;
  double dVar11;
  undefined auVar12 [16];
  undefined8 local_140;
  long lStack_138;
  long *local_130;
  undefined8 uStack_128;
  undefined8 local_120;
  undefined8 uStack_118;
  undefined8 uStack_110;
  undefined8 uStack_108;
  undefined auStack_f8 [128];
  long local_78;
  
  local_78 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_retain(param_7);
  if ((DAT_000661d0 != '\0' && DAT_000661b0 != 0) && DAT_000661e0 == 0) {
    uStack_118 = 0;
    local_120 = 0;
    uStack_108 = 0;
    uStack_110 = 0;
    lStack_138 = 0;
    local_140 = 0;
    uStack_128 = 0;
    local_130 = (long *)0x0;
    objcMsg_allTouches(uVar1);
    auVar12 = _objc_retainAutoreleasedReturnValue();
    uVar2 = auVar12._0_8_;
    lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar2,auVar12._8_8_,&local_140,auStack_f8,0x10);
    if (lVar3 != 0) {
      lVar8 = *local_130;
      do {
        lVar9 = 0;
        do {
          if (*local_130 != lVar8) {
            _objc_enumerationMutation(uVar2);
          }
          uVar7 = *(undefined8 *)(lStack_138 + lVar9 * 8);
          auVar12 = objcMsg_phase(uVar7);
          uVar5 = auVar12._8_8_;
          if (auVar12._0_8_ == 0) {
            auVar12 = _objc_retain(uVar7);
            uVar5 = auVar12._8_8_;
            lVar4 = auVar12._0_8_;
            if (lVar4 != 0) {
              objcMsg_window();
              lVar3 = _objc_retainAutoreleasedReturnValue();
              objcMsg_screen();
              lVar8 = _objc_retainAutoreleasedReturnValue();
              if (lVar8 == 0) {
                objcMsg_screen(DAT_000661b0);
                lVar9 = _objc_retainAutoreleasedReturnValue();
                if (lVar9 == 0) {
                  objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
                  uVar5 = _objc_retainAutoreleasedReturnValue();
                }
                else {
                  uVar5 = _objc_retain(lVar9);
                }
                _objc_release(lVar9);
              }
              else {
                uVar5 = _objc_retain(lVar8);
              }
              _objc_release(lVar8);
              objcMsg_fixedCoordinateSpace(uVar5);
              lVar8 = _objc_retainAutoreleasedReturnValue();
              objcMsg_bounds();
              if ((((lVar3 == 0) || (lVar8 == 0)) || (param_3 <= 0.0)) || (param_4 <= 0.0)) {
                dVar10 = (double)objcMsg_locationInView_(lVar4,extraout_x1,0);
              }
              else {
                objcMsg_locationInView_(lVar4,extraout_x1,lVar3);
                objcMsg_convertPoint_toCoordinateSpace_(lVar3,extraout_x1_00,lVar8);
                dVar10 = (double)_DIPointFromFixedToOriented(DAT_000660d0);
              }
              _objc_release(lVar8);
              _objc_release(uVar5);
              _objc_release(lVar3);
              _objc_release(lVar4);
              uVar6 = _CGRectIsEmpty(DAT_000661f0,DAT_000661f8,DAT_00066200,DAT_00066208);
              if ((uVar6 & 1) == 0) {
                _CGRectInset(DAT_000661f0,DAT_000661f8,DAT_00066200,DAT_00066208,0xc020000000000000,
                             0xc020000000000000);
                uVar6 = _CGRectContainsPoint();
                if ((uVar6 & 1) != 0) goto LAB_00004640;
              }
              else {
                dVar11 = (double)FUN_00006118();
                if (0.0 <= param_2) {
                  if (dVar11 <= 47.0) {
                    dVar11 = 47.0;
                  }
                  if (param_2 <= dVar11) {
                    dVar11 = DAT_00066210;
                    if (DAT_00066210 <= 0.0) {
                      dVar11 = (double)FUN_0000501c();
                    }
                    if (ABS(dVar10 - dVar11) <= 40.0) goto LAB_00004640;
                  }
                }
              }
              if ((DAT_000661b8 != 0) &&
                 (uVar6 = _CGRectIsEmpty(DAT_00066218,DAT_00066220,DAT_00066228,DAT_00066230),
                 (uVar6 & 1) == 0)) {
                _CGRectInset(DAT_00066218,DAT_00066220,DAT_00066228,DAT_00066230,0xc018000000000000,
                             0xc018000000000000);
                uVar6 = _CGRectContainsPoint();
                if ((uVar6 & 1) != 0) goto LAB_00004640;
              }
              FUN_000063f4(1);
              goto LAB_00004640;
            }
          }
          lVar9 = lVar9 + 1;
        } while (lVar3 != lVar9);
        lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar2,uVar5,&local_140,auStack_f8,0x10);
      } while (lVar3 != 0);
    }
LAB_00004640:
    _objc_release(uVar2);
  }
  (*DAT_000661d8)(param_5,param_6,uVar1);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_78) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x46a8  FUN_000046a8 ---- */
void FUN_000046a8(undefined8 param_1,undefined8 param_2)

{
  undefined **ppuVar1;
  ulong uVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 uVar5;
  long lVar6;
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
  long lVar7;
  ulong uVar8;
  undefined auVar9 [16];
  
  _DISetStatusBarHotspotEnabled(param_2);
  _DIAvoidActivity();
  _DISetAvoidActivity();
  DAT_000661e0 = _DIBubbleDismissModeValue();
  uVar2 = _DIActiveToolsMask();
  DAT_000660c8 = uVar2;
  FUN_00004a18();
  auVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar9._8_8_,&cf_Mn_Sf);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _DIWeatherLog();
  _objc_release(uVar3);
  _objc_release(auVar9._0_8_);
  uVar4 = _DIHolidayCountdownEnabled();
  objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  uVar5 = _DIWeatherRefreshModeValue();
  _DIWeatherRefreshInterval();
  objcMsg_configureWithEnabled_mode_refreshInterval_(uVar3,extraout_x1,(uint)param_2 & (uint)uVar2,uVar5);
  _objc_release(uVar3);
  if ((uint)param_2 == 0) {
    FUN_000063f4(0);
    return;
  }
  if (DAT_000661b8 == 0) goto LAB_000049d4;
  if (DAT_000661b0 != 0) {
    ppuVar1 = (undefined **)0x0;
    if (DAT_000661e0 != 1) {
      ppuVar1 = &PTR___NSConcreteGlobalBlock_000505f0;
    }
    objcMsg_setPassThroughOutsideBubble_(DAT_000661b0,extraout_x1_00,DAT_000661e0 == 1);
    objcMsg_setOnTapOutside_(DAT_000661b0,extraout_x1_01,ppuVar1);
  }
  lVar7 = DAT_000661b8;
  uVar8 = uVar2 >> 1 & 1;
  auVar9 = _DIHeaderStyleValue();
  objcMsg_setHeaderStyle_(lVar7,auVar9._8_8_,auVar9._0_8_);
  objcMsg_setWeatherVisible_(DAT_000661b8,extraout_x1_02,(uint)uVar2 & 1);
  objcMsg_setNetworkSpeedVisible_(DAT_000661b8,extraout_x1_03,uVar8);
  objcMsg_setSystemToolsMask_(DAT_000661b8,extraout_x1_04,uVar2);
  objcMsg_setNetworkSpeedEnabled_(DAT_000661c0,extraout_x1_05,uVar8);
  lVar7 = DAT_000661b8;
  uVar3 = extraout_x1_06;
  if ((uVar2 & 1) != 0) {
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_latestSnapshot();
    auVar9 = _objc_retainAutoreleasedReturnValue();
    objcMsg_updateWeatherSnapshot_(lVar7,auVar9._8_8_,auVar9._0_8_);
    _objc_release(auVar9._0_8_);
    _objc_release(uVar3);
    uVar3 = extraout_x1_07;
  }
  if ((uVar2 & 0xffc) == 0) {
    objcMsg_stop();
    uVar3 = extraout_x1_13;
    if ((uVar4 & 1) == 0) goto LAB_000049a8;
LAB_00004904:
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_currentCountdowns();
    uVar5 = _objc_retainAutoreleasedReturnValue();
    _objc_release(uVar3);
    objcMsg_updateHolidayCountdowns_(DAT_000661b8,extraout_x1_12,uVar5);
    lVar7 = DAT_000661b8;
    auVar9 = objcMsg_count(uVar5);
    uVar3 = auVar9._8_8_;
    if (auVar9._0_8_ != 0) goto LAB_000049bc;
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    auVar9 = objcMsg_isFetching();
    objcMsg_setHolidayLoading_(lVar7,auVar9._8_8_,auVar9._0_8_);
    _objc_release(uVar3);
  }
  else {
    if (DAT_000661c8 == 0) {
      lVar6 = _objc_alloc_init(&objc::class_t::DISystemMonitor);
      lVar7 = DAT_000661c8;
      DAT_000661c8 = lVar6;
      _objc_release(lVar7);
      objcMsg_setOnAsyncUpdate_(DAT_000661c8,extraout_x1_08,&PTR___NSConcreteGlobalBlock_00050630);
      uVar3 = extraout_x1_09;
    }
    objcMsg_startWithMask_(DAT_000661c8,uVar3,uVar2);
    lVar7 = DAT_000661b8;
    objcMsg_sampleWithMask_forceStatic_(DAT_000661c8,extraout_x1_10,uVar2,1);
    auVar9 = _objc_retainAutoreleasedReturnValue();
    objcMsg_updateSystemSnapshot_(lVar7,auVar9._8_8_,auVar9._0_8_);
    _objc_release(auVar9._0_8_);
    uVar3 = extraout_x1_11;
    if ((uVar4 & 1) != 0) goto LAB_00004904;
LAB_000049a8:
    objcMsg_updateHolidayCountdowns_(DAT_000661b8,uVar3,0);
    uVar5 = 0;
    uVar3 = extraout_x1_14;
    lVar7 = DAT_000661b8;
LAB_000049bc:
    objcMsg_setHolidayLoading_(lVar7,uVar3,0);
  }
  FUN_00004c00();
  _objc_release(uVar5);
LAB_000049d4:
  objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
  auVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_refreshIfNeededWithReason_(auVar9._0_8_,auVar9._8_8_,&cf_Mn_Sf);
  _objc_release(auVar9._0_8_);
  return;
}

/* ---- 0x4a18  FUN_00004a18 ---- */
/* WARNING: Type propagation algorithm not settling */

void FUN_00004a18(uint param_1)

{
  undefined8 uVar1;
  cfstringStruct *pcVar2;
  undefined8 uVar3;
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
  undefined auVar4 [16];
  
  objcMsg_array(&_OBJC_CLASS___NSMutableArray);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  uVar3 = auVar4._8_8_;
  uVar1 = auVar4._0_8_;
  if ((param_1 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf__Yl);
    uVar3 = extraout_x1;
  }
  if ((param_1 >> 2 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_EQ5u);
    uVar3 = extraout_x1_00;
  }
  if ((param_1 >> 3 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_5u_l);
    uVar3 = extraout_x1_01;
  }
  if ((param_1 >> 4 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_Yr);
    uVar3 = extraout_x1_02;
  }
  if ((param_1 >> 5 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_CPU);
    uVar3 = extraout_x1_03;
  }
  if ((param_1 >> 6 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_QX_);
    uVar3 = extraout_x1_04;
  }
  if ((param_1 >> 7 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_X_P);
    uVar3 = extraout_x1_05;
  }
  if ((param_1 >> 8 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf__nc);
    uVar3 = extraout_x1_06;
  }
  if ((param_1 >> 9 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_IP);
    uVar3 = extraout_x1_07;
  }
  if ((param_1 >> 0xb & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_ekpe);
    uVar3 = extraout_x1_08;
  }
  if ((param_1 >> 10 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_L);
    uVar3 = extraout_x1_09;
  }
  if ((param_1 >> 1 & 1) != 0) {
    objcMsg_addObject_(uVar1,uVar3,&cf_Q_);
  }
  auVar4 = objcMsg_count(uVar1);
  if (auVar4._0_8_ == 0) {
    pcVar2 = &cf_e;
  }
  else {
    objcMsg_componentsJoinedByString_(uVar1,auVar4._8_8_,&cf__);
    pcVar2 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
  }
  _objc_release(uVar1);
  _objc_autoreleaseReturnValue(pcVar2);
  return;
}

/* ---- 0x4bac  FUN_00004bac ---- */
void FUN_00004bac(void)

{
  FUN_000063f4(1);
  return;
}

/* ---- 0x4bb4  FUN_00004bb4 ---- */
void FUN_00004bb4(undefined8 param_1,undefined8 param_2)

{
  undefined auVar1 [16];
  
  auVar1 = _objc_retain(param_2);
  if ((DAT_000661b8 != 0) && (((ushort)DAT_000660c8 & 0xffc) != 0)) {
    objcMsg_updateSystemSnapshot_(DAT_000661b8,auVar1._8_8_,auVar1._0_8_);
  }
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x4c00  FUN_00004c00 ---- */
/* WARNING: Removing unreachable block (ram,0x00004dfc) */

void FUN_00004c00(double param_1,double param_2,undefined8 param_3,SEL param_4)

{
  int iVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  double dVar4;
  double dVar5;
  double dVar6;
  double dVar7;
  double dVar8;
  double dVar9;
  CGSize CVar10;
  
  if ((DAT_000661b8 != 0 && DAT_000661b0 != 0) && ((DAT_00066238 & 1) == 0)) {
    DAT_00066238 = 1;
    CVar10 = objcMsg_preferredSize(DAT_000661b8,param_4);
    dVar7 = param_2;
    objcMsg_screen(DAT_000661b0,CVar10.field1_0x8);
    lVar2 = _objc_retainAutoreleasedReturnValue();
    if (lVar2 == 0) {
      objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
      uVar3 = _objc_retainAutoreleasedReturnValue();
    }
    else {
      uVar3 = _objc_retain(lVar2);
    }
    _objc_release(lVar2);
    dVar4 = (double)_DIOrientedScreenSize(uVar3,DAT_000660d0);
    if (0.0 < dVar4) {
      dVar5 = (dVar4 - param_1) + -8.0;
      if (dVar5 <= 8.0) {
        dVar5 = 8.0;
      }
      dVar9 = DAT_00066210 + param_1 * -0.5;
      dVar8 = 8.0;
      if (8.0 <= dVar9) {
        dVar8 = dVar9;
      }
      if (dVar5 <= dVar8) {
        dVar8 = dVar5;
      }
      if (DAT_00066239 == '\0') {
        dVar5 = (double)FUN_00006118();
        dVar9 = 16.0;
        if (dVar5 < 40.0) {
          dVar9 = 4.0;
        }
        dVar6 = (dVar5 - dVar9) + 4.0;
        if (dVar5 - dVar9 <= 12.0) {
          dVar6 = 16.0;
        }
      }
      else {
        dVar6 = (double)NEON_fminnm(DAT_00066240 + 4.0,0x4050000000000000);
        if (dVar6 <= 16.0) {
          dVar6 = 16.0;
        }
      }
      DAT_00066218 = dVar8;
      DAT_00066220 = dVar6;
      DAT_00066228 = param_1;
      DAT_00066230 = param_2;
      iVar1 = objcMsg_passThroughOutsideBubble(DAT_000661b0);
      if (iVar1 == 0) {
        objcMsg_configureForTargetOrientation_orientedFrame_(0,0,dVar4,dVar7,DAT_000661b0,extraout_x1,DAT_000660d0);
        dVar7 = dVar8;
      }
      else {
        dVar7 = (double)(long)(dVar8 + -24.0);
        if (dVar7 <= 0.0) {
          dVar7 = 0.0;
        }
        dVar5 = (double)(long)(dVar6 + -16.0);
        if (dVar5 <= 0.0) {
          dVar5 = 0.0;
        }
        dVar9 = (double)(long)(param_1 + dVar8 + 24.0);
        if (dVar9 <= dVar4) {
          dVar4 = dVar9;
        }
        dVar4 = dVar4 - dVar7;
        if (dVar4 <= 1.0) {
          dVar4 = 1.0;
        }
        objcMsg_configureForTargetOrientation_orientedFrame_(dVar7,dVar5,dVar4,(double)(long)(param_2 + dVar6 + 24.0) - dVar5,DAT_000661b0,
                     extraout_x1,DAT_000660d0);
        dVar6 = dVar6 - dVar5;
        dVar7 = dVar8 - dVar7;
      }
      objcMsg_placeWithLeft_top_arrowCenterX_(dVar7,dVar6,DAT_00066210 - dVar8,DAT_000661b8);
    }
    DAT_00066238 = 0;
    _objc_release(uVar3);
    return;
  }
  return;
}

/* ---- 0x4ea4  FUN_00004ea4 ---- */
byte FUN_00004ea4(void)

{
  bool bVar1;
  bool bVar2;
  int iVar3;
  long local_28;
  
  local_28 = 0;
  if ((DAT_00066248 == 0) || (iVar3 = _notify_get_state(DAT_00066248,&local_28), iVar3 != 0)) {
    bVar1 = false;
  }
  else {
    bVar1 = local_28 != 0;
  }
  local_28 = 0;
  if ((DAT_0006624c == 0) || (iVar3 = _notify_get_state(DAT_0006624c,&local_28), iVar3 != 0)) {
    bVar2 = false;
  }
  else {
    bVar2 = local_28 != 0;
  }
  return bVar1 | bVar2;
}

/* ---- 0x4f28  FUN_00004f28 ---- */
void FUN_00004f28(undefined8 param_1,undefined8 param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  
  uVar2 = _objc_retain(param_2);
  if ((DAT_000661b8 != 0) && (iVar1 = _DIWeatherEnabled(), iVar1 != 0)) {
    objcMsg_updateWeatherSnapshot_(DAT_000661b8,extraout_x1,uVar2);
    FUN_00004c00();
  }
  _objc_release(uVar2);
  return;
}

/* ---- 0x4f74  FUN_00004f74 ---- */
void FUN_00004f74(undefined8 param_1,undefined8 param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  
  uVar2 = _objc_retain(param_2);
  if (((DAT_000661b8 != 0) && (iVar1 = _DIEnabled(), iVar1 != 0)) &&
     (iVar1 = _DIHolidayCountdownEnabled(), iVar1 != 0)) {
    objcMsg_updateHolidayCountdowns_(DAT_000661b8,extraout_x1,uVar2);
    FUN_00004c00();
  }
  _objc_release(uVar2);
  return;
}

/* ---- 0x4fc8  FUN_00004fc8 ---- */
void FUN_00004fc8(undefined8 param_1,undefined8 param_2)

{
  int iVar1;
  undefined8 extraout_x1;
  
  if (((DAT_000661b8 != 0) && (iVar1 = _DIEnabled(), iVar1 != 0)) &&
     (iVar1 = _DIHolidayCountdownEnabled(), iVar1 != 0)) {
    objcMsg_setHolidayLoading_(DAT_000661b8,extraout_x1,param_2);
    FUN_00004c00();
    return;
  }
  return;
}

/* ---- 0x5018  thunk_FUN_0000501c ---- */
void thunk_FUN_0000501c(void)

{
  FUN_0000501c();
  return;
}

/* ---- 0x501c  FUN_0000501c ---- */
undefined  [16] FUN_0000501c(void)

{
  undefined8 uVar1;
  long lVar2;
  double dVar3;
  double dVar4;
  undefined auVar5 [16];
  
  objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bounds();
  dVar3 = (double)_CGRectGetWidth();
  _objc_release(uVar1);
  if (dVar3 <= 0.0) {
    dVar4 = 56.0;
  }
  else {
    objcMsg_currentDevice(&_OBJC_CLASS___UIDevice);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    lVar2 = objcMsg_userInterfaceIdiom();
    _objc_release(uVar1);
    if (lVar2 == 1) {
      dVar4 = 34.0;
      if (dVar3 * 0.25 <= 34.0) {
        dVar4 = dVar3 * 0.25;
      }
    }
    else {
      dVar4 = (double)FUN_00006118();
      dVar4 = dVar3 * *(double *)(&DAT_00033270 + (ulong)(40.0 <= dVar4) * 8);
    }
  }
  auVar5._8_8_ = 0;
  auVar5._0_8_ = dVar4;
  return auVar5;
}

/* ---- 0x50ec  FUN_000050ec ---- */
/* WARNING: Type propagation algorithm not settling */

void FUN_000050ec(undefined8 param_1,undefined8 param_2,ulong *param_3)

{
  undefined **ppuVar1;
  undefined uVar2;
  int iVar3;
  undefined8 uVar4;
  long lVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  long lVar9;
  long lVar10;
  ID IVar11;
  undefined8 uVar12;
  undefined8 uVar13;
  long lVar14;
  undefined8 uVar15;
  undefined8 uVar16;
  undefined8 uVar17;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  ulong extraout_x1_07;
  ulong extraout_x1_08;
  undefined8 extraout_x1_09;
  undefined8 extraout_x1_10;
  undefined8 extraout_x1_11;
  undefined8 extraout_x1_12;
  undefined8 extraout_x1_13;
  undefined8 extraout_x1_14;
  SEL extraout_x1_15;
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
  uint uVar18;
  long lVar19;
  ulong uVar20;
  undefined8 uVar21;
  long lVar22;
  long lVar23;
  ulong uVar24;
  double dVar25;
  ulong uVar26;
  ulong uVar27;
  ulong uVar28;
  ulong uVar29;
  ulong uVar30;
  undefined auVar31 [16];
  undefined auVar32 [16];
  CGSize CVar33;
  undefined auVar34 [16];
  undefined8 local_140;
  long lStack_138;
  long *local_130;
  undefined8 uStack_128;
  undefined8 local_120;
  undefined8 uStack_118;
  undefined8 uStack_110;
  undefined8 uStack_108;
  undefined auStack_100 [128];
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  _objc_retain(param_2);
  uVar20 = *param_3;
  uVar29 = param_3[1];
  uVar30 = param_3[2];
  uVar26 = param_3[4];
  uVar24 = param_3[3];
  uVar28 = param_3[6];
  uVar27 = param_3[5];
  uVar2 = *(undefined *)(param_3 + 7);
  uVar4 = _objc_retain();
  iVar3 = _DIEnabled();
  if ((iVar3 == 0) || (dVar25 = (double)_CFAbsoluteTimeGetCurrent(), dVar25 - DAT_00066250 < 0.3))
  goto LAB_000059bc;
  DAT_00066250 = dVar25;
  if (DAT_000661b0 != 0) {
    FUN_000063f4(1);
    goto LAB_000059bc;
  }
  if (uVar20 < 2) {
    uVar20 = 1;
  }
  DAT_000660d0 = uVar20;
  if (((uVar29 == 0xffffffffffffffff || (long)(uVar29 + 1) < 0 != SCARRY8(uVar29,1)) ||
      0x3fe < (uVar29 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35) &&
      0xffffffffffffe < uVar29 - 1) {
    uVar29 = FUN_0000501c();
  }
  DAT_000661f0 = uVar24;
  DAT_000661f8 = uVar26;
  DAT_00066200 = uVar27;
  DAT_00066208 = uVar28;
  DAT_00066210 = uVar29;
  DAT_00066239 = uVar2;
  DAT_00066240 = uVar30;
  iVar3 = FUN_0002aa48(2,0x10,0,0);
  if (iVar3 == 0) {
LAB_000054c0:
    uVar6 = _objc_alloc(&objc::class_t::DIOverlayWindow);
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_bounds();
    lVar5 = objcMsg_initWithFrame_(uVar6);
    _objc_release(uVar7);
  }
  else {
    lVar5 = _objc_retain(uVar4);
    if (lVar5 == 0) {
LAB_0000524c:
      objcMsg_sharedApplication(&_OBJC_CLASS___UIApplication);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      uVar7 = _NSSelectorFromString(&cf_windowSceneManager);
      uVar8 = _NSSelectorFromString(&cf_embeddedDisplayWindowScene);
      uVar20 = _objc_opt_respondsToSelector(uVar6,uVar7);
      if ((uVar20 & 1) == 0) {
LAB_0000530c:
        uStack_118 = 0;
        local_120 = 0;
        uStack_108 = 0;
        uStack_110 = 0;
        lStack_138 = 0;
        local_140 = 0;
        uStack_128 = 0;
        local_130 = (long *)0x0;
        objcMsg_connectedScenes(uVar6);
        auVar31 = _objc_retainAutoreleasedReturnValue();
        uVar7 = auVar31._0_8_;
        lVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar7,auVar31._8_8_,&local_140,auStack_100,0x10);
        if (lVar9 == 0) {
          lVar14 = 0;
          lVar23 = 0;
        }
        else {
          lVar14 = 0;
          lVar23 = 0;
          lVar19 = *local_130;
          do {
            lVar22 = 0;
            do {
              if (*local_130 != lVar19) {
                _objc_enumerationMutation(uVar7);
              }
              uVar12 = *(undefined8 *)(lStack_138 + lVar22 * 8);
              uVar8 = _objc_opt_class(&_OBJC_CLASS___UIWindowScene);
              auVar31 = _objc_opt_isKindOfClass(uVar12,uVar8);
              uVar8 = auVar31._8_8_;
              if ((auVar31 & (undefined  [16])0x1) != (undefined  [16])0x0) {
                lVar10 = _objc_retain(uVar12);
                _objc_opt_class();
                _NSStringFromClass();
                auVar31 = _objc_retainAutoreleasedReturnValue();
                uVar20 = objcMsg_isEqualToString_(auVar31._0_8_,auVar31._8_8_,&cf_SBWindowScene);
                _objc_release(auVar31._0_8_);
                if ((uVar20 & 1) != 0) {
                  _objc_release(uVar7);
                  goto LAB_0000546c;
                }
                if (lVar14 == 0) {
                  lVar14 = objcMsg_activationState(lVar10);
                  if (lVar14 == 0) {
                    lVar14 = _objc_retain(lVar10);
                  }
                  else {
                    lVar14 = 0;
                  }
                }
                if (lVar23 == 0) {
                  lVar23 = _objc_retain(lVar10);
                }
                _objc_release(lVar10);
                uVar8 = extraout_x1;
              }
              lVar22 = lVar22 + 1;
            } while (lVar9 != lVar22);
            lVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar7,uVar8,&local_140,auStack_100,0x10);
          } while (lVar9 != 0);
        }
        _objc_release(uVar7);
        lVar10 = lVar23;
        if (lVar14 != 0) {
          lVar10 = lVar14;
        }
        lVar10 = _objc_retain(lVar10);
LAB_0000546c:
        _objc_release(lVar23);
        _objc_release(lVar14);
      }
      else {
        _objc_msgSend(uVar6,uVar7);
        lVar9 = _objc_retainAutoreleasedReturnValue();
        if ((lVar9 == 0) || (uVar20 = _objc_opt_respondsToSelector(lVar9,uVar8), (uVar20 & 1) == 0))
        {
LAB_00005304:
          _objc_release(lVar9);
          goto LAB_0000530c;
        }
        _objc_msgSend(lVar9,uVar8);
        lVar10 = _objc_retainAutoreleasedReturnValue();
        uVar7 = _objc_opt_class(&_OBJC_CLASS___UIWindowScene);
        uVar20 = _objc_opt_isKindOfClass(lVar10,uVar7);
        if ((uVar20 & 1) == 0) {
          _objc_release(lVar10);
          goto LAB_00005304;
        }
        _objc_release(lVar9);
      }
      _objc_release(uVar6);
      _objc_release(lVar5);
      if (lVar10 == 0) goto LAB_000054c0;
    }
    else {
      uVar6 = _objc_opt_class(&_OBJC_CLASS___UIWindowScene);
      uVar20 = _objc_opt_isKindOfClass(lVar5,uVar6);
      lVar10 = lVar5;
      if ((uVar20 & 1) == 0) goto LAB_0000524c;
    }
    auVar31 = _objc_alloc(&objc::class_t::DIOverlayWindow);
    lVar5 = objcMsg_initWithWindowScene_(auVar31._0_8_,auVar31._8_8_,lVar10);
    _objc_release(lVar10);
    if (lVar5 == 0) goto LAB_000054c0;
  }
  lVar10 = _DIBubbleDismissModeValue();
  DAT_000661e0 = lVar10;
  objcMsg_setWindowLevel_(0x409f400000000000,lVar5);
  objcMsg_setHidden_(lVar5,extraout_x1_00,0);
  ppuVar1 = (undefined **)0x0;
  if (lVar10 != 1) {
    ppuVar1 = &PTR___NSConcreteGlobalBlock_000507c0;
  }
  objcMsg_setPassThroughOutsideBubble_(lVar5,extraout_x1_01,lVar10 == 1);
  objcMsg_setOnTapOutside_(lVar5,extraout_x1_02,ppuVar1);
  objcMsg_setOnLayout_(lVar5,extraout_x1_03,&PTR___NSConcreteGlobalBlock_000507e0);
  _objc_storeStrong(&DAT_000661b0,lVar5);
  _objc_alloc(&objc::class_t::DIBubbleView);
  auVar31 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  IVar11 = auVar31._0_8_;
  objcMsg_setOnSwipeUpDismiss_(IVar11,auVar31._8_8_,&PTR___NSConcreteGlobalBlock_00050800);
  objcMsg_setOnPreferredSizeChanged_(IVar11,extraout_x1_04,&PTR___NSConcreteGlobalBlock_00050820);
  auVar31 = _DIHeaderStyleValue();
  objcMsg_setHeaderStyle_(IVar11,auVar31._8_8_,auVar31._0_8_);
  auVar31 = _DIActiveToolsMask();
  uVar20 = auVar31._0_8_;
  uVar18 = auVar31._0_4_;
  uVar24 = uVar20 >> 1 & 1;
  DAT_000660c8 = uVar20;
  objcMsg_setWeatherVisible_(IVar11,auVar31._8_8_,uVar18 & 1);
  objcMsg_setNetworkSpeedVisible_(IVar11,extraout_x1_05,uVar24);
  objcMsg_setSystemToolsMask_(IVar11,extraout_x1_06,uVar20);
  if ((auVar31 & (undefined  [16])0x1) != (undefined  [16])0x0) {
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    uVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_latestSnapshot();
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_updateWeatherSnapshot_(IVar11,auVar32._8_8_,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar6);
  }
  objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
  uVar6 = _objc_retainAutoreleasedReturnValue();
  iVar3 = _DIHolidayCountdownEnabled();
  if (iVar3 == 0) {
    auVar32._8_8_ = 0;
    auVar32._0_8_ = extraout_x1_07;
    auVar32 = auVar32 << 0x40;
  }
  else {
    objcMsg_currentCountdowns(uVar6);
    auVar32 = _objc_retainAutoreleasedReturnValue();
  }
  uVar7 = auVar32._0_8_;
  objcMsg_updateHolidayCountdowns_(IVar11,auVar32._8_8_,uVar7);
  iVar3 = _DIHolidayCountdownEnabled();
  uVar29 = extraout_x1_08;
  if (iVar3 == 0) {
LAB_000056a8:
    auVar34._8_8_ = 0;
    auVar34._0_8_ = uVar29;
    auVar34 = auVar34 << 0x40;
  }
  else {
    auVar32 = objcMsg_count(uVar7);
    uVar29 = auVar32._8_8_;
    if (auVar32._0_8_ != 0) goto LAB_000056a8;
    auVar34 = objcMsg_isFetching(uVar6);
  }
  objcMsg_setHolidayLoading_(IVar11,auVar34._8_8_,auVar34._0_8_);
  _objc_storeStrong(&DAT_000661b8,IVar11);
  if ((auVar31 & (undefined  [16])0xffc) == (undefined  [16])0x0) {
    objcMsg_stop();
    lVar10 = 0;
    uVar8 = extraout_x1_14;
  }
  else {
    uVar8 = extraout_x1_09;
    if (DAT_000661c8 == 0) {
      lVar9 = _objc_alloc_init(&objc::class_t::DISystemMonitor);
      lVar10 = DAT_000661c8;
      DAT_000661c8 = lVar9;
      _objc_release(lVar10);
      objcMsg_setOnAsyncUpdate_(DAT_000661c8,extraout_x1_10,&PTR___NSConcreteGlobalBlock_00050840);
      uVar8 = extraout_x1_11;
    }
    objcMsg_startWithMask_(DAT_000661c8,uVar8,uVar20);
    objcMsg_sampleWithMask_forceStatic_(DAT_000661c8,extraout_x1_12,uVar20,1);
    auVar31 = _objc_retainAutoreleasedReturnValue();
    lVar10 = auVar31._0_8_;
    objcMsg_updateSystemSnapshot_(IVar11,auVar31._8_8_,lVar10);
    uVar8 = extraout_x1_13;
  }
  objcMsg_presentBubble_(lVar5,uVar8,IVar11);
  FUN_00004c00();
  CVar33 = objcMsg_preferredSize(IVar11,extraout_x1_15);
  FUN_00004a18(uVar20,CVar33.field1_0x8);
  auVar31 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_Sb);
  uVar8 = _objc_retainAutoreleasedReturnValue();
  _DIWeatherLog();
  _objc_release(uVar8);
  _objc_release(auVar31._0_8_);
  uVar8 = extraout_x1_16;
  if (lVar10 != 0) {
    uVar12 = _objc_retain(lVar10);
    objcMsg_array(&_OBJC_CLASS___NSMutableArray);
    auVar31 = _objc_retainAutoreleasedReturnValue();
    uVar8 = auVar31._8_8_;
    uVar13 = auVar31._0_8_;
    if ((uVar18 >> 2 & 1) != 0) {
      iVar3 = objcMsg_isExternalConnected(uVar12);
      objcMsg_chargingText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      if (iVar3 == 0) {
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_EQ5u_);
        auVar32 = _objc_retainAutoreleasedReturnValue();
        uVar8 = auVar32._0_8_;
        objcMsg_addObject_(uVar13,auVar32._8_8_,uVar8);
      }
      else {
        objcMsg_chargingModeText(uVar12);
        uVar8 = _objc_retainAutoreleasedReturnValue();
        objcMsg_chargingActualWattsText(uVar12);
        uVar15 = _objc_retainAutoreleasedReturnValue();
        objcMsg_chargingVoltageText(uVar12);
        auVar32 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar32._8_8_,&cf_EQ5u_);
        auVar34 = _objc_retainAutoreleasedReturnValue();
        objcMsg_addObject_(uVar13,auVar34._8_8_,auVar34._0_8_);
        _objc_release(auVar34._0_8_);
        _objc_release(auVar32._0_8_);
        _objc_release(uVar15);
      }
      _objc_release(uVar8);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_20;
    }
    if ((uVar18 >> 3 & 1) != 0) {
      objcMsg_batteryLevelText(uVar12);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryHealthText(uVar12);
      uVar15 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryTempText(uVar12);
      uVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCycleText(uVar12);
      uVar21 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCurrentText(uVar12);
      uVar16 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryRemainText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_5u_l_);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      _objc_release(uVar16);
      _objc_release(uVar21);
      _objc_release(uVar17);
      _objc_release(uVar15);
      _objc_release(uVar8);
      uVar8 = extraout_x1_21;
    }
    if ((uVar18 >> 4 & 1) != 0) {
      objcMsg_bluetoothDevices(uVar12);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      lVar9 = objcMsg_count();
      _objc_release(uVar8);
      if (lVar9 == 0) {
        objcMsg_addObject_(uVar13,extraout_x1_22,&cf_Yr_);
        uVar8 = extraout_x1_26;
      }
      else {
        objcMsg_array(&_OBJC_CLASS___NSMutableArray);
        uVar8 = _objc_retainAutoreleasedReturnValue();
        lStack_138 = 0;
        local_140 = 0;
        uStack_128 = 0;
        local_130 = (long *)0x0;
        uStack_118 = 0;
        local_120 = 0;
        uStack_108 = 0;
        uStack_110 = 0;
        objcMsg_bluetoothDevices(uVar12);
        auVar31 = _objc_retainAutoreleasedReturnValue();
        uVar15 = auVar31._0_8_;
        lVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar15,auVar31._8_8_,&local_140,auStack_100,0x10);
        if (lVar9 != 0) {
          lVar14 = *local_130;
          do {
            lVar23 = 0;
            do {
              if (*local_130 != lVar14) {
                _objc_enumerationMutation(uVar15);
              }
              uVar21 = *(undefined8 *)(lStack_138 + lVar23 * 8);
              objcMsg_name(uVar21);
              uVar17 = _objc_retainAutoreleasedReturnValue();
              objcMsg_percentText(uVar21);
              auVar31 = _objc_retainAutoreleasedReturnValue();
              objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf______);
              auVar32 = _objc_retainAutoreleasedReturnValue();
              objcMsg_addObject_(uVar8,auVar32._8_8_,auVar32._0_8_);
              _objc_release(auVar32._0_8_);
              _objc_release(auVar31._0_8_);
              _objc_release(uVar17);
              lVar23 = lVar23 + 1;
            } while (lVar9 != lVar23);
            lVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar15,extraout_x1_23,&local_140,auStack_100,0x10);
          } while (lVar9 != 0);
        }
        _objc_release(uVar15);
        objcMsg_componentsJoinedByString_(uVar8,extraout_x1_24,&cf__);
        auVar31 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_Yr_);
        auVar32 = _objc_retainAutoreleasedReturnValue();
        objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
        _objc_release(auVar32._0_8_);
        _objc_release(auVar31._0_8_);
        _objc_release(uVar8);
        uVar8 = extraout_x1_25;
      }
    }
    if ((uVar18 >> 5 & 1) != 0) {
      objcMsg_cpuText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_CPU___);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_27;
    }
    if ((uVar18 >> 6 & 1) != 0) {
      objcMsg_memoryText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_QX__);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_28;
    }
    if ((uVar18 >> 7 & 1) != 0) {
      objcMsg_storageText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_X_P_);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_29;
    }
    if ((uVar18 >> 8 & 1) != 0) {
      objcMsg_thermalText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf__nc_);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_30;
    }
    if ((uVar18 >> 9 & 1) != 0) {
      objcMsg_networkIPText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_IP___);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_31;
    }
    if ((uVar18 >> 0xb & 1) != 0) {
      objcMsg_stepsText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_ekpe_);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_32;
    }
    if ((uVar18 >> 10 & 1) != 0) {
      objcMsg_uptimeText(uVar12);
      auVar31 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_L_);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar13,auVar32._8_8_,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(auVar31._0_8_);
      uVar8 = extraout_x1_17;
    }
    objcMsg_componentsJoinedByString_(uVar13,uVar8,&cf__);
    uVar8 = _objc_retainAutoreleasedReturnValue();
    _objc_release(uVar13);
    _objc_release(uVar12);
    auVar31 = objcMsg_length(uVar8);
    if (auVar31._0_8_ != 0) {
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar31._8_8_,&cf_llY_gq);
      uVar12 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar12);
    }
    _objc_release(uVar8);
    uVar8 = extraout_x1_18;
  }
  if (DAT_000661c0 == 0) {
    auVar31 = _objc_alloc(&objc::class_t::DIInfoProvider);
    lVar14 = objcMsg_initWithUpdateBlock_(auVar31._0_8_,auVar31._8_8_,&PTR___NSConcreteGlobalBlock_00050880);
    lVar9 = DAT_000661c0;
    DAT_000661c0 = lVar14;
    _objc_release(lVar9);
    uVar8 = extraout_x1_19;
  }
  objcMsg_setNetworkSpeedEnabled_(DAT_000661c0,uVar8,uVar24);
  objcMsg_start(DAT_000661c0);
  objcMsg_presentAnimated(IVar11);
  objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
  uVar8 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bubbleDidShow();
  _objc_release(uVar8);
  objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
  auVar31 = _objc_retainAutoreleasedReturnValue();
  objcMsg_refreshIfNeededWithReason_(auVar31._0_8_,auVar31._8_8_,&cf_Sb);
  _objc_release(auVar31._0_8_);
  _objc_release(lVar10);
  _objc_release(uVar7);
  _objc_release(uVar6);
  _objc_release(IVar11);
  _objc_release(lVar5);
LAB_000059bc:
  _objc_release(uVar4);
  _objc_release(uVar4);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_80) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x6118  FUN_00006118 ---- */
undefined  [16]
FUN_00006118(undefined param_1 [16],undefined8 param_2,undefined8 param_3,undefined8 param_4)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  long lVar4;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 uVar5;
  long lVar6;
  long lVar7;
  long lVar8;
  long lVar9;
  double dVar10;
  double dVar11;
  double dVar12;
  ulong uVar13;
  undefined auVar14 [16];
  undefined8 local_220;
  long lStack_218;
  long *local_210;
  undefined8 uStack_208;
  undefined8 local_200;
  undefined8 uStack_1f8;
  undefined8 uStack_1f0;
  undefined8 uStack_1e8;
  undefined8 local_1e0;
  long lStack_1d8;
  long *local_1d0;
  undefined8 uStack_1c8;
  undefined8 local_1c0;
  undefined8 uStack_1b8;
  undefined8 uStack_1b0;
  undefined8 uStack_1a8;
  undefined auStack_198 [128];
  undefined auStack_118 [128];
  long local_98;
  
  local_98 = *(long *)PTR____stack_chk_guard_00050260;
  lStack_1d8 = 0;
  local_1e0 = 0;
  uStack_1c8 = 0;
  local_1d0 = (long *)0x0;
  uStack_1b8 = 0;
  local_1c0 = 0;
  uStack_1a8 = 0;
  uStack_1b0 = 0;
  objcMsg_sharedApplication(&_OBJC_CLASS___UIApplication);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_connectedScenes();
  uVar2 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar1);
  lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar2,extraout_x1,&local_1e0,auStack_118,0x10);
  if (lVar3 != 0) {
    lVar6 = *local_1d0;
    do {
      lVar7 = 0;
      do {
        if (*local_1d0 != lVar6) {
          _objc_enumerationMutation(uVar2);
        }
        uVar5 = *(undefined8 *)(lStack_1d8 + lVar7 * 8);
        uVar1 = _objc_opt_class(&_OBJC_CLASS___UIWindowScene);
        auVar14 = _objc_opt_isKindOfClass(uVar5,uVar1);
        uVar1 = auVar14._8_8_;
        if ((auVar14 & (undefined  [16])0x1) != (undefined  [16])0x0) {
          uStack_1f8 = 0;
          local_200 = 0;
          uStack_1e8 = 0;
          uStack_1f0 = 0;
          lStack_218 = 0;
          local_220 = 0;
          uStack_208 = 0;
          local_210 = (long *)0x0;
          objcMsg_windows(uVar5);
          auVar14 = _objc_retainAutoreleasedReturnValue();
          uVar1 = auVar14._0_8_;
          lVar4 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar14._8_8_,&local_220,auStack_198,0x10);
          if (lVar4 != 0) {
            lVar8 = *local_210;
            do {
              lVar9 = 0;
              do {
                if (*local_210 != lVar8) {
                  _objc_enumerationMutation(uVar1);
                }
                dVar10 = (double)objcMsg_safeAreaInsets(*(undefined8 *)(lStack_218 + lVar9 * 8));
                if (0.0 < dVar10) {
                  uVar13 = NEON_fminnm(dVar10,0x404d800000000000);
                  _objc_release(uVar1);
                  _objc_release(uVar2);
                  goto LAB_000063a8;
                }
                lVar9 = lVar9 + 1;
              } while (lVar4 != lVar9);
              lVar4 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_00,&local_220,auStack_198,0x10);
            } while (lVar4 != 0);
          }
          _objc_release(uVar1);
          uVar1 = extraout_x1_01;
        }
        lVar7 = lVar7 + 1;
      } while (lVar7 != lVar3);
      lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar2,uVar1,&local_1e0,auStack_118,0x10);
    } while (lVar3 != 0);
  }
  _objc_release(uVar2);
  objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  uVar2 = objcMsg_bounds();
  _objc_release(uVar1);
  dVar10 = (double)_CGRectGetWidth(uVar2,param_2,param_3,param_4);
  dVar11 = (double)_CGRectGetHeight(uVar2,param_2,param_3,param_4);
  if (dVar11 <= dVar10) {
    dVar10 = dVar11;
  }
  dVar12 = (double)_CGRectGetWidth(uVar2,param_2,param_3,param_4);
  dVar11 = (double)_CGRectGetHeight(uVar2,param_2,param_3,param_4);
  if (dVar11 <= dVar12) {
    dVar11 = dVar12;
  }
  uVar13 = 0x4047800000000000;
  if (dVar11 < 812.0 || dVar10 < 375.0) {
    uVar13 = 0x4034000000000000;
  }
LAB_000063a8:
  if (*(long *)PTR____stack_chk_guard_00050260 == local_98) {
    auVar14._8_8_ = 0;
    auVar14._0_8_ = uVar13;
    return auVar14;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x63f4  FUN_000063f4 ---- */
void FUN_000063f4(ulong param_1)

{
  long lVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined auVar4 [16];
  undefined *local_60;
  undefined8 local_58;
  code *local_50;
  undefined *puStack_48;
  undefined8 local_40;
  undefined8 local_38;
  
  lVar1 = _objc_retain(DAT_000661b0);
  if (lVar1 != 0) {
    objcMsg_stop(DAT_000661c0);
    objcMsg_stop(DAT_000661c8);
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_bubbleDidHide();
    _objc_release(uVar2);
    uVar2 = DAT_000661b0;
    DAT_000661b0 = 0;
    _objc_release(uVar2);
    uVar2 = DAT_000661b8;
    DAT_000661b8 = 0;
    _objc_release(uVar2);
    objcMsg_setOnTapOutside_(lVar1,extraout_x1,0);
    objcMsg_setOnLayout_(lVar1,extraout_x1_00,0);
    objcMsg_setUserInteractionEnabled_(lVar1,extraout_x1_01,0);
    objcMsg_bubbleView(lVar1);
    auVar4 = _objc_retainAutoreleasedReturnValue();
    lVar3 = auVar4._0_8_;
    objcMsg_setOnSwipeUpDismiss_(lVar3,auVar4._8_8_,0);
    objcMsg_setOnPreferredSizeChanged_(lVar3,extraout_x1_02,0);
    if ((lVar3 == 0) || ((param_1 & 1) == 0)) {
      objcMsg_removeFromSuperview(lVar3);
      objcMsg_setBubbleView_(lVar1,extraout_x1_03,0);
      objcMsg_setHidden_(lVar1,extraout_x1_04,1);
    }
    else {
      local_60 = PTR___NSConcreteStackBlock_00050238;
      local_58 = 0xc2000000;
      local_50 = FUN_00006578;
      puStack_48 = &DAT_00050770;
      uVar2 = _objc_retain(lVar3);
      local_40 = uVar2;
      auVar4 = _objc_retain(lVar1);
      local_38 = auVar4._0_8_;
      objcMsg_dismissAnimatedWithCompletion_(uVar2,auVar4._8_8_,&local_60);
      _objc_release(local_38);
      _objc_release(local_40);
    }
    _objc_release(lVar3);
  }
  _objc_release(lVar1);
  return;
}

/* ---- 0x6578  FUN_00006578 ---- */
void FUN_00006578(long param_1)

{
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  
  objcMsg_removeFromSuperview(*(undefined8 *)(param_1 + 0x20));
  objcMsg_setBubbleView_(*(undefined8 *)(param_1 + 0x28),extraout_x1,0);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + 0x28),extraout_x1_00,1);
  return;
}

/* ---- 0x65b0  FUN_000065b0 ---- */
void FUN_000065b0(undefined8 param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  return;
}

/* ---- 0x65d8  FUN_000065d8 ---- */
void FUN_000065d8(long param_1)

{
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x6600  thunk_FUN_00006608 ---- */
void thunk_FUN_00006608(void)

{
  undefined *puStack_38;
  undefined8 uStack_30;
  code *pcStack_28;
  undefined *puStack_20;
  undefined uStack_18;
  
  uStack_18 = FUN_00004ea4();
  puStack_38 = PTR___NSConcreteStackBlock_00050238;
  uStack_30 = 0xc0000000;
  pcStack_28 = FUN_00006664;
  puStack_20 = &DAT_000507a0;
  _dispatch_async(PTR___dispatch_main_q_00050270,&puStack_38);
  return;
}

/* ---- 0x6604  thunk_FUN_00006608 ---- */
void thunk_FUN_00006608(void)

{
  undefined *puStack_38;
  undefined8 uStack_30;
  code *pcStack_28;
  undefined *puStack_20;
  undefined uStack_18;
  
  uStack_18 = FUN_00004ea4();
  puStack_38 = PTR___NSConcreteStackBlock_00050238;
  uStack_30 = 0xc0000000;
  pcStack_28 = FUN_00006664;
  puStack_20 = &DAT_000507a0;
  _dispatch_async(PTR___dispatch_main_q_00050270,&puStack_38);
  return;
}

/* ---- 0x6608  FUN_00006608 ---- */
void FUN_00006608(void)

{
  undefined *local_38;
  undefined8 local_30;
  code *local_28;
  undefined *puStack_20;
  undefined local_18;
  
  local_18 = FUN_00004ea4();
  local_38 = PTR___NSConcreteStackBlock_00050238;
  local_30 = 0xc0000000;
  local_28 = FUN_00006664;
  puStack_20 = &DAT_000507a0;
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_38);
  return;
}

/* ---- 0x6664  FUN_00006664 ---- */
void FUN_00006664(long param_1)

{
  char cVar1;
  undefined auVar2 [16];
  
  cVar1 = DAT_000661e8;
  DAT_000661e8 = *(undefined *)(param_1 + 0x20);
  objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLockedOrBlanked_(auVar2._0_8_,auVar2._8_8_,*(undefined *)(param_1 + 0x20));
  _objc_release(auVar2._0_8_);
  objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLockedOrBlanked_(auVar2._0_8_,auVar2._8_8_,*(undefined *)(param_1 + 0x20));
  _objc_release(auVar2._0_8_);
  if (*(char *)(param_1 + 0x20) != '\0') {
    FUN_000063f4(0);
    return;
  }
  if (cVar1 != '\0') {
    objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
    auVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_refreshIfNeededWithReason_(auVar2._0_8_,auVar2._8_8_,&cf_NO_);
    _objc_release(auVar2._0_8_);
    objcMsg_sharedProvider(&objc::class_t::DIHolidayProvider);
    auVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_refreshIfNeededWithReason_(auVar2._0_8_,auVar2._8_8_,&cf_NO_);
    _objc_release(auVar2._0_8_);
    return;
  }
  return;
}

/* ---- 0x6774  _DIWeatherLogClear ---- */
void _DIWeatherLogClear(void)

{
  _DIWeatherLogClear();
  return;
}

/* ---- 0x6778  FUN_00006778 ---- */
void FUN_00006778(void)

{
  FUN_000063f4(1);
  return;
}

/* ---- 0x6780  thunk_FUN_00004c00 ---- */
void thunk_FUN_00004c00(void)

{
  FUN_00004c00();
  return;
}

/* ---- 0x6784  FUN_00006784 ---- */
void FUN_00006784(void)

{
  FUN_000063f4(1);
  return;
}

/* ---- 0x678c  thunk_FUN_00004c00 ---- */
void thunk_FUN_00004c00(void)

{
  FUN_00004c00();
  return;
}

/* ---- 0x6790  FUN_00006790 ---- */
void FUN_00006790(undefined8 param_1,undefined8 param_2)

{
  undefined auVar1 [16];
  
  auVar1 = _objc_retain(param_2);
  if ((DAT_000661b8 != 0) && (((ushort)DAT_000660c8 & 0xffc) != 0)) {
    objcMsg_updateSystemSnapshot_(DAT_000661b8,auVar1._8_8_,auVar1._0_8_);
  }
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x67dc  FUN_000067dc ---- */
void FUN_000067dc(undefined8 param_1,undefined8 param_2,undefined8 param_3,undefined8 param_4,
                 undefined8 param_5)

{
  undefined auVar1 [16];
  
  objcMsg_updateDateLine_timeLine_uploadLine_downloadLine_(DAT_000661b8,param_2,param_2,param_3,param_4,param_5);
  if ((DAT_000661b8 != 0 && DAT_000661c8 != 0) && ((DAT_000660c8 & 0xffc) != 0)) {
    objcMsg_sampleWithMask_forceStatic_();
    auVar1 = _objc_retainAutoreleasedReturnValue();
    objcMsg_updateSystemSnapshot_(DAT_000661b8,auVar1._8_8_,auVar1._0_8_);
    _objc_release(auVar1._0_8_);
    return;
  }
  return;
}

/* ---- 0x6868  _DIEnabled ---- */
/* WARNING: Globals starting with '_' overlap smaller symbols at the same address */

ulong _DIEnabled(void)

{
  ulong uVar1;
  
  if (DAT_00066260 == 0) {
    uVar1 = FUN_000068b8();
    DAT_000660d8 = (int)uVar1;
    DAT_00066260 = 1;
  }
  else {
    uVar1 = (ulong)(DAT_000660d8 != 0);
  }
  return uVar1;
}

/* ---- 0x68b8  FUN_000068b8 ---- */
bool FUN_000068b8(void)

{
  bool bVar1;
  int iVar2;
  undefined8 uVar3;
  long local_30;
  undefined4 local_24;
  
  local_24 = 0;
  uVar3 = objcMsg_UTF8String(&cf_com_zhuifeng_dateinfo_disabled);
  iVar2 = _notify_register_check(uVar3,&local_24);
  if (iVar2 == 0) {
    local_30 = 0;
    iVar2 = _notify_get_state(local_24,&local_30);
    _notify_cancel(local_24);
    bVar1 = iVar2 != 0 || local_30 != 1;
  }
  else {
    bVar1 = true;
  }
  return bVar1;
}

/* ---- 0x6928  _DIAvoidActivity ---- */
bool _DIAvoidActivity(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue(&cf_AvoidActivity,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 == '\0' || iVar1 != 0;
}

/* ---- 0x6980  _DIBubbleDismissModeValue ---- */
bool _DIBubbleDismissModeValue(void)

{
  bool bVar1;
  int iVar2;
  long lVar3;
  undefined8 uVar4;
  ulong uVar5;
  long lVar6;
  undefined auVar7 [16];
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar3 = _CFPreferencesCopyAppValue(&cf_BubbleDismissMode,&cf_com_zhuifeng_dateinfo);
  if (lVar3 == 0) {
    bVar1 = false;
  }
  else {
    uVar4 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
    uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
    if ((uVar5 & 1) == 0) {
      uVar4 = _objc_opt_class(&_OBJC_CLASS___NSString);
      uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
      if ((uVar5 & 1) == 0) {
        bVar1 = false;
      }
      else {
        objcMsg_lowercaseString(lVar3);
        auVar7 = _objc_retainAutoreleasedReturnValue();
        uVar4 = auVar7._0_8_;
        auVar7 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_swipe);
        if ((((auVar7 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
            (auVar7 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_swipeup),
            (auVar7 & (undefined  [16])0x1) == (undefined  [16])0x0)) &&
           (iVar2 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_1), iVar2 == 0)) {
          bVar1 = false;
        }
        else {
          bVar1 = true;
        }
        _objc_release(uVar4);
      }
    }
    else {
      lVar6 = objcMsg_integerValue(lVar3);
      bVar1 = lVar6 == 1;
    }
    _objc_release(lVar3);
  }
  return bVar1;
}

/* ---- 0x6a90  _DIHeaderStyleValue ---- */
bool _DIHeaderStyleValue(void)

{
  bool bVar1;
  long lVar2;
  ulong uVar3;
  long lVar4;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar2 = _CFPreferencesCopyAppValue(&cf_HeaderStyle,&cf_com_zhuifeng_dateinfo);
  if (lVar2 == 0) {
    bVar1 = false;
  }
  else {
    uVar3 = _objc_opt_respondsToSelector(lVar2,"integerValue");
    if ((uVar3 & 1) == 0) {
      bVar1 = false;
    }
    else {
      lVar4 = objcMsg_integerValue(lVar2);
      bVar1 = lVar4 == 1;
    }
    _objc_release(lVar2);
  }
  return bVar1;
}

/* ---- 0x6b0c  _DIWeatherEnabled ---- */
bool _DIWeatherEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue(&cf_WeatherEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 == '\0' || iVar1 != 0;
}

/* ---- 0x6b64  _DIActiveToolsMask ---- */
ulong _DIActiveToolsMask(void)

{
  ulong uVar1;
  int iVar2;
  ulong uVar3;
  char local_2c;
  char local_2b;
  char local_2a;
  char local_29;
  char local_28;
  char local_27;
  char local_26;
  char local_25;
  char local_24;
  char local_23;
  char local_22;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_2c = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue(&cf_WeatherEnabled,&cf_com_zhuifeng_dateinfo,&local_2c);
  uVar3 = (ulong)(local_2c == '\0' || iVar2 != 0);
  local_2b = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_NetworkSpeedEnabled,&cf_com_zhuifeng_dateinfo,&local_2b);
  uVar1 = uVar3 | 2;
  if (iVar2 == 0 && local_2b != '\0') {
    uVar1 = uVar3;
  }
  local_2a = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_ChargingInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_2a);
  uVar3 = uVar1 | 4;
  if (iVar2 == 0 || local_2a == '\0') {
    uVar3 = uVar1;
  }
  local_29 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_BatteryInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_29);
  uVar1 = uVar3 | 8;
  if (iVar2 == 0 || local_29 == '\0') {
    uVar1 = uVar3;
  }
  local_28 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_BluetoothBatteryEnabled,&cf_com_zhuifeng_dateinfo,&local_28);
  uVar3 = uVar1 | 0x10;
  if (iVar2 == 0 || local_28 == '\0') {
    uVar3 = uVar1;
  }
  local_27 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue(&cf_CPUInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_27);
  uVar1 = uVar3 | 0x20;
  if (iVar2 == 0 || local_27 == '\0') {
    uVar1 = uVar3;
  }
  local_26 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_MemoryInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_26);
  uVar3 = uVar1 | 0x40;
  if (iVar2 == 0 || local_26 == '\0') {
    uVar3 = uVar1;
  }
  local_25 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_StorageInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_25);
  uVar1 = uVar3 | 0x80;
  if (iVar2 == 0 || local_25 == '\0') {
    uVar1 = uVar3;
  }
  local_24 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_ThermalInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_24);
  uVar3 = uVar1 | 0x100;
  if (iVar2 == 0 || local_24 == '\0') {
    uVar3 = uVar1;
  }
  local_23 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_NetworkIPInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_23);
  uVar1 = uVar3 | 0x200;
  if (iVar2 == 0 || local_23 == '\0') {
    uVar1 = uVar3;
  }
  local_22 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue
                    (&cf_UptimeInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_22);
  uVar3 = uVar1 | 0x400;
  if (iVar2 == 0 || local_22 == '\0') {
    uVar3 = uVar1;
  }
  local_21 = '\0';
  iVar2 = _CFPreferencesGetAppBooleanValue(&cf_StepsInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21)
  ;
  uVar1 = uVar3 | 0x800;
  if (iVar2 == 0 || local_21 == '\0') {
    uVar1 = uVar3;
  }
  return uVar1;
}

/* ---- 0x6da0  _DINetworkSpeedEnabled ---- */
bool _DINetworkSpeedEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_NetworkSpeedEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 == '\0' || iVar1 != 0;
}

/* ---- 0x6df8  _DIChargingInfoEnabled ---- */
bool _DIChargingInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_ChargingInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x6e50  _DIBatteryInfoEnabled ---- */
bool _DIBatteryInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_BatteryInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x6ea8  _DIBluetoothBatteryEnabled ---- */
bool _DIBluetoothBatteryEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_BluetoothBatteryEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x6f00  _DICPUInfoEnabled ---- */
bool _DICPUInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue(&cf_CPUInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x6f58  _DIMemoryInfoEnabled ---- */
bool _DIMemoryInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_MemoryInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x6fb0  _DIStorageInfoEnabled ---- */
bool _DIStorageInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_StorageInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x7008  _DIThermalInfoEnabled ---- */
bool _DIThermalInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_ThermalInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x7060  _DINetworkIPInfoEnabled ---- */
bool _DINetworkIPInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_NetworkIPInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x70b8  _DIUptimeInfoEnabled ---- */
bool _DIUptimeInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_UptimeInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x7110  _DIStepsInfoEnabled ---- */
bool _DIStepsInfoEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue(&cf_StepsInfoEnabled,&cf_com_zhuifeng_dateinfo,&local_21)
  ;
  return local_21 != '\0' && iVar1 != 0;
}

/* ---- 0x7168  _DIHolidayCountdownEnabled ---- */
bool _DIHolidayCountdownEnabled(void)

{
  int iVar1;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue
                    (&cf_HolidayCountdownEnabled,&cf_com_zhuifeng_dateinfo,&local_21);
  return local_21 == '\0' || iVar1 != 0;
}

/* ---- 0x71c0  _DIWeatherRefreshInterval ---- */
undefined  [16] _DIWeatherRefreshInterval(void)

{
  long lVar1;
  undefined8 uVar2;
  ulong uVar3;
  double dVar4;
  double dVar5;
  undefined auVar6 [16];
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar1 = _CFPreferencesCopyAppValue(&cf_WeatherRefreshInterval,&cf_com_zhuifeng_dateinfo);
  if (lVar1 == 0) {
    dVar4 = 900.0;
    goto LAB_00007260;
  }
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
  uVar3 = _objc_opt_isKindOfClass(lVar1,uVar2);
  if ((uVar3 & 1) == 0) {
    uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
    uVar3 = _objc_opt_isKindOfClass(lVar1,uVar2);
    if ((uVar3 & 1) != 0) goto LAB_00007234;
    dVar4 = 900.0;
  }
  else {
LAB_00007234:
    dVar4 = (double)objcMsg_doubleValue(lVar1);
    if (dVar4 <= 0.0) {
      dVar4 = 900.0;
    }
  }
  _objc_release(lVar1);
LAB_00007260:
  dVar5 = 300.0;
  if (300.0 <= dVar4) {
    dVar5 = dVar4;
  }
  dVar4 = 86400.0;
  if (dVar5 <= 86400.0) {
    dVar4 = dVar5;
  }
  auVar6._8_8_ = 0;
  auVar6._0_8_ = dVar4;
  return auVar6;
}

/* ---- 0x7290  _DIWeatherRefreshModeValue ---- */
bool _DIWeatherRefreshModeValue(void)

{
  bool bVar1;
  int iVar2;
  long lVar3;
  undefined8 uVar4;
  ulong uVar5;
  long lVar6;
  undefined auVar7 [16];
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar3 = _CFPreferencesCopyAppValue(&cf_WeatherRefreshMode,&cf_com_zhuifeng_dateinfo);
  if (lVar3 == 0) {
    bVar1 = false;
  }
  else {
    uVar4 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
    uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
    if ((uVar5 & 1) == 0) {
      uVar4 = _objc_opt_class(&_OBJC_CLASS___NSString);
      uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
      if ((uVar5 & 1) == 0) {
        bVar1 = false;
      }
      else {
        objcMsg_lowercaseString(lVar3);
        auVar7 = _objc_retainAutoreleasedReturnValue();
        uVar4 = auVar7._0_8_;
        auVar7 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_open);
        if ((((auVar7 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
            (auVar7 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_onopen),
            (auVar7 & (undefined  [16])0x1) == (undefined  [16])0x0)) &&
           (iVar2 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_1), iVar2 == 0)) {
          bVar1 = false;
        }
        else {
          bVar1 = true;
        }
        _objc_release(uVar4);
      }
    }
    else {
      lVar6 = objcMsg_integerValue(lVar3);
      bVar1 = lVar6 == 1;
    }
    _objc_release(lVar3);
  }
  return bVar1;
}

/* ---- 0x73a0  _DIWeatherSourceValue ---- */
bool _DIWeatherSourceValue(void)

{
  bool bVar1;
  int iVar2;
  long lVar3;
  undefined8 uVar4;
  ulong uVar5;
  long lVar6;
  undefined auVar7 [16];
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar3 = _CFPreferencesCopyAppValue(&cf_WeatherSource,&cf_com_zhuifeng_dateinfo);
  if (lVar3 == 0) {
    bVar1 = false;
  }
  else {
    uVar4 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
    uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
    if ((uVar5 & 1) == 0) {
      uVar4 = _objc_opt_class(&_OBJC_CLASS___NSString);
      uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
      if ((uVar5 & 1) == 0) {
        bVar1 = false;
      }
      else {
        objcMsg_lowercaseString(lVar3);
        auVar7 = _objc_retainAutoreleasedReturnValue();
        uVar4 = auVar7._0_8_;
        auVar7 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_caiyun);
        if (((auVar7 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
           (iVar2 = objcMsg_isEqualToString_(uVar4,auVar7._8_8_,&cf_1), iVar2 == 0)) {
          bVar1 = false;
        }
        else {
          bVar1 = true;
        }
        _objc_release(uVar4);
      }
    }
    else {
      lVar6 = objcMsg_integerValue(lVar3);
      bVar1 = lVar6 == 1;
    }
    _objc_release(lVar3);
  }
  return bVar1;
}

/* ---- 0x749c  _DICaiyunToken ---- */
void _DICaiyunToken(void)

{
  long lVar1;
  undefined8 uVar2;
  ulong uVar3;
  cfstringStruct *pcVar4;
  long lVar5;
  undefined auVar6 [16];
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar1 = _CFPreferencesCopyAppValue(&cf_CaiyunToken,&cf_com_zhuifeng_dateinfo);
  if (lVar1 == 0) {
    pcVar4 = &cf___;
    goto LAB_00007558;
  }
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
  uVar3 = _objc_opt_isKindOfClass(lVar1,uVar2);
  if ((uVar3 & 1) == 0) {
LAB_0000753c:
    pcVar4 = &cf___;
  }
  else {
    objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringByTrimmingCharactersInSet_(lVar1,auVar6._8_8_,auVar6._0_8_);
    pcVar4 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    _objc_release(auVar6._0_8_);
    lVar5 = objcMsg_length(pcVar4);
    if (lVar5 == 0) {
      _objc_release(pcVar4);
      goto LAB_0000753c;
    }
  }
  _objc_release(lVar1);
LAB_00007558:
  _objc_autoreleaseReturnValue(pcVar4);
  return;
}

/* ---- 0x756c  _DIWeatherCity ---- */
void _DIWeatherCity(void)

{
  long lVar1;
  undefined8 uVar2;
  ulong uVar3;
  cfstringStruct *pcVar4;
  long lVar5;
  undefined auVar6 [16];
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar1 = _CFPreferencesCopyAppValue(&cf_WeatherCity,&cf_com_zhuifeng_dateinfo);
  if (lVar1 == 0) {
    pcVar4 = &cf___;
    goto LAB_00007628;
  }
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
  uVar3 = _objc_opt_isKindOfClass(lVar1,uVar2);
  if ((uVar3 & 1) == 0) {
LAB_0000760c:
    pcVar4 = &cf___;
  }
  else {
    objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringByTrimmingCharactersInSet_(lVar1,auVar6._8_8_,auVar6._0_8_);
    pcVar4 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    _objc_release(auVar6._0_8_);
    lVar5 = objcMsg_length(pcVar4);
    if (lVar5 == 0) {
      _objc_release(pcVar4);
      goto LAB_0000760c;
    }
  }
  _objc_release(lVar1);
LAB_00007628:
  _objc_autoreleaseReturnValue(pcVar4);
  return;
}

/* ---- 0x763c  _DIWeatherCityCoordinate ---- */
undefined8 _DIWeatherCityCoordinate(undefined8 param_1,double *param_2,double *param_3)

{
  int iVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 uVar4;
  ulong uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  long lVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  undefined8 uVar13;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined auVar14 [16];
  double local_70;
  double local_68;
  
  uVar2 = _objc_retain();
  lVar3 = objcMsg_length();
  if (lVar3 != 0) {
    _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
    lVar3 = _CFPreferencesCopyAppValue(&cf_WeatherCityCoordForName,&cf_com_zhuifeng_dateinfo);
    if (lVar3 != 0) {
      uVar4 = _objc_opt_class(&_OBJC_CLASS___NSString);
      uVar5 = _objc_opt_isKindOfClass(lVar3,uVar4);
      if ((uVar5 & 1) != 0) {
        objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
        auVar14 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringByTrimmingCharactersInSet_(lVar3,auVar14._8_8_,auVar14._0_8_);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        _objc_release(auVar14._0_8_);
        auVar14 = objcMsg_length(uVar4);
        if ((auVar14._0_8_ != 0) && (iVar1 = objcMsg_isEqualToString_(uVar4,auVar14._8_8_,uVar2), iVar1 == 0)) {
          _objc_release(uVar4);
          _objc_release(lVar3);
          goto LAB_00007a20;
        }
        _objc_release(uVar4);
      }
      _objc_release(lVar3);
    }
    lVar3 = _CFPreferencesCopyAppValue(&cf_WeatherCityCoord,&cf_com_zhuifeng_dateinfo);
    if (lVar3 != 0) {
      uVar4 = _objc_opt_class(&_OBJC_CLASS___NSString);
      auVar14 = _objc_opt_isKindOfClass(lVar3,uVar4);
      if ((auVar14 & (undefined  [16])0x1) == (undefined  [16])0x0) {
        uVar4 = 0;
      }
      else {
        objcMsg_stringByReplacingOccurrencesOfString_withString_(lVar3,auVar14._8_8_,&cf_format_s_,&cf__);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
        auVar14 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringByTrimmingCharactersInSet_(uVar4,auVar14._8_8_,auVar14._0_8_);
        uVar6 = _objc_retainAutoreleasedReturnValue();
        _objc_release(auVar14._0_8_);
        _objc_release(uVar4);
        objcMsg_componentsSeparatedByString_(uVar6,extraout_x1,&cf__);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        lVar8 = objcMsg_count();
        if (lVar8 == 2) {
          objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
          auVar14 = _objc_retainAutoreleasedReturnValue();
          uVar9 = auVar14._0_8_;
          objcMsg_objectAtIndexedSubscript_(uVar7,auVar14._8_8_,0);
          auVar14 = _objc_retainAutoreleasedReturnValue();
          objcMsg_stringByTrimmingCharactersInSet_(auVar14._0_8_,auVar14._8_8_,uVar9);
          uVar10 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar14._0_8_);
          objcMsg_objectAtIndexedSubscript_(uVar7,extraout_x1_00,1);
          auVar14 = _objc_retainAutoreleasedReturnValue();
          objcMsg_stringByTrimmingCharactersInSet_(auVar14._0_8_,auVar14._8_8_,uVar9);
          uVar11 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar14._0_8_);
          lVar8 = objcMsg_length(uVar10);
          if ((lVar8 == 0) || (auVar14 = objcMsg_length(uVar11), auVar14._0_8_ == 0)) {
            uVar4 = 0;
          }
          else {
            objcMsg_scannerWithString_(&_OBJC_CLASS___NSScanner,auVar14._8_8_,uVar10);
            auVar14 = _objc_retainAutoreleasedReturnValue();
            uVar12 = auVar14._0_8_;
            objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,auVar14._8_8_,&cf_en_US_POSIX);
            auVar14 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setLocale_(uVar12,auVar14._8_8_,auVar14._0_8_);
            _objc_release(auVar14._0_8_);
            local_68 = 0.0;
            iVar1 = objcMsg_scanDouble_(uVar12,extraout_x1_01,&local_68);
            if ((iVar1 == 0) || (iVar1 = objcMsg_isAtEnd(uVar12), iVar1 == 0)) {
              uVar4 = 0;
            }
            else {
              uVar4 = 0;
              if (ABS(local_68) != INFINITY) {
                objcMsg_scannerWithString_(&_OBJC_CLASS___NSScanner,extraout_x1_02,uVar11);
                auVar14 = _objc_retainAutoreleasedReturnValue();
                uVar13 = auVar14._0_8_;
                objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,auVar14._8_8_,&cf_en_US_POSIX);
                auVar14 = _objc_retainAutoreleasedReturnValue();
                objcMsg_setLocale_(uVar13,auVar14._8_8_,auVar14._0_8_);
                _objc_release(auVar14._0_8_);
                local_70 = 0.0;
                iVar1 = objcMsg_scanDouble_(uVar13,extraout_x1_03,&local_70);
                if ((iVar1 == 0) || (iVar1 = objcMsg_isAtEnd(uVar13), iVar1 == 0)) {
                  uVar4 = 0;
                }
                else {
                  uVar4 = 0;
                  if ((((ABS(local_70) != INFINITY) && (uVar4 = 0, -90.0 <= local_68)) &&
                      (local_68 <= 90.0)) && ((-180.0 <= local_70 && (local_70 <= 180.0)))) {
                    if ((local_68 == 0.0) && (local_70 == 0.0)) {
                      uVar4 = 0;
                    }
                    else {
                      if (param_2 != (double *)0x0) {
                        *param_2 = local_68;
                      }
                      if (param_3 != (double *)0x0) {
                        *param_3 = local_70;
                      }
                      uVar4 = 1;
                    }
                  }
                }
                _objc_release(uVar13);
              }
            }
            _objc_release(uVar12);
          }
          _objc_release(uVar11);
          _objc_release(uVar10);
          _objc_release(uVar9);
        }
        else {
          uVar4 = 0;
        }
        _objc_release(uVar7);
        _objc_release(uVar6);
      }
      _objc_release(lVar3);
      goto LAB_00007a70;
    }
  }
LAB_00007a20:
  uVar4 = 0;
LAB_00007a70:
  _objc_release(uVar2);
  return uVar4;
}

/* ---- 0x7ac4  _DISetEnabledChangeHandler ---- */
void _DISetEnabledChangeHandler(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  
  uVar2 = objcMsg_copy();
  uVar1 = DAT_00066258;
  DAT_00066258 = uVar2;
  _objc_release(uVar1);
  return;
}

/* ---- 0x7ae8  _DIStartConfigObservation ---- */
void _DIStartConfigObservation(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  dispatch_time_t dVar3;
  undefined8 extraout_x1;
  undefined8 uVar4;
  undefined auVar5 [16];
  
  if ((DAT_00066264 & 1) != 0) {
    return;
  }
  DAT_00066264 = 1;
  objcMsg_mainBundle(&_OBJC_CLASS___NSBundle);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bundleIdentifier();
  uVar2 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar1);
  DAT_00066265 = objcMsg_isEqualToString_(uVar2,extraout_x1,&cf_com_apple_springboard);
  uVar1 = _CFNotificationCenterGetDarwinNotifyCenter();
  _CFNotificationCenterAddObserver(uVar1,0,FUN_00007c6c,&cf_com_zhuifeng_dateinfo_Changed,0,4);
  if (DAT_00066265 == '\0') {
    objcMsg_defaultCenter(&_OBJC_CLASS___NSNotificationCenter);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    uVar4 = *(undefined8 *)PTR__UIApplicationDidBecomeActiveNotification_000501f8;
    objcMsg_mainQueue(&_OBJC_CLASS___NSOperationQueue);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addObserverForName_object_queue_usingBlock_(uVar1,auVar5._8_8_,uVar4,0,auVar5._0_8_,&PTR___NSConcreteGlobalBlock_000508e0);
    _objc_unsafeClaimAutoreleasedReturnValue();
    _objc_release(auVar5._0_8_);
    _objc_release(uVar1);
  }
  else {
    FUN_00007cd4();
    _CFNotificationCenterAddObserver(uVar1,0,FUN_00007d84,&cf_com_zhuifeng_dateinfo_Respring,0,4);
    dVar3 = _dispatch_time(0,5000000000);
    _dispatch_after(dVar3,PTR___dispatch_main_q_00050270,&PTR___NSConcreteGlobalBlock_000508a0);
  }
  _objc_release(uVar2);
  return;
}

/* ---- 0x7c6c  FUN_00007c6c ---- */
void FUN_00007c6c(void)

{
  ulong uVar1;
  
  if (DAT_00066265 == '\0') {
    uVar1 = FUN_000068b8();
    DAT_000660d8 = (int)uVar1;
    DAT_00066260 = 1;
  }
  else {
    FUN_00007cd4();
    if (DAT_00066260 == 0) {
      uVar1 = 0;
    }
    else {
      uVar1 = (ulong)(DAT_000660d8 != 0);
    }
  }
  FUN_00007dc8(uVar1);
  return;
}

/* ---- 0x7cd4  FUN_00007cd4 ---- */
void FUN_00007cd4(void)

{
  int iVar1;
  undefined8 uVar2;
  uint uVar3;
  char local_21;
  
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  local_21 = '\0';
  iVar1 = _CFPreferencesGetAppBooleanValue(&cf_Enabled,&cf_com_zhuifeng_dateinfo,&local_21);
  uVar3 = (uint)(local_21 == '\0' || iVar1 != 0);
  DAT_00066260 = 1;
  DAT_000660d8 = uVar3;
  if (DAT_00066268 == 0) {
    uVar2 = objcMsg_UTF8String(&cf_com_zhuifeng_dateinfo_disabled);
    iVar1 = _notify_register_check(uVar2,&DAT_00066268);
    if (iVar1 != 0) {
      DAT_00066268 = 0;
      return;
    }
  }
  _notify_set_state(DAT_00066268,uVar3 ^ 1);
  return;
}

/* ---- 0x7d84  FUN_00007d84 ---- */
void FUN_00007d84(void)

{
  dispatch_time_t dVar1;
  
  dVar1 = _dispatch_time(0,150000000);
  _dispatch_after(dVar1,PTR___dispatch_main_q_00050270,&PTR___NSConcreteGlobalBlock_00050930);
  return;
}

/* ---- 0x7db4  thunk_FUN_00007cd4 ---- */
void thunk_FUN_00007cd4(void)

{
  FUN_00007cd4();
  return;
}

/* ---- 0x7db8  FUN_00007db8 ---- */
void FUN_00007db8(void)

{
  DAT_00066260 = 0;
  return;
}

/* ---- 0x7dc8  FUN_00007dc8 ---- */
void FUN_00007dc8(undefined param_1)

{
  long lVar1;
  undefined *local_50;
  undefined8 local_48;
  code *local_40;
  undefined *puStack_38;
  undefined8 local_30;
  undefined local_28;
  
  lVar1 = _objc_retainBlock(DAT_00066258);
  if (lVar1 != 0) {
    local_50 = PTR___NSConcreteStackBlock_00050238;
    local_48 = 0xc2000000;
    local_40 = FUN_00007e5c;
    puStack_38 = &DAT_00050900;
    local_30 = _objc_retain(lVar1);
    local_28 = param_1;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_50);
    _objc_release(local_30);
  }
  _objc_release(lVar1);
  return;
}

/* ---- 0x7e5c  FUN_00007e5c ---- */
void FUN_00007e5c(long param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00007e6c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (**(code **)(*(long *)(param_1 + 0x20) + 0x10))
            (*(long *)(param_1 + 0x20),*(undefined *)(param_1 + 0x28));
  return;
}

/* ---- 0x7e70  FUN_00007e70 ---- */
void FUN_00007e70(long param_1,long param_2)

{
  __Block_object_assign((void *)(param_1 + 0x20),*(void **)(param_2 + 0x20),7);
  return;
}

/* ---- 0x7e80  FUN_00007e80 ---- */
void FUN_00007e80(long param_1)

{
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x7e88  FUN_00007e88 ---- */
int FUN_00007e88(void)

{
  pid_t pVar1;
  int iVar2;
  
  pVar1 = _getpid();
  iVar2 = _kill(pVar1,9);
  return iVar2;
}

/* ---- 0x7ea0  _DIOrientationOfView ---- */
/* WARNING: Removing unreachable block (ram,0x00007fb4) */

undefined8 _DIOrientationOfView(void)

{
  long lVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 extraout_x1;
  double dVar5;
  double dVar6;
  double dVar7;
  double dVar8;
  double dVar9;
  undefined auVar10 [16];
  
  lVar1 = _objc_retain();
  if (lVar1 == 0) {
    uVar2 = 1;
  }
  else {
    objcMsg_window(lVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_screen();
    lVar3 = _objc_retainAutoreleasedReturnValue();
    if (lVar3 == 0) {
      objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
      uVar4 = _objc_retainAutoreleasedReturnValue();
    }
    else {
      uVar4 = _objc_retain(lVar3);
    }
    _objc_release(lVar3);
    _objc_release(uVar2);
    objcMsg_fixedCoordinateSpace(uVar4);
    auVar10 = _objc_retainAutoreleasedReturnValue();
    lVar3 = auVar10._0_8_;
    if (lVar3 == 0) {
      uVar2 = 1;
    }
    else {
      dVar7 = *(double *)(PTR__CGPointZero_00050080 + 8);
      dVar5 = (double)objcMsg_convertPoint_toCoordinateSpace_(*(undefined8 *)PTR__CGPointZero_00050080,lVar1,auVar10._8_8_,
                                   lVar3);
      dVar8 = 0.0;
      dVar6 = (double)objcMsg_convertPoint_toCoordinateSpace_(0x4059000000000000,lVar1,extraout_x1,lVar3);
      uVar2 = 1;
      if (ABS(dVar6 - dVar5) != INFINITY) {
        dVar9 = ABS(dVar8 - dVar7);
        uVar2 = 1;
        if (dVar9 != INFINITY) {
          if (dVar9 <= ABS(dVar6 - dVar5)) {
            uVar2 = 2;
            if (0.0 <= dVar6 - dVar5) {
              uVar2 = 1;
            }
          }
          else {
            uVar2 = 3;
            if (dVar8 - dVar7 < 0.0) {
              uVar2 = 4;
            }
          }
        }
      }
    }
    _objc_release(lVar3);
    _objc_release(uVar4);
  }
  _objc_release(lVar1);
  return uVar2;
}

/* ---- 0x8020  _DIOrientedScreenSize ---- */
undefined  [16]
_DIOrientedScreenSize
          (undefined param_1 [16],undefined param_2 [16],double param_3,double param_4,
          undefined8 param_5,long param_6)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  double dVar5;
  double dVar6;
  
  lVar1 = _objc_retain();
  if (lVar1 == 0) {
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar2 = _objc_retainAutoreleasedReturnValue();
  }
  else {
    uVar2 = _objc_retain(lVar1);
  }
  objcMsg_fixedCoordinateSpace();
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bounds();
  dVar5 = param_3;
  dVar6 = param_4;
  _objc_release(uVar3);
  if ((param_3 <= 0.0) || (param_4 <= 0.0)) {
    objcMsg_bounds(uVar2);
    param_3 = dVar5;
    param_4 = dVar6;
  }
  if (1 < param_6 - 3U) {
    param_4 = param_3;
  }
  _objc_release(uVar2);
  _objc_release(lVar1);
  auVar4._8_8_ = 0;
  auVar4._0_8_ = param_4;
  return auVar4;
}

/* ---- 0x80f0  _DIPointFromFixedToOriented ---- */
undefined  [16]
_DIPointFromFixedToOriented
          (double param_1,double param_2,double param_3,double param_4,long param_5)

{
  double dVar1;
  double dVar2;
  undefined auVar3 [16];
  
  dVar1 = param_1;
  if (param_5 == 3) {
    dVar1 = param_2;
  }
  dVar2 = param_4 - param_2;
  if (param_5 != 4) {
    dVar2 = dVar1;
  }
  dVar1 = param_3 - param_1;
  if (param_5 != 2) {
    dVar1 = dVar2;
  }
  auVar3._8_8_ = 0;
  auVar3._0_8_ = dVar1;
  return auVar3;
}

/* ---- 0x8120  _DIRectFromFixedToOriented ---- */
undefined  [16]
_DIRectFromFixedToOriented
          (undefined8 param_1,undefined8 param_2,undefined8 param_3,undefined8 param_4,
          double param_5,double param_6,long param_7)

{
  double dVar1;
  double dVar2;
  undefined auVar3 [16];
  
  dVar1 = (double)_CGRectGetMinX();
  dVar2 = (double)_CGRectGetMinY(param_1,param_2,param_3,param_4);
  if (param_7 == 2) {
    dVar1 = param_5 - dVar1;
    param_6 = (double)_CGRectGetMaxX(param_1,param_2,param_3,param_4);
    _CGRectGetMaxY(param_1,param_2,param_3,param_4);
    param_6 = param_5 - param_6;
  }
  else if (param_7 == 4) {
    dVar1 = param_6 - dVar2;
    _CGRectGetMaxX(param_1,param_2,param_3,param_4);
    dVar2 = (double)_CGRectGetMaxY(param_1,param_2,param_3,param_4);
    param_6 = param_6 - dVar2;
  }
  else if (param_7 == 3) {
    _CGRectGetMaxX(param_1,param_2,param_3,param_4);
    param_6 = (double)_CGRectGetMaxY(param_1,param_2,param_3,param_4);
    dVar1 = dVar2;
  }
  else {
    param_6 = (double)_CGRectGetMaxX(param_1,param_2,param_3,param_4);
    _CGRectGetMaxY(param_1,param_2,param_3,param_4);
  }
  if (param_6 <= dVar1) {
    dVar1 = param_6;
  }
  auVar3._8_8_ = 0;
  auVar3._0_8_ = dVar1;
  return auVar3;
}

/* ---- 0x82cc  _DIRectFromOrientedToFixed ---- */
undefined  [16]
_DIRectFromOrientedToFixed
          (double param_1,double param_2,double param_3,double param_4,double param_5,long param_6)

{
  double dVar1;
  undefined auVar2 [16];
  
  dVar1 = param_1;
  if (param_6 == 3) {
    dVar1 = (param_5 - param_2) - param_4;
  }
  if (param_6 != 4) {
    param_2 = dVar1;
  }
  dVar1 = (param_5 - param_1) - param_3;
  if (param_6 != 2) {
    dVar1 = param_2;
  }
  auVar2._8_8_ = 0;
  auVar2._0_8_ = dVar1;
  return auVar2;
}

/* ---- 0x9220  FUN_00009220 ---- */
void FUN_00009220(double param_1,double param_2,uint param_3)

{
  undefined *puVar1;
  bool bVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  double dVar9;
  double dVar10;
  undefined auVar11 [16];
  undefined *local_118;
  undefined8 local_110;
  code *local_108;
  undefined *puStack_100;
  undefined8 local_f8;
  undefined8 local_f0;
  double local_e8;
  undefined *local_e0;
  undefined8 local_d8;
  code *local_d0;
  undefined *puStack_c8;
  undefined8 local_c0;
  undefined8 local_b8;
  double dStack_b0;
  
  uVar8 = 0;
  if ((0.0 < param_1) && (0.0 < param_2)) {
    if ((DAT_00066298 != 0) && (ABS(DAT_00066280 - param_1) < 0.25)) {
      bVar2 = false;
      if (ABS(DAT_00066288 - param_2) < 0.25) {
        bVar2 = DAT_00066290 == param_3;
      }
      if (bVar2) {
        uVar8 = _objc_retain();
        goto LAB_000094a0;
      }
    }
    dVar9 = param_2 + 8.0;
    dVar10 = dVar9 + 4.0;
    objcMsg_bezierPathWithRoundedRect_cornerRadius_(0x4010000000000000,0x4010000000000000,param_1,param_2,param_2 * 0.5,
                 &_OBJC_CLASS___UIBezierPath);
    uVar8 = _objc_retainAutoreleasedReturnValue();
    local_b8 = 0x3fc47ae147ae147b;
    if (param_3 == 0) {
      local_b8 = 0x3fb999999999999a;
    }
    objcMsg_preferredFormat(&_OBJC_CLASS___UIGraphicsImageRendererFormat);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    uVar3 = auVar11._0_8_;
    objcMsg_setOpaque_(uVar3,auVar11._8_8_,0);
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_scale();
    objcMsg_setScale_(uVar3);
    _objc_release(uVar4);
    auVar11 = _objc_alloc(&_OBJC_CLASS___UIGraphicsImageRenderer);
    uVar4 = objcMsg_initWithSize_format_(param_1 + 8.0,dVar9 + dVar10,auVar11._0_8_,auVar11._8_8_,uVar3);
    puVar1 = PTR___NSConcreteStackBlock_00050238;
    local_e0 = PTR___NSConcreteStackBlock_00050238;
    local_d8 = 0xc2000000;
    local_d0 = FUN_000162c4;
    puStack_c8 = &DAT_00050a00;
    dStack_b0 = dVar10;
    auVar11 = _objc_retain(uVar8);
    uVar8 = auVar11._0_8_;
    local_c0 = uVar8;
    objcMsg_imageWithActions_(uVar4,auVar11._8_8_,&local_e0);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    auVar11 = _objc_alloc(&_OBJC_CLASS___UIGraphicsImageRenderer);
    uVar6 = objcMsg_initWithSize_format_(param_1 + 8.0,dVar9,auVar11._0_8_,auVar11._8_8_,uVar3);
    local_118 = puVar1;
    local_110 = 0xc2000000;
    local_108 = FUN_00016378;
    puStack_100 = &DAT_00050a30;
    local_f8 = uVar5;
    local_f0 = uVar8;
    local_e8 = dVar10;
    uVar7 = _objc_retain(uVar8);
    auVar11 = _objc_retain(uVar5);
    objcMsg_imageWithActions_(uVar6,auVar11._8_8_,&local_118);
    uVar8 = _objc_retainAutoreleasedReturnValue();
    DAT_00066290 = (byte)param_3;
    DAT_00066280 = param_1;
    DAT_00066288 = param_2;
    _objc_storeStrong(&DAT_00066298,uVar8);
    _objc_release(local_f0);
    _objc_release(local_f8);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar6);
    _objc_release(local_c0);
    _objc_release(uVar7);
    _objc_release(uVar4);
    _objc_release(uVar3);
  }
LAB_000094a0:
  _objc_autoreleaseReturnValue(uVar8);
  return;
}

/* ---- 0xbb70  FUN_0000bb70 ---- */
void FUN_0000bb70(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar4 [16];
  
  uVar1 = _objc_retain();
  _objc_alloc(&_OBJC_CLASS___UIImageView);
  auVar4 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  uVar2 = auVar4._0_8_;
  objcMsg_setContentMode_(uVar2,auVar4._8_8_,1);
  objcMsg_setUserInteractionEnabled_(uVar2,extraout_x1,0);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTintColor_(uVar2,auVar4._8_8_,auVar4._0_8_);
  _objc_release(auVar4._0_8_);
  FUN_0000d800(uVar1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar1);
  objcMsg_setImage_(uVar2,extraout_x1_00,uVar3);
  _objc_release(uVar3);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0xbc34  FUN_0000bc34 ---- */
void FUN_0000bc34(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar3 [16];
  
  uVar1 = _objc_retain();
  _objc_alloc(&_OBJC_CLASS___UILabel);
  auVar3 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  uVar2 = auVar3._0_8_;
  objcMsg_setText_(uVar2,auVar3._8_8_,uVar1);
  _objc_release(uVar1);
  objcMsg_systemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
               &_OBJC_CLASS___UIFont);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFont_(uVar2,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(uVar2,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_setTextAlignment_(uVar2,extraout_x1,0);
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(uVar2,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_setLineBreakMode_(uVar2,extraout_x1_00,2);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0xbd40  FUN_0000bd40 ---- */
void FUN_0000bd40(void)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar2 [16];
  
  _objc_alloc(&_OBJC_CLASS___UILabel);
  auVar2 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  uVar1 = auVar2._0_8_;
  objcMsg_setTextAlignment_(uVar1,auVar2._8_8_,0);
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(uVar1,auVar2._8_8_,auVar2._0_8_);
  _objc_release(auVar2._0_8_);
  objcMsg_setLineBreakMode_(uVar1,extraout_x1,4);
  objcMsg_setAdjustsFontSizeToFitWidth_(uVar1,extraout_x1_00,1);
  objcMsg_setMinimumScaleFactor_(0x3fe8f5c28f5c28f6,uVar1);
  _objc_autoreleaseReturnValue(uVar1);
  return;
}

/* ---- 0xbddc  FUN_0000bddc ---- */
void FUN_0000bddc(void)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined auVar2 [16];
  
  _objc_alloc(&_OBJC_CLASS___UILabel);
  uVar1 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                       *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                       *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                       *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  objcMsg_monospacedDigitSystemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
               &_OBJC_CLASS___UIFont);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFont_(uVar1,auVar2._8_8_,auVar2._0_8_);
  _objc_release(auVar2._0_8_);
  objcMsg_labelColor(&_OBJC_CLASS___UIColor);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(uVar1,auVar2._8_8_,auVar2._0_8_);
  _objc_release(auVar2._0_8_);
  objcMsg_setTextAlignment_(uVar1,extraout_x1,2);
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(uVar1,auVar2._8_8_,auVar2._0_8_);
  _objc_release(auVar2._0_8_);
  objcMsg_setLineBreakMode_(uVar1,extraout_x1_00,4);
  objcMsg_setAdjustsFontSizeToFitWidth_(uVar1,extraout_x1_01,1);
  objcMsg_setMinimumScaleFactor_(0x3fe8f5c28f5c28f6,uVar1);
  _objc_autoreleaseReturnValue(uVar1);
  return;
}

/* ---- 0xd590  FUN_0000d590 ---- */
void FUN_0000d590(undefined8 param_1,undefined8 param_2)

{
  cfstringStruct *pcVar1;
  cfstringStruct *pcVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 extraout_x1;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  undefined auVar10 [16];
  undefined auVar11 [16];
  undefined auVar12 [16];
  undefined8 local_b8;
  undefined8 local_b0;
  undefined8 uStack_a8;
  undefined8 local_a0;
  undefined8 local_98;
  undefined8 local_90;
  undefined8 uStack_88;
  undefined8 local_80;
  long local_78;
  
  local_78 = *(long *)PTR____stack_chk_guard_00050260;
  uVar9 = *(undefined8 *)PTR__UIFontWeightRegular_00050218;
  pcVar2 = (cfstringStruct *)_objc_retain(param_2);
  uVar3 = _objc_retain(param_1);
  objcMsg_systemFontOfSize_weight_(0x4025000000000000,uVar9,&_OBJC_CLASS___UIFont);
  uVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_monospacedDigitSystemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
               &_OBJC_CLASS___UIFont);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  auVar10 = _objc_alloc(&_OBJC_CLASS___NSMutableAttributedString);
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar10._8_8_,&cf___);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  uVar7 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
  uVar8 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
  local_98 = uVar7;
  local_90 = uVar8;
  uStack_88 = uVar9;
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  auVar11 = _objc_retainAutoreleasedReturnValue();
  local_80 = auVar11._0_8_;
  objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar11._8_8_,&uStack_88,&local_98,2);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  uVar3 = objcMsg_initWithString_attributes_(auVar10._0_8_,auVar12._8_8_,uVar5,auVar12._0_8_);
  _objc_release(auVar12._0_8_);
  _objc_release(auVar11._0_8_);
  _objc_release(uVar5);
  uVar5 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
  lVar6 = objcMsg_length(pcVar2);
  pcVar1 = &cf___;
  if (lVar6 != 0) {
    pcVar1 = pcVar2;
  }
  local_b8 = uVar7;
  local_b0 = uVar8;
  uStack_a8 = uVar4;
  objcMsg_labelColor(&_OBJC_CLASS___UIColor);
  auVar10 = _objc_retainAutoreleasedReturnValue();
  local_a0 = auVar10._0_8_;
  objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar10._8_8_,&uStack_a8,&local_b8,2);
  auVar11 = _objc_retainAutoreleasedReturnValue();
  uVar5 = objcMsg_initWithString_attributes_(uVar5,auVar11._8_8_,pcVar1,auVar11._0_8_);
  _objc_release(pcVar2);
  objcMsg_appendAttributedString_(uVar3,extraout_x1,uVar5);
  _objc_release(uVar5);
  _objc_release(auVar11._0_8_);
  _objc_release(auVar10._0_8_);
  _objc_release(uVar4);
  _objc_release(uVar9);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_78) {
    _objc_autoreleaseReturnValue(uVar3);
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0xd800  FUN_0000d800 ---- */
void FUN_0000d800(void)

{
  undefined8 uVar1;
  undefined auVar2 [16];
  undefined auVar3 [16];
  
  auVar2 = _objc_retain();
  objcMsg_configurationWithPointSize_weight_scale_(0x4025000000000000,&_OBJC_CLASS___UIImageSymbolConfiguration,auVar2._8_8_,5,1);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_systemImageNamed_withConfiguration_(&_OBJC_CLASS___UIImage,auVar3._8_8_,auVar2._0_8_,auVar3._0_8_);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar2._0_8_);
  _objc_release(auVar3._0_8_);
  _objc_autoreleaseReturnValue(uVar1);
  return;
}

/* ---- 0xdb18  FUN_0000db18 ---- */
void FUN_0000db18(long param_1)

{
  cfstringStruct *pcVar1;
  int iVar2;
  long lVar3;
  cfstringStruct *pcVar4;
  undefined8 uVar5;
  undefined auVar6 [16];
  
  lVar3 = _objc_loadWeakRetained(param_1 + 0x20);
  if (lVar3 != 0) {
    auVar6 = objcMsg_ipCopyGeneration(lVar3);
    if (auVar6._0_8_ == *(long *)(param_1 + 0x28)) {
      objcMsg_setShowingIPCopied_(lVar3,auVar6._8_8_,0);
      objcMsg_currentIPAddress(lVar3);
      pcVar4 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar1 = &cf__gc;
      if (pcVar4 != (cfstringStruct *)0x0) {
        pcVar1 = pcVar4;
      }
      objcMsg_ipValue(lVar3);
      auVar6 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar6._0_8_,auVar6._8_8_,pcVar1);
      _objc_release(auVar6._0_8_);
      _objc_release(pcVar4);
      iVar2 = objcMsg_hasValidIP(lVar3);
      if (iVar2 == 0) {
        objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
        uVar5 = _objc_retainAutoreleasedReturnValue();
      }
      else {
        objcMsg_labelColor();
        uVar5 = _objc_retainAutoreleasedReturnValue();
      }
      objcMsg_ipValue(lVar3);
      auVar6 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setTextColor_(auVar6._0_8_,auVar6._8_8_,uVar5);
      _objc_release(auVar6._0_8_);
      _objc_release(uVar5);
    }
  }
  _objc_release(lVar3);
  return;
}

/* ---- 0xdc24  FUN_0000dc24 ---- */
void FUN_0000dc24(long param_1,long param_2)

{
  _objc_copyWeak(param_1 + 0x20,param_2 + 0x20);
  return;
}

/* ---- 0xdc30  FUN_0000dc30 ---- */
void FUN_0000dc30(long param_1)

{
  _objc_destroyWeak(param_1 + 0x20);
  return;
}

/* ---- 0x108ac  FUN_000108ac ---- */
void FUN_000108ac(undefined8 param_1,undefined8 param_2,ulong param_3)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined auVar2 [16];
  
  _objc_alloc(&_OBJC_CLASS___UILabel);
  uVar1 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                       *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                       *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                       *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  if ((param_3 & 1) == 0) {
    objcMsg_systemFontOfSize_weight_(param_1,param_2,&_OBJC_CLASS___UIFont);
    auVar2 = _objc_retainAutoreleasedReturnValue();
  }
  else {
    objcMsg_monospacedDigitSystemFontOfSize_weight_();
    auVar2 = _objc_retainAutoreleasedReturnValue();
  }
  objcMsg_setFont_(uVar1,auVar2._8_8_,auVar2._0_8_);
  _objc_release(auVar2._0_8_);
  objcMsg_setTextAlignment_(uVar1,extraout_x1,1);
  objcMsg_setLineBreakMode_(uVar1,extraout_x1_00,4);
  objcMsg_setAdjustsFontSizeToFitWidth_(uVar1,extraout_x1_01,1);
  objcMsg_setMinimumScaleFactor_(0x3fe999999999999a,uVar1);
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(uVar1,auVar2._8_8_,auVar2._0_8_);
  _objc_release(auVar2._0_8_);
  _objc_autoreleaseReturnValue(uVar1);
  return;
}

/* ---- 0x12128  FUN_00012128 ---- */
void FUN_00012128(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  
  uVar2 = _objc_alloc_init(&_OBJC_CLASS___NSDateFormatter);
  uVar1 = DAT_00066270;
  DAT_00066270 = uVar2;
  _objc_release(uVar1);
  objcMsg_setDateFormat_(DAT_00066270,extraout_x1,&cf_HH_mm);
  return;
}

/* ---- 0x12f9c  FUN_00012f9c ---- */
void FUN_00012f9c(long param_1)

{
  undefined8 extraout_x1;
  undefined8 local_50;
  undefined8 uStack_48;
  undefined8 uStack_40;
  undefined8 uStack_38;
  undefined8 local_30;
  undefined8 uStack_28;
  
  objcMsg_setAlpha_(0x3ff0000000000000,*(undefined8 *)(param_1 + 0x20));
  uStack_48 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 8);
  local_50 = *(undefined8 *)PTR__CGAffineTransformIdentity_00050048;
  uStack_38 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x18);
  uStack_40 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x10);
  uStack_28 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x28);
  local_30 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x20);
  objcMsg_setTransform_(*(undefined8 *)(param_1 + 0x20),extraout_x1,&local_50);
  return;
}

/* ---- 0x12ff0  FUN_00012ff0 ---- */
void FUN_00012ff0(undefined8 param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  return;
}

/* ---- 0x13108  FUN_00013108 ---- */
void FUN_00013108(long param_1)

{
  undefined8 extraout_x1;
  undefined8 local_80;
  undefined8 uStack_78;
  undefined8 uStack_70;
  undefined8 uStack_68;
  undefined8 local_60;
  undefined8 uStack_58;
  undefined8 local_50;
  undefined8 uStack_48;
  undefined8 uStack_40;
  undefined8 uStack_38;
  undefined8 local_30;
  undefined8 uStack_28;
  
  objcMsg_setAlpha_(0,*(undefined8 *)(param_1 + 0x20));
  _CGAffineTransformMakeScale(&local_50,0x3fee147ae147ae14,0x3fee147ae147ae14);
  uStack_78 = uStack_48;
  local_80 = local_50;
  uStack_68 = uStack_38;
  uStack_70 = uStack_40;
  uStack_58 = uStack_28;
  local_60 = local_30;
  objcMsg_setTransform_(*(undefined8 *)(param_1 + 0x20),extraout_x1,&local_80);
  return;
}

/* ---- 0x13168  FUN_00013168 ---- */
void FUN_00013168(long param_1)

{
  if (*(long *)(param_1 + 0x20) != 0) {
                    /* WARNING: Could not recover jumptable at 0x00013174. Too many branches */
                    /* WARNING: Treating indirect jump as call */
    (**(code **)(*(long *)(param_1 + 0x20) + 0x10))();
    return;
  }
  return;
}

/* ---- 0x13db0  FUN_00013db0 ---- */
void FUN_00013db0(double param_1,double param_2,undefined8 param_3,int param_4,int param_5)

{
  bool bVar1;
  long lVar2;
  undefined8 uVar3;
  double dVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  double dVar8;
  undefined8 uVar9;
  double dVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  undefined auVar13 [16];
  undefined *local_e0;
  undefined8 local_d8;
  code *local_d0;
  undefined *puStack_c8;
  undefined8 local_c0;
  undefined8 local_b8;
  undefined8 uStack_b0;
  undefined8 local_a8;
  undefined8 local_a0;
  undefined8 uStack_98;
  double local_90;
  double dStack_88;
  
  dVar8 = param_2;
  lVar2 = _objc_retain();
  if (lVar2 == 0) {
    uVar5 = 0;
  }
  else {
    dVar4 = (double)objcMsg_size(lVar2);
    if ((dVar4 <= 0.0) || (dVar8 <= 0.0)) {
      uVar5 = _objc_retain(lVar2);
    }
    else {
      dVar10 = param_1 / dVar4;
      if (param_2 / dVar8 <= param_1 / dVar4) {
        dVar10 = param_2 / dVar8;
      }
      uVar5 = NEON_fmadd(param_1 - dVar4 * dVar10,0x3fe0000000000000,0x4010000000000000);
      uVar11 = NEON_fmadd(param_2 - dVar8 * dVar10,0x3fe0000000000000,0x4010000000000000);
      bVar1 = param_4 == 0;
      uVar6 = 0x3ff3333333333333;
      if (bVar1) {
        uVar6 = 0x3ff0000000000000;
      }
      uVar12 = 0x3ffccccccccccccd;
      if (bVar1) {
        uVar12 = 0x3ff6666666666666;
      }
      uVar7 = 0x3fc47ae147ae147b;
      if (bVar1) {
        uVar7 = 0x3fc1eb851eb851ec;
      }
      uVar9 = 0x3fb70a3d70a3d70a;
      if (bVar1) {
        uVar9 = 0x3fb47ae147ae147b;
      }
      if (param_5 == 0) {
        uVar7 = uVar9;
      }
      objcMsg_preferredFormat(&_OBJC_CLASS___UIGraphicsImageRendererFormat);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      uVar9 = auVar13._0_8_;
      objcMsg_setOpaque_(uVar9,auVar13._8_8_,0);
      objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      objcMsg_scale();
      objcMsg_setScale_(uVar9);
      _objc_release(uVar3);
      auVar13 = _objc_alloc(&_OBJC_CLASS___UIGraphicsImageRenderer);
      uVar3 = objcMsg_initWithSize_format_(param_1 + 8.0,param_2 + 8.0,auVar13._0_8_,auVar13._8_8_,uVar9);
      local_e0 = PTR___NSConcreteStackBlock_00050238;
      local_d8 = 0xc2000000;
      local_d0 = FUN_00016524;
      puStack_c8 = &DAT_00050a80;
      local_b8 = uVar7;
      uStack_b0 = uVar6;
      local_a8 = uVar12;
      auVar13 = _objc_retain(lVar2);
      local_c0 = auVar13._0_8_;
      local_a0 = uVar5;
      uStack_98 = uVar11;
      local_90 = dVar4 * dVar10;
      dStack_88 = dVar8 * dVar10;
      objcMsg_imageWithActions_(uVar3,auVar13._8_8_,&local_e0);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_imageWithRenderingMode_(auVar13._0_8_,auVar13._8_8_,1);
      uVar5 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar13._0_8_);
      _objc_release(local_c0);
      _objc_release(uVar3);
      _objc_release(uVar9);
    }
  }
  _objc_release(lVar2);
  _objc_autoreleaseReturnValue(uVar5);
  return;
}

/* ---- 0x1585c  FUN_0001585c ---- */
void FUN_0001585c(double param_1)

{
  long lVar1;
  undefined8 uVar2;
  double dVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  double dVar6;
  double dVar7;
  
  if (param_1 <= 0.0) {
    uVar2 = 0x3fd6969696969697;
    uVar4 = 0x3fe9191919191919;
    uVar5 = 0x3fef5f5f5f5f5f5f;
  }
  else {
    if (param_1 < 29.4) {
      lVar1 = 8;
      do {
        dVar3 = *(double *)((long)&DAT_00033518 + lVar1);
        if ((dVar3 <= param_1) && (param_1 <= *(double *)((long)&DAT_00033520 + lVar1))) {
          dVar7 = *(double *)((long)&DAT_00033520 + lVar1) - dVar3;
          dVar6 = 0.0;
          if (0.0 < dVar7) {
            dVar6 = (param_1 - dVar3) / dVar7;
          }
          uVar2 = NEON_fmadd(*(double *)((long)&DAT_00033550 + lVar1) -
                             *(double *)(&UNK_00033548 + lVar1),dVar6,
                             *(double *)(&UNK_00033548 + lVar1));
          uVar4 = NEON_fmadd(*(double *)((long)&DAT_00033580 + lVar1) -
                             *(double *)(&UNK_00033578 + lVar1),dVar6,
                             *(double *)(&UNK_00033578 + lVar1));
          uVar5 = NEON_fmadd(*(double *)((long)&DAT_000335b0 + lVar1) -
                             *(double *)(&UNK_000335a8 + lVar1),dVar6,
                             *(double *)(&UNK_000335a8 + lVar1));
          goto LAB_000158f0;
        }
        lVar1 = lVar1 + 8;
      } while (lVar1 != 0x30);
    }
    uVar4 = 0x3fd1515151515151;
    uVar5 = 0x3fcd1d1d1d1d1d1d;
    uVar2 = 0x3ff0000000000000;
  }
LAB_000158f0:
  objcMsg_colorWithRed_green_blue_alpha_(uVar2,uVar4,uVar5,0x3ff0000000000000,&_OBJC_CLASS___UIColor);
  _objc_retainAutoreleasedReturnValue();
  _objc_autoreleaseReturnValue();
  return;
}

/* ---- 0x162c4  FUN_000162c4 ---- */
void FUN_000162c4(long param_1,undefined8 param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  
  uVar1 = objcMsg_CGContext(param_2);
  objcMsg_colorWithWhite_alpha_(0,*(undefined8 *)(param_1 + 0x28),&_OBJC_CLASS___UIColor);
  _objc_retainAutoreleasedReturnValue();
  uVar2 = _objc_retainAutorelease();
  uVar3 = objcMsg_CGColor();
  _objc_release(uVar2);
  _CGContextSetShadowWithColor(0,*(double *)(param_1 + 0x30) + 0.8,0x4000000000000000,uVar1,uVar3);
  objcMsg_blackColor(&_OBJC_CLASS___UIColor);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFill();
  _objc_release(uVar1);
  objcMsg_fill(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x16378  FUN_00016378 ---- */
void FUN_00016378(long param_1,undefined8 param_2)

{
  undefined8 uVar1;
  
  uVar1 = objcMsg_CGContext(param_2);
  objcMsg_drawAtPoint_(0,-*(double *)(param_1 + 0x30),*(undefined8 *)(param_1 + 0x20));
  _CGContextSetBlendMode(uVar1,0x10);
  objcMsg_fill(*(undefined8 *)(param_1 + 0x28));
  return;
}

/* ---- 0x163c4  FUN_000163c4 ---- */
void FUN_000163c4(long param_1)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  double dVar2;
  double dVar3;
  double dVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  double dVar8;
  undefined8 uVar9;
  
  dVar2 = *(double *)(param_1 + 0x20);
  dVar3 = dVar2 * 0.48;
  dVar4 = dVar2 * 0.12;
  dVar8 = dVar2 * 0.88 - dVar4;
  uVar5 = NEON_fmadd(dVar8,0x3fd5c28f5c28f5c3,dVar3);
  uVar6 = NEON_fmadd(dVar8,0xbfd3333333333333,dVar3);
  objcMsg_bezierPath(&_OBJC_CLASS___UIBezierPath);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  uVar7 = NEON_fmadd(dVar8,0x3fd0a3d70a3d70a4,dVar4);
  objcMsg_moveToPoint_(uVar6,uVar7);
  uVar9 = NEON_fmadd(dVar8,0x3fe7ae147ae147ae,dVar4);
  objcMsg_addLineToPoint_(uVar5,uVar9,uVar1);
  objcMsg_addLineToPoint_(dVar3,dVar2 * 0.88,uVar1);
  objcMsg_addLineToPoint_(dVar3,dVar4,uVar1);
  objcMsg_addLineToPoint_(uVar5,uVar7,uVar1);
  objcMsg_addLineToPoint_(uVar6,uVar9,uVar1);
  objcMsg_setLineWidth_(*(undefined8 *)(param_1 + 0x28),uVar1);
  objcMsg_setLineCapStyle_(uVar1,extraout_x1,1);
  objcMsg_setLineJoinStyle_(uVar1,extraout_x1_00,1);
  objcMsg_blackColor(&_OBJC_CLASS___UIColor);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setStroke();
  _objc_release(uVar5);
  objcMsg_stroke(uVar1);
  _objc_release(uVar1);
  return;
}

/* ---- 0x16524  FUN_00016524 ---- */
void FUN_00016524(long param_1,undefined8 param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  
  uVar1 = objcMsg_CGContext(param_2);
  objcMsg_labelColor(&_OBJC_CLASS___UIColor);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_set();
  _objc_release(uVar2);
  _CGContextSaveGState(uVar1);
  objcMsg_colorWithWhite_alpha_(0,*(undefined8 *)(param_1 + 0x28),&_OBJC_CLASS___UIColor);
  _objc_retainAutoreleasedReturnValue();
  uVar2 = _objc_retainAutorelease();
  uVar3 = objcMsg_CGColor();
  _objc_release(uVar2);
  _CGContextSetShadowWithColor
            (0,*(undefined8 *)(param_1 + 0x30),*(undefined8 *)(param_1 + 0x38),uVar1,uVar3);
  objcMsg_drawInRect_(*(undefined8 *)(param_1 + 0x40),*(undefined8 *)(param_1 + 0x48),
               *(undefined8 *)(param_1 + 0x50),*(undefined8 *)(param_1 + 0x58),
               *(undefined8 *)(param_1 + 0x20));
  _CGContextRestoreGState(uVar1);
  return;
}

/* ---- 0x1689c  FUN_0001689c ---- */
void FUN_0001689c(long param_1)

{
  undefined8 uVar1;
  
  uVar1 = _objc_loadWeakRetained(param_1 + 0x20);
  objcMsg_handleTimeOrLocaleChange();
  _objc_release(uVar1);
  return;
}

/* ---- 0x1707c  FUN_0001707c ---- */
void FUN_0001707c(ulong param_1,undefined8 param_2)

{
  cfstringStruct *pcVar1;
  
  if (param_1 < 0x400) {
    pcVar1 = &cf___0fB_s;
  }
  else if (param_1 >> 0x14 == 0) {
    pcVar1 = &cf___1fKB_s;
  }
  else {
    pcVar1 = &cf___2fMB_s;
  }
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,param_2,pcVar1);
  _objc_retainAutoreleasedReturnValue();
  _objc_autoreleaseReturnValue();
  return;
}

/* ---- 0x17280  FUN_00017280 ---- */
undefined  [16] FUN_00017280(void)

{
  ifaddrs *piVar1;
  int iVar2;
  long lVar3;
  long lVar4;
  void *pvVar5;
  char *pcVar6;
  ifaddrs *piVar7;
  undefined auVar8 [16];
  ifaddrs *local_68;
  
  local_68 = (ifaddrs *)0x0;
  iVar2 = _getifaddrs(&local_68);
  piVar1 = local_68;
  lVar3 = 0;
  if (iVar2 == 0) {
    lVar4 = 0;
    if (local_68 != (ifaddrs *)0x0) {
      lVar4 = 0;
      lVar3 = 0;
      piVar7 = local_68;
      do {
        if ((((((piVar7->ifa_addr != (sockaddr *)0x0) && (piVar7->ifa_addr->sa_family == '\x12')) &&
              (pvVar5 = piVar7->ifa_data, pvVar5 != (void *)0x0)) &&
             ((pcVar6 = piVar7->ifa_name, pcVar6 != (char *)0x0 &&
              (iVar2 = _strncmp(pcVar6,"lo",2), iVar2 != 0)))) &&
            ((iVar2 = _strncmp(pcVar6,"utun",4), iVar2 != 0 &&
             ((iVar2 = _strncmp(pcVar6,"awdl",4), iVar2 != 0 &&
              (iVar2 = _strncmp(pcVar6,"llw",3), iVar2 != 0)))))) &&
           (iVar2 = _strncmp(pcVar6,"bridge",6), iVar2 != 0)) {
          lVar4 = lVar4 + (ulong)*(uint *)((long)pvVar5 + 0x28);
          lVar3 = lVar3 + (ulong)*(uint *)((long)pvVar5 + 0x2c);
        }
        piVar7 = piVar7->ifa_next;
      } while (piVar7 != (ifaddrs *)0x0);
      _freeifaddrs(piVar1);
    }
  }
  else {
    lVar4 = 0;
  }
  auVar8._8_8_ = lVar3;
  auVar8._0_8_ = lVar4;
  return auVar8;
}

/* ---- 0x173c4  FUN_000173c4 ---- */
void FUN_000173c4(long param_1)

{
  int iVar1;
  long lVar2;
  long lVar3;
  ulong uVar4;
  ulong uVar5;
  undefined8 extraout_x1;
  ulong uVar6;
  long extraout_x1_00;
  ulong extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 uVar7;
  long lVar8;
  undefined auVar9 [16];
  
  lVar2 = _objc_loadWeakRetained(param_1 + 0x20);
  if ((lVar2 != 0) && (lVar3 = objcMsg_generation(lVar2), lVar3 == *(long *)(param_1 + 0x28))) {
    iVar1 = objcMsg_networkSpeedEnabled(lVar2);
    if (iVar1 == 0) {
      lVar8 = 0;
      lVar3 = 0;
      uVar7 = extraout_x1;
    }
    else {
      auVar9 = FUN_00017280();
      uVar6 = auVar9._8_8_;
      uVar4 = auVar9._0_8_;
      lVar3 = objcMsg_baseline(lVar2);
      if ((lVar3 == 0) && (objcMsg_baseline(lVar2), extraout_x1_00 == 0)) {
        lVar3 = 0;
        uVar5 = 0;
        lVar8 = 0;
      }
      else {
        uVar5 = objcMsg_baseline(lVar2);
        lVar3 = (uVar4 - uVar5) + 0x100000000;
        if (uVar5 <= uVar4) {
          lVar3 = uVar4 - uVar5;
        }
        objcMsg_baseline(lVar2);
        uVar5 = extraout_x1_01;
        lVar8 = (uVar6 - extraout_x1_01) + 0x100000000;
        if (extraout_x1_01 <= uVar6) {
          lVar8 = uVar6 - extraout_x1_01;
        }
      }
      objcMsg_setBaseline_(lVar2,uVar5,uVar4,uVar6);
      uVar7 = extraout_x1_02;
    }
    objcMsg_emitWithUpload_download_(lVar2,uVar7,lVar8,lVar3);
  }
  _objc_release(lVar2);
  return;
}

/* ---- 0x1761c  FUN_0001761c ---- */
void FUN_0001761c(undefined8 param_1,undefined8 param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined auVar3 [16];
  
  objcMsg_calendarWithIdentifier_(&_OBJC_CLASS___NSCalendar,param_2,
               *(undefined8 *)PTR__NSCalendarIdentifierChinese_00050150);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar1 = DAT_000662a0;
  DAT_000662a0 = uVar2;
  _objc_release(uVar1);
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,extraout_x1,&cf_zh_CN);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLocale_(DAT_000662a0,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  return;
}

/* ---- 0x179a0  FUN_000179a0 ---- */
void FUN_000179a0(void)

{
  undefined4 uVar1;
  long lVar2;
  int iVar3;
  uint uVar4;
  undefined8 uVar5;
  ulong uVar6;
  undefined8 uVar7;
  ulong uVar8;
  uint *puVar9;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  ulong uVar10;
  long lVar11;
  long lVar12;
  undefined auVar13 [16];
  undefined8 local_1c0;
  long lStack_1b8;
  long *local_1b0;
  undefined8 uStack_1a8;
  undefined8 local_1a0;
  undefined8 uStack_198;
  undefined8 uStack_190;
  undefined8 uStack_188;
  long local_180;
  undefined4 local_174;
  undefined auStack_170 [128];
  undefined8 local_f0;
  undefined8 uStack_e8;
  undefined8 uStack_e0;
  undefined8 uStack_d8;
  undefined8 local_d0;
  undefined8 uStack_c8;
  undefined8 uStack_c0;
  undefined8 uStack_b8;
  undefined8 local_b0;
  undefined8 uStack_a8;
  undefined8 uStack_a0;
  undefined8 uStack_98;
  undefined8 local_90;
  undefined8 uStack_88;
  undefined8 uStack_80;
  undefined8 uStack_78;
  long local_70;
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  uVar4 = DAT_000662c0;
  if (DAT_000662c4 != '\x01') {
    DAT_000662c4 = '\x01';
    local_174 = 0;
    uVar1 = *(undefined4 *)PTR__kIOMasterPortDefault_000503a0;
    uVar5 = _IOServiceMatching("AppleARMIODevice");
    iVar3 = _IOServiceGetMatchingServices(uVar1,uVar5,&local_174);
    uVar4 = 0;
    if (iVar3 == 0) {
      uVar6 = _IOIteratorNext(local_174);
      if ((int)uVar6 != 0) {
LAB_00017a48:
        uStack_88 = 0;
        local_90 = 0;
        uStack_78 = 0;
        uStack_80 = 0;
        uStack_a8 = 0;
        local_b0 = 0;
        uStack_98 = 0;
        uStack_a0 = 0;
        uStack_c8 = 0;
        local_d0 = 0;
        uStack_b8 = 0;
        uStack_c0 = 0;
        uStack_e8 = 0;
        local_f0 = 0;
        uStack_d8 = 0;
        uStack_e0 = 0;
        _IORegistryEntryGetName(uVar6,&local_f0);
        if (((uint)local_f0 ^ 0x72676d70 | (uint)local_f0._4_1_) != 0) goto code_r0x00017a7c;
        local_180 = 0;
        iVar3 = _IORegistryEntryCreateCFProperties
                          (uVar6,&local_180,*(undefined8 *)PTR__kCFAllocatorDefault_00050398,0);
        lVar2 = local_180;
        if (iVar3 == 0 && local_180 != 0) {
          uStack_198 = 0;
          local_1a0 = 0;
          uStack_188 = 0;
          uStack_190 = 0;
          lStack_1b8 = 0;
          local_1c0 = 0;
          uStack_1a8 = 0;
          local_1b0 = (long *)0x0;
          auVar13 = objcMsg_countByEnumeratingWithState_objects_count_(&PTR__OBJC_CLASS___NSConstantArray_0005f838,extraout_x1,&local_1c0,
                                 auStack_170,0x10);
          if (auVar13._0_8_ != 0) {
            lVar12 = *local_1b0;
            do {
              uVar5 = auVar13._8_8_;
              lVar11 = 0;
              do {
                if (*local_1b0 != lVar12) {
                  _objc_enumerationMutation(&PTR__OBJC_CLASS___NSConstantArray_0005f838);
                  uVar5 = extraout_x1_00;
                }
                objcMsg_objectForKeyedSubscript_(lVar2,uVar5,*(undefined8 *)(lStack_1b8 + lVar11 * 8));
                uVar5 = _objc_retainAutoreleasedReturnValue();
                uVar7 = _objc_opt_class(&_OBJC_CLASS___NSData);
                uVar8 = _objc_opt_isKindOfClass(uVar5,uVar7);
                if (((uVar8 & 1) != 0) && (uVar8 = objcMsg_length(uVar5), 7 < uVar8)) {
                  uVar7 = _objc_retainAutorelease(uVar5);
                  puVar9 = (uint *)objcMsg_bytes();
                  uVar8 = objcMsg_length(uVar7);
                  if (7 < uVar8) {
                    uVar10 = (ulong)DAT_000662c0;
                    uVar8 = uVar8 >> 3;
                    do {
                      uVar4 = *puVar9;
                      if ((uint)uVar10 < uVar4 / 1000000) {
                        DAT_000662c0 = uVar4 / 1000000;
                        uVar10 = (ulong)uVar4 / 1000000;
                      }
                      uVar8 = uVar8 - 1;
                      puVar9 = puVar9 + 2;
                    } while (uVar8 != 0);
                  }
                }
                _objc_release(uVar5);
                lVar11 = lVar11 + 1;
                uVar5 = extraout_x1_01;
              } while (lVar11 != auVar13._0_8_);
              auVar13 = objcMsg_countByEnumeratingWithState_objects_count_(&PTR__OBJC_CLASS___NSConstantArray_0005f838,extraout_x1_01,
                                     &local_1c0,auStack_170,0x10);
            } while (auVar13._0_8_ != 0);
          }
          _objc_release(lVar2);
          uVar6 = uVar6 & 0xffffffff;
        }
        _IOObjectRelease(uVar6);
      }
LAB_00017c38:
      _IOObjectRelease(local_174);
      uVar4 = DAT_000662c0;
    }
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail(uVar4);
code_r0x00017a7c:
  _IOObjectRelease(uVar6);
  uVar6 = _IOIteratorNext(local_174);
  if ((int)uVar6 == 0) goto LAB_00017c38;
  goto LAB_00017a48;
}

/* ---- 0x17de0  FUN_00017de0 ---- */
void FUN_00017de0(long param_1)

{
  int iVar1;
  uint uVar2;
  long lVar3;
  long lVar4;
  undefined8 uVar5;
  undefined auVar6 [16];
  
  lVar3 = _objc_loadWeakRetained(param_1 + 0x20);
  if ((lVar3 != 0) && (iVar1 = objcMsg_started(lVar3), iVar1 != 0)) {
    lVar4 = objcMsg_generation(lVar3);
    if ((lVar4 == *(long *)(param_1 + 0x28)) && (uVar2 = objcMsg_activeMask(lVar3), (uVar2 >> 5 & 1) != 0)
       ) {
      objcMsg_onAsyncUpdate(lVar3);
      lVar4 = _objc_retainAutoreleasedReturnValue();
      _objc_release();
      if (lVar4 != 0) {
        auVar6 = objcMsg_activeMask(lVar3);
        objcMsg_sampleWithMask_forceStatic_(lVar3,auVar6._8_8_,auVar6._0_8_,0);
        uVar5 = _objc_retainAutoreleasedReturnValue();
        objcMsg_onAsyncUpdate(lVar3);
        lVar4 = _objc_retainAutoreleasedReturnValue();
        (**(code **)(lVar4 + 0x10))(lVar4,uVar5);
        _objc_release(lVar4);
        _objc_release(uVar5);
      }
    }
  }
  _objc_release(lVar3);
  return;
}

/* ---- 0x19640  FUN_00019640 ---- */
void FUN_00019640(void)

{
  long lVar1;
  long lVar2;
  undefined8 uVar3;
  ulong uVar4;
  long lVar5;
  
  lVar2 = _NSClassFromString(&cf_BCBatteryDeviceController);
  if (lVar2 == 0) {
    _dlopen("/System/Library/PrivateFrameworks/BatteryCenter.framework/BatteryCenter",1);
    lVar2 = _NSClassFromString(&cf_BCBatteryDeviceController);
    if (lVar2 == 0) {
      return;
    }
  }
  uVar3 = _NSSelectorFromString(&cf_sharedInstance);
  uVar4 = _objc_opt_respondsToSelector(lVar2,uVar3);
  if ((uVar4 & 1) != 0) {
    _objc_msgSend(lVar2,uVar3);
    lVar5 = _objc_retainAutoreleasedReturnValue();
    lVar1 = DAT_000662b0;
    DAT_000662b0 = lVar5;
    _objc_release(lVar1);
  }
  if (DAT_000662b0 != 0) {
    return;
  }
  uVar3 = _objc_alloc_init(lVar2);
  lVar2 = DAT_000662b0;
  DAT_000662b0 = uVar3;
  _objc_release(lVar2);
  return;
}

/* ---- 0x19bb4  FUN_00019bb4 ---- */
long FUN_00019bb4(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  long lVar4;
  long lVar5;
  undefined auVar6 [16];
  
  objcMsg_currentCalendar(&_OBJC_CLASS___NSCalendar);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_date(&_OBJC_CLASS___NSDate);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_components_fromDate_(uVar1,auVar6._8_8_,0x1c,auVar6._0_8_);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar6._0_8_);
  lVar3 = objcMsg_year(uVar2);
  lVar4 = objcMsg_month(uVar2);
  lVar5 = objcMsg_day(uVar2);
  _objc_release(uVar2);
  _objc_release(uVar1);
  return lVar3 * 10000 + lVar4 * 100 + lVar5;
}

/* ---- 0x19c68  FUN_00019c68 ---- */
void FUN_00019c68(void)

{
  bool bVar1;
  int iVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  char *pcVar6;
  undefined8 uVar7;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  bool bVar8;
  long lVar9;
  long lVar10;
  undefined auVar11 [16];
  undefined auVar12 [16];
  undefined8 local_150;
  long lStack_148;
  long *local_140;
  undefined8 uStack_138;
  undefined8 local_130;
  undefined8 uStack_128;
  undefined8 uStack_120;
  undefined8 uStack_118;
  long local_108 [4];
  undefined auStack_e8 [128];
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  if (DAT_000662f0 != '\x01') {
    DAT_000662f0 = '\x01';
    iVar2 = _dladdr(FUN_00019c68,local_108);
    if ((iVar2 != 0) && (local_108[0] != 0)) {
      objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      uVar3 = auVar11._0_8_;
      lStack_148 = 0;
      local_150 = 0;
      uStack_138 = 0;
      local_140 = (long *)0x0;
      uStack_128 = 0;
      local_130 = 0;
      uStack_118 = 0;
      uStack_120 = 0;
      auVar11 = objcMsg_countByEnumeratingWithState_objects_count_(&PTR__OBJC_CLASS___NSConstantArray_0005f850,auVar11._8_8_,&local_150,
                             auStack_e8,0x10);
      if (auVar11._0_8_ != 0) {
        lVar9 = *local_140;
        do {
          uVar7 = auVar11._8_8_;
          lVar10 = 0;
          do {
            if (*local_140 != lVar9) {
              _objc_enumerationMutation(&PTR__OBJC_CLASS___NSConstantArray_0005f850);
              uVar7 = extraout_x1;
            }
            auVar12 = objcMsg_rangeOfString_(uVar3,uVar7,*(undefined8 *)(lStack_148 + lVar10 * 8));
            uVar7 = auVar12._8_8_;
            if (auVar12._0_8_ != 0x7fffffffffffffff) {
              objcMsg_substringToIndex_(uVar3,uVar7,auVar12._0_8_);
              auVar12 = _objc_retainAutoreleasedReturnValue();
              uVar4 = auVar12._0_8_;
              objcMsg_stringByAppendingString_(uVar4,auVar12._8_8_,&cf__usr_libexec_dateinfo_steps);
              _objc_retainAutoreleasedReturnValue();
              uVar5 = _objc_retainAutorelease();
              pcVar6 = (char *)objcMsg_UTF8String();
              iVar2 = _access(pcVar6,1);
              uVar7 = DAT_000662e8;
              if (iVar2 == 0) {
                DAT_000662e8 = uVar5;
                uVar5 = _objc_retain(uVar5);
                _objc_release(uVar7);
                uVar7 = _objc_retain(DAT_000662e8);
                _objc_release(uVar5);
                _objc_release(uVar4);
                _objc_release(uVar3);
                goto LAB_00019e54;
              }
              _objc_release(uVar5);
              _objc_release(uVar4);
              uVar7 = extraout_x1_00;
            }
            lVar10 = lVar10 + 1;
          } while (auVar11._0_8_ != lVar10);
          auVar11 = objcMsg_countByEnumeratingWithState_objects_count_(&PTR__OBJC_CLASS___NSConstantArray_0005f850,uVar7,&local_150,
                                 auStack_e8,0x10);
        } while (auVar11._0_8_ != 0);
      }
      _objc_release(uVar3);
    }
    lVar9 = 0;
    bVar1 = true;
    do {
      bVar8 = bVar1;
      iVar2 = _access((&PTR_s__var_jb_usr_libexec_dateinfo_ste_00050cd0)[lVar9],1);
      if (iVar2 == 0) {
        objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        uVar3 = DAT_000662e8;
        DAT_000662e8 = uVar7;
        _objc_release(uVar3);
        break;
      }
      lVar9 = 1;
      bVar1 = false;
    } while (bVar8);
  }
  uVar7 = _objc_retain(DAT_000662e8);
LAB_00019e54:
  if (*(long *)PTR____stack_chk_guard_00050260 != local_68) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  _objc_autoreleaseReturnValue(uVar7);
  return;
}

/* ---- 0x19edc  FUN_00019edc ---- */
void FUN_00019edc(long param_1)

{
  bool bVar1;
  int iVar2;
  char *pcVar3;
  ssize_t sVar4;
  long lVar5;
  undefined *local_e8;
  undefined8 local_e0;
  code *local_d8;
  undefined *puStack_d0;
  undefined auStack_c8 [8];
  long local_c0;
  undefined8 local_b8;
  undefined8 uStack_b0;
  long local_a8;
  int local_a0;
  int local_9c;
  posix_spawn_file_actions_t pvStack_98;
  char local_90 [64];
  char *local_50;
  undefined8 uStack_48;
  undefined8 local_40;
  long local_38;
  
  local_38 = *(long *)PTR____stack_chk_guard_00050260;
  local_40 = 0xffffffffffffffff;
  iVar2 = _pipe((int)&stack0xfffffffffffffff0 + -0x30);
  local_c0 = -1;
  if (iVar2 == 0) {
    _posix_spawn_file_actions_init(&pvStack_98);
    _posix_spawn_file_actions_addclose(&pvStack_98,(int)local_40);
    _posix_spawn_file_actions_adddup2(&pvStack_98,local_40._4_4_,1);
    _posix_spawn_file_actions_addclose(&pvStack_98,local_40._4_4_);
    _objc_retainAutorelease(*(undefined8 *)(param_1 + 0x20));
    local_50 = (char *)objcMsg_UTF8String();
    uStack_48 = 0;
    local_9c = 0;
    _objc_retainAutorelease(*(undefined8 *)(param_1 + 0x20));
    pcVar3 = (char *)objcMsg_UTF8String();
    iVar2 = _posix_spawn(&local_9c,pcVar3,&pvStack_98,(posix_spawnattr_t *)0x0,&local_50,
                         *(char ***)PTR__environ_00050318);
    _posix_spawn_file_actions_destroy(&pvStack_98);
    _close(local_40._4_4_);
    bVar1 = true;
    if (iVar2 == 0) {
      bVar1 = local_9c + -1 < 0;
    }
    if (bVar1 == (iVar2 == 0 && SBORROW4(local_9c,1))) {
      lVar5 = 0;
      do {
        sVar4 = _read((int)local_40,local_90 + lVar5,0x3f - lVar5);
        if (sVar4 < 1) break;
        lVar5 = sVar4 + lVar5;
      } while (lVar5 < 0x3f);
      local_90[lVar5] = '\0';
      _close((int)local_40);
      local_a0 = 0;
      _waitpid(local_9c,&local_a0,0);
      local_a8 = -1;
      local_c0 = -1;
      if ((0 < lVar5) &&
         (iVar2 = _sscanf(local_90,"%ld"), local_c0 = local_a8,
         (local_a8 == -1 || local_a8 + 1 < 0 != SCARRY8(local_a8,1)) || iVar2 != 1)) {
        local_c0 = -1;
      }
    }
    else {
      _close((int)local_40);
    }
  }
  local_e8 = PTR___NSConcreteStackBlock_00050238;
  local_e0 = 0xc2000000;
  local_d8 = FUN_0001a0dc;
  puStack_d0 = &DAT_00050c30;
  _objc_copyWeak(auStack_c8,param_1 + 0x28);
  uStack_b0 = *(undefined8 *)(param_1 + 0x38);
  local_b8 = *(undefined8 *)(param_1 + 0x30);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_e8);
  _objc_destroyWeak(auStack_c8);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_38) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x1a0dc  FUN_0001a0dc ---- */
void FUN_0001a0dc(long param_1)

{
  int iVar1;
  uint uVar2;
  long lVar3;
  undefined8 uVar4;
  long lVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar6 [16];
  
  auVar6 = _objc_loadWeakRetained(param_1 + 0x20);
  lVar3 = auVar6._0_8_;
  if (lVar3 != 0) {
    objcMsg_setStepsFetching_(lVar3,auVar6._8_8_,0);
    if (*(long *)(param_1 + 0x28) < 0) {
      _DIWeatherLog(&cf_Neekpe);
    }
    else {
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1,&cf__);
      auVar6 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setCachedStepsText_(lVar3,auVar6._8_8_,auVar6._0_8_);
      _objc_release(auVar6._0_8_);
      objcMsg_setCachedStepsDayKey_(lVar3,extraout_x1_00,*(undefined8 *)(param_1 + 0x30));
      _CFAbsoluteTimeGetCurrent();
      objcMsg_setCachedStepsUpdatedAt_(lVar3);
      objcMsg_cachedStepsText(lVar3);
      auVar6 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar6._8_8_,&cf_Neekpe);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar4);
      _objc_release(auVar6._0_8_);
      iVar1 = objcMsg_started(lVar3);
      if (iVar1 != 0) {
        lVar5 = objcMsg_generation(lVar3);
        if ((lVar5 == *(long *)(param_1 + 0x38)) &&
           (uVar2 = objcMsg_activeMask(lVar3), (uVar2 >> 0xb & 1) != 0)) {
          objcMsg_onAsyncUpdate(lVar3);
          lVar5 = _objc_retainAutoreleasedReturnValue();
          _objc_release();
          if (lVar5 != 0) {
            auVar6 = objcMsg_activeMask(lVar3);
            objcMsg_sampleWithMask_forceStatic_(lVar3,auVar6._8_8_,auVar6._0_8_,0);
            uVar4 = _objc_retainAutoreleasedReturnValue();
            objcMsg_onAsyncUpdate(lVar3);
            lVar5 = _objc_retainAutoreleasedReturnValue();
            (**(code **)(lVar5 + 0x10))(lVar5,uVar4);
            _objc_release(lVar5);
            _objc_release(uVar4);
          }
        }
      }
    }
  }
  _objc_release(lVar3);
  return;
}

/* ---- 0x1a278  FUN_0001a278 ---- */
void FUN_0001a278(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_copyWeak(param_1 + 0x28,param_2 + 0x28);
  return;
}

/* ---- 0x1a2a8  FUN_0001a2a8 ---- */
void FUN_0001a2a8(long param_1)

{
  _objc_destroyWeak(param_1 + 0x28);
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x1a614  FUN_0001a614 ---- */
void FUN_0001a614(void)

{
  undefined8 uVar1;
  int iVar2;
  cfstringStruct *pcVar3;
  long lVar4;
  size_t local_20;
  ulong local_18;
  
  local_18 = 0;
  local_20 = 8;
  iVar2 = _sysctlbyname("hw.memsize",&local_18,&local_20,(void *)0x0,0);
  if (iVar2 == 0 && local_18 != 0) {
    lVar4 = 0;
    do {
      if ((double)(unkuint9)local_18 * 9.313225746154785e-10 <=
          (double)*(int *)((long)&DAT_00033618 + lVar4) + 0.15) break;
      lVar4 = lVar4 + 4;
    } while (lVar4 != 0x28);
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString);
    pcVar3 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
  }
  else {
    pcVar3 = &cf__;
  }
  uVar1 = DAT_000662c8;
  DAT_000662c8 = pcVar3;
  _objc_release(uVar1);
  return;
}

/* ---- 0x1a6f4  FUN_0001a6f4 ---- */
void FUN_0001a6f4(void)

{
  int iVar1;
  size_t local_28;
  undefined8 local_20;
  undefined8 uStack_18;
  
  local_20 = 0;
  uStack_18 = 0;
  local_28 = 0x10;
  iVar1 = _sysctlbyname("kern.boottime",&local_20,&local_28,(void *)0x0,0);
  if (iVar1 == 0) {
    DAT_000662d8 = local_20;
  }
  return;
}

/* ---- 0x1a9b0  FUN_0001a9b0 ---- */
void FUN_0001a9b0(long param_1)

{
  undefined8 uVar1;
  undefined8 uVar2;
  
  uVar2 = _objc_alloc_init(*(undefined8 *)(param_1 + 0x20));
  uVar1 = DAT_000662f8;
  DAT_000662f8 = uVar2;
  _objc_release(uVar1);
  return;
}

/* ---- 0x1adcc  FUN_0001adcc ---- */
void FUN_0001adcc(long param_1,undefined8 param_2)

{
  objcMsg_handleNetworkReachable_(*(undefined8 *)(param_1 + 0x20),param_2,*(undefined *)(param_1 + 0x28));
  return;
}

/* ---- 0x1ae48  FUN_0001ae48 ---- */
void FUN_0001ae48(long param_1)

{
  int iVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  uint local_3c;
  undefined8 local_38;
  undefined8 uStack_30;
  long local_28;
  
  local_28 = *(long *)PTR____stack_chk_guard_00050260;
  uStack_30 = 0;
  local_38 = 0x210;
  lVar2 = _SCNetworkReachabilityCreateWithAddress
                    (*(undefined8 *)PTR__kCFAllocatorDefault_00050398,&local_38);
  if (lVar2 != 0) {
    local_3c = 0;
    iVar1 = _SCNetworkReachabilityGetFlags(lVar2,&local_3c);
    if (iVar1 != 0) {
      objcMsg_setNetworkReachable_(*(undefined8 *)(param_1 + 0x20),extraout_x1,(local_3c & 6) == 2);
    }
    DAT_00066308 = lVar2;
    _SCNetworkReachabilitySetCallback(lVar2,FUN_0001af30,0);
    _dispatch_get_global_queue(0x11,0);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _SCNetworkReachabilitySetDispatchQueue(lVar2,uVar3);
    _objc_release(uVar3);
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_28) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x1af30  FUN_0001af30 ---- */
void FUN_0001af30(undefined8 param_1,uint param_2)

{
  undefined *local_38;
  undefined8 local_30;
  code *local_28;
  undefined *puStack_20;
  undefined local_18;
  
  local_18 = (param_2 & 6) == 2;
  local_38 = PTR___NSConcreteStackBlock_00050238;
  local_30 = 0xc0000000;
  local_28 = FUN_00022e00;
  puStack_20 = &DAT_000507a0;
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_38);
  return;
}

/* ---- 0x1b274  FUN_0001b274 ---- */
void FUN_0001b274(long param_1)

{
  long lVar1;
  long lVar2;
  undefined auVar3 [16];
  
  lVar1 = _objc_loadWeakRetained(param_1 + 0x28);
  if ((lVar1 != 0) &&
     (lVar2 = *(long *)(param_1 + 0x30), auVar3 = objcMsg_deferredGeneration(lVar1), lVar2 == auVar3._0_8_)) {
    objcMsg_refreshIfNeededWithReason_force_(lVar1,auVar3._8_8_,*(undefined8 *)(param_1 + 0x20),1);
  }
  _objc_release(lVar1);
  return;
}

/* ---- 0x1b540  FUN_0001b540 ---- */
void FUN_0001b540(long param_1)

{
  objcMsg_handleRefreshFailure(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x1ba80  FUN_0001ba80 ---- */
void FUN_0001ba80(long param_1,undefined8 param_2,undefined8 param_3,undefined8 param_4)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined *local_90;
  undefined8 local_88;
  code *local_80;
  undefined *puStack_78;
  undefined8 local_70;
  undefined8 local_68;
  undefined8 local_60;
  undefined8 local_58;
  undefined auStack_50 [8];
  undefined8 local_48;
  
  uVar1 = _objc_retain(param_2);
  uVar2 = _objc_retain(param_3);
  uVar3 = _objc_retain(param_4);
  local_90 = PTR___NSConcreteStackBlock_00050238;
  local_88 = 0xc2000000;
  local_80 = FUN_0001bbb0;
  puStack_78 = &DAT_00050d80;
  _objc_copyWeak(auStack_50,param_1 + 0x28);
  local_48 = *(undefined8 *)(param_1 + 0x30);
  local_70 = uVar2;
  local_68 = uVar3;
  local_60 = uVar1;
  local_58 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  uVar1 = _objc_retain(uVar1);
  uVar3 = _objc_retain(uVar3);
  uVar2 = _objc_retain(uVar2);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_90);
  _objc_release(local_58);
  _objc_release(local_60);
  _objc_release(local_68);
  _objc_release(local_70);
  _objc_release(uVar1);
  _objc_release(uVar3);
  _objc_release(uVar2);
  _objc_destroyWeak(auStack_50);
  return;
}

/* ---- 0x1bbb0  FUN_0001bbb0 ---- */
void FUN_0001bbb0(long param_1)

{
  int iVar1;
  long lVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  undefined8 uVar13;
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
  cfstringStruct *pcVar14;
  long lVar15;
  undefined8 uVar16;
  ulong uVar17;
  undefined auVar18 [16];
  undefined8 local_68;
  
  lVar2 = _objc_loadWeakRetained(param_1 + 0x40);
  if (lVar2 == 0) goto LAB_0001be88;
  lVar15 = *(long *)(param_1 + 0x48);
  auVar18 = objcMsg_fetchGeneration(lVar2);
  if (lVar15 != auVar18._0_8_) goto LAB_0001be88;
  objcMsg_setFetchInFlight_(lVar2,auVar18._8_8_,0);
  objcMsg_setActiveCaiyunTask_(lVar2,extraout_x1,0);
  uVar16 = *(undefined8 *)(param_1 + 0x20);
  uVar3 = _objc_opt_class(&_OBJC_CLASS___NSHTTPURLResponse);
  uVar4 = _objc_opt_isKindOfClass(uVar16,uVar3);
  uVar17 = 0;
  if ((uVar4 & 1) != 0) {
    uVar17 = objcMsg_statusCode(*(undefined8 *)(param_1 + 0x20));
  }
  if (*(long *)(param_1 + 0x28) != 0) {
    lVar15 = objcMsg_code();
    if (lVar15 != -999) {
      objcMsg_localizedDescription(*(undefined8 *)(param_1 + 0x28));
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar18._8_8_,&cf__);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar3);
      _objc_release(auVar18._0_8_);
      objcMsg_handleRefreshFailure(lVar2);
    }
    goto LAB_0001be88;
  }
  auVar18 = objcMsg_length(*(undefined8 *)(param_1 + 0x30));
  if (auVar18._0_8_ == 0) {
    uVar3 = 0;
    uVar16 = 0;
  }
  else {
    local_68 = 0;
    objcMsg_JSONObjectWithData_options_error_(&_OBJC_CLASS___NSJSONSerialization,auVar18._8_8_,*(undefined8 *)(param_1 + 0x30),0,
                 &local_68);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    uVar16 = _objc_retain(local_68);
  }
  uVar5 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
  uVar4 = _objc_opt_isKindOfClass(uVar3,uVar5);
  uVar5 = uVar3;
  if ((uVar4 & 1) == 0) {
    uVar5 = 0;
  }
  auVar18 = _objc_retain(uVar5);
  uVar5 = auVar18._0_8_;
  objcMsg_objectForKeyedSubscript_(uVar5,auVar18._8_8_,&cf_error);
  uVar6 = _objc_retainAutoreleasedReturnValue();
  uVar7 = _objc_opt_class(&_OBJC_CLASS___NSString);
  auVar18 = _objc_opt_isKindOfClass(uVar6,uVar7);
  uVar7 = 0;
  if ((auVar18 & (undefined  [16])0x1) != (undefined  [16])0x0) {
    objcMsg_objectForKeyedSubscript_(uVar5,auVar18._8_8_,&cf_error);
    uVar7 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_release(uVar6);
  objcMsg_lowercaseString(uVar7);
  auVar18 = _objc_retainAutoreleasedReturnValue();
  uVar6 = auVar18._8_8_;
  uVar8 = auVar18._0_8_;
  if ((uVar17 & 0xfffffffffffffffd) == 0x191) {
LAB_0001be00:
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar6,&cf__);
    uVar6 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar6);
    objcMsg_setRetryAttempt_(lVar2,extraout_x1_01,0);
    objcMsg_cancelPendingRefresh(lVar2);
    pcVar14 = &cf_i_N_Yl;
    uVar6 = extraout_x1_02;
LAB_0001be58:
    objcMsg_publishStatusText_(lVar2,uVar6,pcVar14);
  }
  else {
    auVar18 = objcMsg_containsString_(uVar8,uVar6,&cf_token);
    uVar6 = auVar18._8_8_;
    if ((auVar18 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_0001be00;
    auVar18 = objcMsg_containsString_(uVar8,uVar6,&cf_unauthorized);
    uVar6 = auVar18._8_8_;
    if ((auVar18 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_0001be00;
    auVar18 = objcMsg_containsString_(uVar8,uVar6,&cf_invalid);
    uVar6 = auVar18._8_8_;
    if (((auVar18 & (undefined  [16])0x1) != (undefined  [16])0x0) ||
       (iVar1 = objcMsg_containsString_(uVar8,uVar6,&cf_expired), uVar6 = extraout_x1_00, iVar1 != 0))
    goto LAB_0001be00;
    if (uVar17 == 0x1ad) {
LAB_0001bef4:
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar6,&cf__);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar6);
      objcMsg_setRetryAttempt_(lVar2,extraout_x1_04,0);
      objcMsg_cancelPendingRefresh(lVar2);
      objcMsg_latestSnapshot(lVar2);
      lVar15 = _objc_retainAutoreleasedReturnValue();
      _objc_release();
      if (lVar15 != 0) goto LAB_0001be60;
      pcVar14 = &cf_i_N_YlBlSPzTQ;
      uVar6 = extraout_x1_05;
      goto LAB_0001be58;
    }
    auVar18 = objcMsg_containsString_(uVar8,extraout_x1_00,&cf_ratelimit);
    uVar6 = auVar18._8_8_;
    if ((auVar18 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_0001bef4;
    auVar18 = objcMsg_containsString_(uVar8,uVar6,&cf_quota);
    uVar6 = auVar18._8_8_;
    if (((auVar18 & (undefined  [16])0x1) != (undefined  [16])0x0) ||
       (iVar1 = objcMsg_containsString_(uVar8,uVar6,&cf_limit), uVar6 = extraout_x1_03, iVar1 != 0))
    goto LAB_0001bef4;
    if (uVar17 - 200 < 100) {
      FUN_0001c15c(uVar5);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      lVar15 = auVar18._0_8_;
      if (lVar15 == 0) goto LAB_0001c0e0;
      objcMsg_setCurrentCityID_(lVar2,auVar18._8_8_,*(undefined8 *)(param_1 + 0x38));
      objcMsg_setRetryAttempt_(lVar2,extraout_x1_06,0);
      objcMsg_cancelPendingRefresh(lVar2);
      objcMsg_publishSnapshot_markSuccess_(lVar2,extraout_x1_07,lVar15,1);
      objcMsg_currentTempText(lVar15);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      objcMsg_conditionText(lVar15);
      uVar9 = _objc_retainAutoreleasedReturnValue();
      objcMsg_highLowText(lVar15);
      uVar10 = _objc_retainAutoreleasedReturnValue();
      objcMsg_aqiText(lVar15);
      uVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_dailyForecasts(lVar15);
      uVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_count();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_08,&cf__);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar13);
      _objc_release(uVar12);
      _objc_release(uVar11);
      _objc_release(uVar10);
      _objc_release(uVar9);
      _objc_release(uVar6);
      objcMsg_restartTimerIfAllowed(lVar2);
      _objc_release(lVar15);
    }
    else {
LAB_0001c0e0:
      objcMsg_localizedDescription(uVar16);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar18._8_8_,&cf__);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar6);
      _objc_release(auVar18._0_8_);
      objcMsg_handleRefreshFailure(lVar2);
    }
  }
LAB_0001be60:
  _objc_release(uVar8);
  _objc_release(uVar7);
  _objc_release(uVar5);
  _objc_release(uVar3);
  _objc_release(uVar16);
LAB_0001be88:
  _objc_release(lVar2);
  return;
}

/* ---- 0x1c15c  FUN_0001c15c ---- */
void FUN_0001c15c(void)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  ulong uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  long lVar11;
  long lVar12;
  undefined8 uVar13;
  undefined8 uVar14;
  undefined8 uVar15;
  undefined8 uVar16;
  long lVar17;
  long lVar18;
  undefined8 uVar19;
  undefined8 uVar20;
  ulong uVar21;
  ulong uVar22;
  cfstringStruct *pcVar23;
  cfstringStruct *pcVar24;
  undefined8 uVar25;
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
  double dVar26;
  double dVar27;
  undefined auVar28 [16];
  undefined auVar29 [16];
  undefined8 local_a8;
  cfstringStruct *local_a0;
  cfstringStruct *pcStack_98;
  undefined8 local_90;
  undefined8 uStack_88;
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  uVar2 = _objc_retain();
  uVar3 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
  auVar28 = _objc_opt_isKindOfClass(uVar2,uVar3);
  if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    uVar3 = 0;
    goto LAB_0001d730;
  }
  objcMsg_objectForKeyedSubscript_(uVar2,auVar28._8_8_,&cf_status);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  uVar3 = _objc_opt_class(&_OBJC_CLASS___NSString);
  auVar28 = _objc_opt_isKindOfClass(uVar4,uVar3);
  if (((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) ||
     (iVar1 = objcMsg_isEqualToString_(uVar4,auVar28._8_8_,&cf_ok), iVar1 == 0)) {
    uVar3 = 0;
  }
  else {
    objcMsg_objectForKeyedSubscript_(uVar2,extraout_x1,&cf_result);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    uVar3 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
    auVar28 = _objc_opt_isKindOfClass(uVar5,uVar3);
    if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
      uVar3 = 0;
    }
    else {
      objcMsg_objectForKeyedSubscript_(uVar5,auVar28._8_8_,&cf_realtime);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      uVar3 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
      uVar7 = _objc_opt_isKindOfClass(uVar6,uVar3);
      if ((uVar7 & 1) == 0) {
        uVar3 = 0;
      }
      else {
        auVar28 = _objc_alloc_init(&objc::class_t::DIWeatherSnapshot);
        uVar8 = auVar28._0_8_;
        objcMsg_objectForKeyedSubscript_(uVar6,auVar28._8_8_,&cf_temperature);
        uVar9 = _objc_retainAutoreleasedReturnValue();
        uVar3 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
        auVar28 = _objc_opt_isKindOfClass(uVar9,uVar3);
        uVar3 = auVar28._8_8_;
        if ((auVar28 & (undefined  [16])0x1) != (undefined  [16])0x0) {
          objcMsg_doubleValue(uVar9);
          FUN_00021d1c();
          auVar28 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setCurrentTempText_(uVar8,auVar28._8_8_,auVar28._0_8_);
          _objc_release(auVar28._0_8_);
          uVar3 = extraout_x1_00;
        }
        objcMsg_objectForKeyedSubscript_(uVar6,uVar3,&cf_skycon);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        uVar10 = _objc_opt_class(&_OBJC_CLASS___NSString);
        auVar28 = _objc_opt_isKindOfClass(uVar3,uVar10);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          uVar10 = 0;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar6,auVar28._8_8_,&cf_skycon);
          _objc_retainAutoreleasedReturnValue();
          uVar10 = _objc_retain();
          _objc_release();
        }
        _objc_release(uVar3);
        FUN_00021d94(uVar10);
        auVar28 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setConditionText_(uVar8,auVar28._8_8_,auVar28._0_8_);
        _objc_release(auVar28._0_8_);
        FUN_00021e34(0x4034000000000000,uVar10);
        auVar28 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setConditionIcon_(uVar8,auVar28._8_8_,auVar28._0_8_);
        _objc_release(auVar28._0_8_);
        objcMsg_objectForKeyedSubscript_(uVar6,extraout_x1_01,&cf_air_quality);
        lVar11 = _objc_retainAutoreleasedReturnValue();
        uVar3 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
        auVar28 = _objc_opt_isKindOfClass(lVar11,uVar3);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
LAB_0001c85c:
          _objc_release(lVar11);
          uVar3 = extraout_x1_07;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar6,auVar28._8_8_,&cf_air_quality);
          _objc_retainAutoreleasedReturnValue();
          lVar12 = _objc_retain();
          _objc_release();
          _objc_release(lVar11);
          uVar3 = extraout_x1_02;
          if (lVar12 != 0) {
            objcMsg_objectForKeyedSubscript_(lVar12,extraout_x1_02,&cf_aqi);
            uVar3 = _objc_retainAutoreleasedReturnValue();
            uVar13 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
            auVar28 = _objc_opt_isKindOfClass(uVar3,uVar13);
            if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
              uVar13 = 0;
            }
            else {
              objcMsg_objectForKeyedSubscript_(lVar12,auVar28._8_8_,&cf_aqi);
              _objc_retainAutoreleasedReturnValue();
              uVar13 = _objc_retain();
              _objc_release();
            }
            _objc_release(uVar3);
            objcMsg_objectForKeyedSubscript_(lVar12,extraout_x1_03,&cf_description);
            uVar3 = _objc_retainAutoreleasedReturnValue();
            uVar14 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
            auVar28 = _objc_opt_isKindOfClass(uVar3,uVar14);
            if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
              uVar14 = 0;
            }
            else {
              objcMsg_objectForKeyedSubscript_(lVar12,auVar28._8_8_,&cf_description);
              _objc_retainAutoreleasedReturnValue();
              uVar14 = _objc_retain();
              _objc_release();
            }
            _objc_release(uVar3);
            objcMsg_objectForKeyedSubscript_(uVar13,extraout_x1_04,&cf_chn);
            uVar15 = _objc_retainAutoreleasedReturnValue();
            uVar3 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
            auVar28 = _objc_opt_isKindOfClass(uVar15,uVar3);
            uVar3 = auVar28._8_8_;
            if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
LAB_0001c5a8:
              objcMsg_objectForKeyedSubscript_(uVar13,uVar3,&cf_usa);
              uVar3 = _objc_retainAutoreleasedReturnValue();
              uVar16 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
              uVar7 = _objc_opt_isKindOfClass(uVar3,uVar16);
              if ((uVar7 & 1) == 0) {
                uVar7 = 0;
              }
              else {
                dVar26 = (double)objcMsg_doubleValue(uVar3);
                uVar7 = (ulong)dVar26;
                if (((dVar26 == -NAN || (long)dVar26 + 1 < 0 != SCARRY8((long)dVar26,1)) ||
                    0x3fe < ((ulong)dVar26 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35) &&
                    0xffffffffffffe < (long)dVar26 - 1U) {
                  uVar7 = 0;
                }
              }
              _objc_release(uVar3);
              uVar3 = extraout_x1_06;
            }
            else {
              dVar26 = (double)objcMsg_doubleValue(uVar15);
              uVar7 = (ulong)dVar26 & 0x7fffffffffffffff;
              uVar3 = extraout_x1_05;
              if (((0x7ff0000000000000 < uVar7 ||
                   (uVar7 == 0x7ff0000000000000 ||
                   (uVar7 == 0 ||
                   (long)dVar26 < 0 && ((ulong)dVar26 & 0x7fffffffffffffff) - 1 < 0xfffffffffffff)))
                   || (long)dVar26 < 0 &&
                      ((ulong)dVar26 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35 < 0x3ff) ||
                 (uVar7 = (ulong)dVar26, uVar7 == 0)) goto LAB_0001c5a8;
            }
            objcMsg_objectForKeyedSubscript_(uVar14,uVar3,&cf_chn);
            uVar3 = _objc_retainAutoreleasedReturnValue();
            uVar16 = _objc_opt_class(&_OBJC_CLASS___NSString);
            auVar28 = _objc_opt_isKindOfClass(uVar3,uVar16);
            if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
              lVar11 = 0;
            }
            else {
              objcMsg_objectForKeyedSubscript_(uVar14,auVar28._8_8_,&cf_chn);
              _objc_retainAutoreleasedReturnValue();
              lVar11 = _objc_retain();
              _objc_release();
            }
            _objc_release(uVar3);
            lVar17 = objcMsg_length(lVar11);
            lVar18 = lVar11;
            if ((uVar7 != 0) && (lVar17 == 0)) {
              pcVar23 = &cf__alg;
              if (300 < uVar7) {
                pcVar23 = &cf__Nalg;
              }
              pcVar24 = &cf__N_alg;
              if (200 < uVar7) {
                pcVar24 = pcVar23;
              }
              pcVar23 = &cf___alg;
              if (0x96 < uVar7) {
                pcVar23 = pcVar24;
              }
              pcVar24 = &cf_o;
              if (100 < uVar7) {
                pcVar24 = pcVar23;
              }
              pcVar23 = &cf_O;
              if (0x32 < uVar7) {
                pcVar23 = pcVar24;
              }
              lVar18 = _objc_retain(pcVar23);
              _objc_release(lVar11);
            }
            auVar28 = objcMsg_length(lVar18);
            lVar11 = auVar28._0_8_;
            if (auVar28._0_8_ == 0) {
LAB_0001c760:
              uVar3 = _objc_retain(lVar11);
            }
            else {
              auVar28 = objcMsg_hasPrefix_(lVar18,auVar28._8_8_,&cf_zzl);
              lVar11 = lVar18;
              if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) goto LAB_0001c760;
              objcMsg_substringFromIndex_(lVar18,auVar28._8_8_,2);
              _objc_retainAutoreleasedReturnValue();
              uVar3 = _objc_retain();
              _objc_release();
            }
            auVar28 = objcMsg_length(uVar3);
            if ((uVar7 == 0) || (auVar28._0_8_ == 0)) {
              auVar28 = objcMsg_length(uVar3);
              if (auVar28._0_8_ == 0) {
                if (uVar7 != 0) {
                  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar28._8_8_,&cf_AQI_llu);
                  auVar28 = _objc_retainAutoreleasedReturnValue();
                  goto LAB_0001c7a8;
                }
              }
              else {
                objcMsg_setAqiText_(uVar8,auVar28._8_8_,uVar3);
              }
            }
            else {
              objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar28._8_8_,&cf____llu);
              auVar28 = _objc_retainAutoreleasedReturnValue();
LAB_0001c7a8:
              objcMsg_setAqiText_(uVar8,auVar28._8_8_,auVar28._0_8_);
              _objc_release(auVar28._0_8_);
            }
            objcMsg_aqiText(uVar8);
            uVar16 = _objc_retainAutoreleasedReturnValue();
            lVar11 = objcMsg_length();
            _objc_release(uVar16);
            if (lVar11 != 0) {
              FUN_00021fc0(uVar7);
              auVar28 = _objc_retainAutoreleasedReturnValue();
              objcMsg_setAqiColor_(uVar8,auVar28._8_8_,auVar28._0_8_);
              _objc_release(auVar28._0_8_);
            }
            _objc_release(uVar3);
            _objc_release(lVar18);
            _objc_release(uVar15);
            _objc_release(uVar14);
            _objc_release(uVar13);
            lVar11 = lVar12;
            goto LAB_0001c85c;
          }
        }
        objcMsg_objectForKeyedSubscript_(uVar5,uVar3,&cf_daily);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        uVar13 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
        auVar28 = _objc_opt_isKindOfClass(uVar3,uVar13);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          uVar13 = 0;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar5,auVar28._8_8_,&cf_daily);
          _objc_retainAutoreleasedReturnValue();
          uVar13 = _objc_retain();
          _objc_release();
        }
        _objc_release(uVar3);
        objcMsg_objectForKeyedSubscript_(uVar13,extraout_x1_08,&cf_temperature);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        uVar14 = _objc_opt_class(&_OBJC_CLASS___NSArray);
        auVar28 = _objc_opt_isKindOfClass(uVar3,uVar14);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          local_a8 = 0;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar13,auVar28._8_8_,&cf_temperature);
          _objc_retainAutoreleasedReturnValue();
          local_a8 = _objc_retain();
          _objc_release();
        }
        _objc_release(uVar3);
        objcMsg_objectForKeyedSubscript_(uVar13,extraout_x1_09,&cf_skycon_08h_20h);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        uVar14 = _objc_opt_class(&_OBJC_CLASS___NSArray);
        auVar28 = _objc_opt_isKindOfClass(uVar3,uVar14);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          uVar14 = 0;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar13,auVar28._8_8_,&cf_skycon_08h_20h);
          _objc_retainAutoreleasedReturnValue();
          uVar14 = _objc_retain();
          _objc_release();
        }
        _objc_release(uVar3);
        auVar28 = objcMsg_count(uVar14);
        uVar15 = uVar14;
        if (auVar28._0_8_ == 0) {
          objcMsg_objectForKeyedSubscript_(uVar13,auVar28._8_8_,&cf_skycon);
          uVar3 = _objc_retainAutoreleasedReturnValue();
          uVar16 = _objc_opt_class(&_OBJC_CLASS___NSArray);
          uVar7 = _objc_opt_isKindOfClass(uVar3,uVar16);
          _objc_release(uVar3);
          if ((uVar7 & 1) != 0) {
            objcMsg_objectForKeyedSubscript_(uVar13,extraout_x1_10,&cf_skycon);
            uVar15 = _objc_retainAutoreleasedReturnValue();
            _objc_release(uVar14);
          }
        }
        auVar28 = objcMsg_count(local_a8);
        if (auVar28._0_8_ != 0) {
          objcMsg_objectAtIndexedSubscript_(local_a8,auVar28._8_8_,0);
          uVar3 = _objc_retainAutoreleasedReturnValue();
          uVar14 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
          uVar7 = _objc_opt_isKindOfClass(uVar3,uVar14);
          _objc_release(uVar3);
          if ((uVar7 & 1) != 0) {
            objcMsg_objectAtIndexedSubscript_(local_a8,extraout_x1_11,0);
            auVar28 = _objc_retainAutoreleasedReturnValue();
            uVar3 = auVar28._0_8_;
            objcMsg_objectForKeyedSubscript_(uVar3,auVar28._8_8_,&cf_min);
            uVar14 = _objc_retainAutoreleasedReturnValue();
            uVar16 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
            auVar28 = _objc_opt_isKindOfClass(uVar14,uVar16);
            uVar16 = 0;
            if ((auVar28 & (undefined  [16])0x1) != (undefined  [16])0x0) {
              objcMsg_objectForKeyedSubscript_(uVar3,auVar28._8_8_,&cf_min);
              uVar19 = _objc_retainAutoreleasedReturnValue();
              objcMsg_doubleValue();
              FUN_00021d1c();
              _objc_retainAutoreleasedReturnValue();
              uVar16 = _objc_retain();
              _objc_release();
              _objc_release(uVar19);
            }
            _objc_release(uVar14);
            objcMsg_objectForKeyedSubscript_(uVar3,extraout_x1_12,&cf_max);
            uVar14 = _objc_retainAutoreleasedReturnValue();
            uVar19 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
            auVar28 = _objc_opt_isKindOfClass(uVar14,uVar19);
            if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
              uVar19 = 0;
            }
            else {
              objcMsg_objectForKeyedSubscript_(uVar3,auVar28._8_8_,&cf_max);
              uVar20 = _objc_retainAutoreleasedReturnValue();
              objcMsg_doubleValue();
              FUN_00021d1c();
              _objc_retainAutoreleasedReturnValue();
              uVar19 = _objc_retain();
              _objc_release();
              _objc_release(uVar20);
            }
            _objc_release(uVar14);
            lVar11 = objcMsg_length(uVar19);
            if (lVar11 == 0) {
LAB_0001cbec:
              auVar28 = objcMsg_length(uVar19);
              if (auVar28._0_8_ == 0) {
                auVar28 = objcMsg_length(uVar16);
                if (auVar28._0_8_ != 0) {
                  objcMsg_setHighLowText_(uVar8,auVar28._8_8_,uVar16);
                }
              }
              else {
                objcMsg_setHighLowText_(uVar8,auVar28._8_8_,uVar19);
              }
            }
            else {
              auVar28 = objcMsg_length(uVar16);
              if (auVar28._0_8_ == 0) goto LAB_0001cbec;
              objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar28._8_8_,&cf______);
              auVar28 = _objc_retainAutoreleasedReturnValue();
              objcMsg_setHighLowText_(uVar8,auVar28._8_8_,auVar28._0_8_);
              _objc_release(auVar28._0_8_);
            }
            _objc_release(uVar19);
            _objc_release(uVar16);
            _objc_release(uVar3);
          }
        }
        auVar28 = objcMsg_count(local_a8);
        uVar3 = auVar28._8_8_;
        if (1 < auVar28._0_8_) {
          uVar21 = objcMsg_count(local_a8);
          auVar28 = objcMsg_count(local_a8);
          uVar7 = (ulong)(3 < uVar21);
          uVar22 = 3;
          if (3 < uVar21) {
            uVar22 = 4;
          }
          uVar21 = auVar28._0_8_;
          if (uVar22 <= auVar28._0_8_) {
            uVar21 = uVar22;
          }
          objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar28._8_8_,3);
          auVar28 = _objc_retainAutoreleasedReturnValue();
          uVar3 = auVar28._8_8_;
          uVar14 = auVar28._0_8_;
          if (uVar7 < uVar21) {
            do {
              objcMsg_objectAtIndexedSubscript_(local_a8,uVar3,uVar7);
              uVar16 = _objc_retainAutoreleasedReturnValue();
              uVar3 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
              auVar28 = _objc_opt_isKindOfClass(uVar16,uVar3);
              if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
                lVar11 = 0;
LAB_0001ceb0:
                _objc_release(uVar16);
              }
              else {
                objcMsg_objectAtIndexedSubscript_(local_a8,auVar28._8_8_,uVar7);
                _objc_retainAutoreleasedReturnValue();
                lVar11 = _objc_retain();
                _objc_release();
                _objc_release(uVar16);
                if (lVar11 != 0) {
                  objcMsg_objectForKeyedSubscript_(lVar11,extraout_x1_13,&cf_min);
                  uVar16 = _objc_retainAutoreleasedReturnValue();
                  uVar3 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
                  auVar28 = _objc_opt_isKindOfClass(uVar16,uVar3);
                  if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) goto LAB_0001ceb0;
                  objcMsg_objectForKeyedSubscript_(lVar11,auVar28._8_8_,&cf_max);
                  uVar3 = _objc_retainAutoreleasedReturnValue();
                  uVar19 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
                  uVar22 = _objc_opt_isKindOfClass(uVar3,uVar19);
                  _objc_release(uVar3);
                  _objc_release(uVar16);
                  if ((uVar22 & 1) != 0) {
                    objcMsg_objectForKeyedSubscript_(lVar11,extraout_x1_14,&cf_min);
                    uVar3 = _objc_retainAutoreleasedReturnValue();
                    dVar26 = (double)objcMsg_doubleValue();
                    _objc_release(uVar3);
                    objcMsg_objectForKeyedSubscript_(lVar11,extraout_x1_15,&cf_max);
                    uVar3 = _objc_retainAutoreleasedReturnValue();
                    dVar27 = (double)objcMsg_doubleValue();
                    _objc_release(uVar3);
                    if ((ABS(dVar26) != INFINITY) && (ABS(dVar27) != INFINITY)) {
                      auVar28 = objcMsg_count(uVar15);
                      if (uVar7 < auVar28._0_8_) {
                        objcMsg_objectAtIndexedSubscript_(uVar15,auVar28._8_8_,uVar7);
                        uVar3 = _objc_retainAutoreleasedReturnValue();
                        uVar16 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
                        uVar22 = _objc_opt_isKindOfClass(uVar3,uVar16);
                        _objc_release(uVar3);
                        if ((uVar22 & 1) == 0) {
                          uVar16 = 0;
                        }
                        else {
                          objcMsg_objectAtIndexedSubscript_(uVar15,extraout_x1_16,uVar7);
                          auVar28 = _objc_retainAutoreleasedReturnValue();
                          objcMsg_objectForKeyedSubscript_(auVar28._0_8_,auVar28._8_8_,&cf_value);
                          uVar3 = _objc_retainAutoreleasedReturnValue();
                          _objc_release(auVar28._0_8_);
                          uVar16 = _objc_opt_class(&_OBJC_CLASS___NSString);
                          uVar22 = _objc_opt_isKindOfClass(uVar3,uVar16);
                          if ((uVar22 & 1) == 0) {
                            uVar16 = 0;
                          }
                          else {
                            uVar16 = _objc_retain(uVar3);
                          }
                          _objc_release(uVar3);
                        }
                      }
                      else {
                        uVar16 = 0;
                      }
                      auVar28 = _objc_alloc_init(&objc::class_t::DIDailyForecast);
                      uVar3 = auVar28._0_8_;
                      if (uVar7 == 0) {
                        objcMsg_setWeekday_(uVar3,auVar28._8_8_,&cf_N_Y);
                      }
                      else {
                        objcMsg_objectForKeyedSubscript_(lVar11,auVar28._8_8_,&cf_date);
                        uVar19 = _objc_retainAutoreleasedReturnValue();
                        uVar20 = _objc_opt_class(&_OBJC_CLASS___NSString);
                        auVar28 = _objc_opt_isKindOfClass(uVar19,uVar20);
                        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
                          uVar20 = 0;
                        }
                        else {
                          objcMsg_objectForKeyedSubscript_(lVar11,auVar28._8_8_,&cf_date);
                          _objc_retainAutoreleasedReturnValue();
                          uVar20 = _objc_retain();
                          _objc_release();
                        }
                        _objc_release(uVar19);
                        uVar19 = _objc_retain(uVar20);
                        uVar20 = _objc_opt_class(&_OBJC_CLASS___NSString);
                        uVar22 = _objc_opt_isKindOfClass(uVar19,uVar20);
                        pcVar23 = &cf___;
                        if ((uVar22 & 1) != 0) {
                          auVar28 = objcMsg_length(uVar19);
                          if (9 < auVar28._0_8_) {
                            objcMsg_substringToIndex_(uVar19,auVar28._8_8_,10);
                            auVar28 = _objc_retainAutoreleasedReturnValue();
                            uVar20 = auVar28._8_8_;
                            if (DAT_00066348 != -1) {
                              _dispatch_once(&DAT_00066348,&PTR___NSConcreteGlobalBlock_00050f40);
                              uVar20 = extraout_x1_20;
                            }
                            objcMsg_dateFromString_(DAT_00066338,uVar20,auVar28._0_8_);
                            auVar29 = _objc_retainAutoreleasedReturnValue();
                            lVar12 = auVar29._0_8_;
                            if (lVar12 != 0) {
                              objcMsg_component_fromDate_(DAT_00066340,auVar29._8_8_,0x200,lVar12);
                              FUN_000229c8();
                              pcVar23 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
                            }
                            _objc_release(lVar12);
                            _objc_release(auVar28._0_8_);
                          }
                        }
                        _objc_release(uVar19);
                        objcMsg_setWeekday_(uVar3,extraout_x1_18,pcVar23);
                        _objc_release(pcVar23);
                        _objc_release(uVar19);
                      }
                      FUN_00021d1c(dVar26);
                      auVar28 = _objc_retainAutoreleasedReturnValue();
                      pcVar24 = auVar28._0_8_;
                      pcVar23 = &cf___;
                      if (pcVar24 != (cfstringStruct *)0x0) {
                        pcVar23 = pcVar24;
                      }
                      objcMsg_setLowText_(uVar3,auVar28._8_8_,pcVar23);
                      _objc_release(pcVar24);
                      FUN_00021d1c(dVar27);
                      auVar28 = _objc_retainAutoreleasedReturnValue();
                      pcVar24 = auVar28._0_8_;
                      pcVar23 = &cf___;
                      if (pcVar24 != (cfstringStruct *)0x0) {
                        pcVar23 = pcVar24;
                      }
                      objcMsg_setHighText_(uVar3,auVar28._8_8_,pcVar23);
                      _objc_release(pcVar24);
                      objcMsg_setLowValue_(dVar26,uVar3);
                      objcMsg_setHighValue_(dVar27,uVar3);
                      FUN_00021e34(0x4030000000000000,uVar16);
                      auVar28 = _objc_retainAutoreleasedReturnValue();
                      objcMsg_setIcon_(uVar3,auVar28._8_8_,auVar28._0_8_);
                      _objc_release(auVar28._0_8_);
                      objcMsg_addObject_(uVar14,extraout_x1_19,uVar3);
                      _objc_release(uVar3);
                      goto LAB_0001ceb0;
                    }
                  }
                }
              }
              _objc_release(lVar11);
              uVar7 = uVar7 + 1;
              uVar3 = extraout_x1_17;
            } while (uVar21 != uVar7);
          }
          auVar28 = objcMsg_count(uVar14);
          if (auVar28._0_8_ == 0) {
            objcMsg_setDailyForecasts_(uVar8,auVar28._8_8_,0);
          }
          else {
            auVar28 = objcMsg_copy(uVar14);
            objcMsg_setDailyForecasts_(uVar8,auVar28._8_8_,auVar28._0_8_);
            _objc_release(auVar28._0_8_);
          }
          _objc_release(uVar14);
          uVar3 = extraout_x1_21;
        }
        objcMsg_objectForKeyedSubscript_(uVar5,uVar3,&cf_hourly);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        uVar14 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
        auVar28 = _objc_opt_isKindOfClass(uVar3,uVar14);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          uVar14 = 0;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar5,auVar28._8_8_,&cf_hourly);
          _objc_retainAutoreleasedReturnValue();
          uVar14 = _objc_retain();
          _objc_release();
        }
        _objc_release(uVar3);
        objcMsg_objectForKeyedSubscript_(uVar14,extraout_x1_22,&cf_skycon);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        uVar16 = _objc_opt_class(&_OBJC_CLASS___NSArray);
        auVar28 = _objc_opt_isKindOfClass(uVar3,uVar16);
        if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          uVar16 = 0;
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar14,auVar28._8_8_,&cf_skycon);
          _objc_retainAutoreleasedReturnValue();
          uVar16 = _objc_retain();
          _objc_release();
        }
        _objc_release(uVar3);
        auVar28 = objcMsg_count(uVar16);
        if (1 < auVar28._0_8_) {
          objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar28._8_8_,0xc);
          uVar3 = _objc_retainAutoreleasedReturnValue();
          uVar7 = objcMsg_count(uVar16);
          if (1 < uVar7) {
            uVar7 = 1;
            do {
              auVar28 = objcMsg_count(uVar3);
              if (0xb < auVar28._0_8_) break;
              objcMsg_objectAtIndexedSubscript_(uVar16,auVar28._8_8_,uVar7);
              lVar11 = _objc_retainAutoreleasedReturnValue();
              uVar19 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
              auVar28 = _objc_opt_isKindOfClass(lVar11,uVar19);
              if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
LAB_0001d424:
                _objc_release(lVar11);
              }
              else {
                objcMsg_objectAtIndexedSubscript_(uVar16,auVar28._8_8_,uVar7);
                _objc_retainAutoreleasedReturnValue();
                lVar12 = _objc_retain();
                _objc_release();
                _objc_release(lVar11);
                if (lVar12 != 0) {
                  objcMsg_objectForKeyedSubscript_(lVar12,extraout_x1_23,&cf_datetime);
                  uVar19 = _objc_retainAutoreleasedReturnValue();
                  FUN_000220e8();
                  uVar20 = _objc_retainAutoreleasedReturnValue();
                  _objc_release(uVar19);
                  objcMsg_objectForKeyedSubscript_(lVar12,extraout_x1_24,&cf_value);
                  uVar19 = _objc_retainAutoreleasedReturnValue();
                  FUN_00021d94();
                  uVar25 = _objc_retainAutoreleasedReturnValue();
                  _objc_release(uVar19);
                  lVar11 = objcMsg_length(uVar20);
                  if (lVar11 != 0) {
                    auVar28 = objcMsg_length(uVar25);
                    if (auVar28._0_8_ != 0) {
                      local_a0 = &cf_time;
                      pcStack_98 = &cf_cond;
                      local_90 = uVar20;
                      uStack_88 = uVar25;
                      objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar28._8_8_,&local_90,&local_a0,2);
                      auVar28 = _objc_retainAutoreleasedReturnValue();
                      objcMsg_addObject_(uVar3,auVar28._8_8_,auVar28._0_8_);
                      _objc_release(auVar28._0_8_);
                    }
                  }
                  _objc_release(uVar25);
                  _objc_release(uVar20);
                  lVar11 = lVar12;
                  goto LAB_0001d424;
                }
              }
              uVar7 = uVar7 + 1;
              uVar22 = objcMsg_count(uVar16);
            } while (uVar7 < uVar22);
          }
          FUN_000222f4(uVar3);
          auVar28 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setTrendText_(uVar8,auVar28._8_8_,auVar28._0_8_);
          _objc_release(auVar28._0_8_);
          _objc_release(uVar3);
        }
        objcMsg_trendText(uVar8);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        lVar11 = objcMsg_length();
        _objc_release(uVar3);
        if (lVar11 == 0) {
          objcMsg_objectForKeyedSubscript_(uVar14,extraout_x1_25,&cf_description);
          uVar3 = _objc_retainAutoreleasedReturnValue();
          uVar19 = _objc_opt_class(&_OBJC_CLASS___NSString);
          auVar28 = _objc_opt_isKindOfClass(uVar3,uVar19);
          if ((auVar28 & (undefined  [16])0x1) == (undefined  [16])0x0) {
            uVar19 = 0;
          }
          else {
            objcMsg_objectForKeyedSubscript_(uVar14,auVar28._8_8_,&cf_description);
            _objc_retainAutoreleasedReturnValue();
            uVar19 = _objc_retain();
            _objc_release();
          }
          _objc_release(uVar3);
          auVar28 = objcMsg_length(uVar19);
          uVar3 = uVar19;
          if (auVar28._0_8_ == 0) {
            objcMsg_objectForKeyedSubscript_(uVar5,auVar28._8_8_,&cf_forecast_keypoint);
            uVar20 = _objc_retainAutoreleasedReturnValue();
            uVar25 = _objc_opt_class(&_OBJC_CLASS___NSString);
            uVar7 = _objc_opt_isKindOfClass(uVar20,uVar25);
            _objc_release(uVar20);
            if ((uVar7 & 1) != 0) {
              objcMsg_objectForKeyedSubscript_(uVar5,extraout_x1_26,&cf_forecast_keypoint);
              uVar3 = _objc_retainAutoreleasedReturnValue();
              _objc_release(uVar19);
            }
          }
          lVar11 = objcMsg_length(uVar3);
          if (lVar11 != 0) {
            objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
            auVar28 = _objc_retainAutoreleasedReturnValue();
            objcMsg_stringByTrimmingCharactersInSet_(uVar3,auVar28._8_8_,auVar28._0_8_);
            auVar29 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setTrendText_(uVar8,auVar29._8_8_,auVar29._0_8_);
            _objc_release(auVar29._0_8_);
            _objc_release(auVar28._0_8_);
          }
          _objc_release(uVar3);
        }
        objcMsg_currentTempText(uVar8);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        auVar28 = objcMsg_length();
        if (auVar28._0_8_ == 0) {
          objcMsg_conditionText(uVar8);
          uVar19 = _objc_retainAutoreleasedReturnValue();
          auVar28 = objcMsg_length();
          if (auVar28._0_8_ == 0) {
            objcMsg_highLowText(uVar8);
            uVar20 = _objc_retainAutoreleasedReturnValue();
            auVar28 = objcMsg_length();
            objcMsg_setHasData_(uVar8,auVar28._8_8_,auVar28._0_8_ != 0);
            _objc_release(uVar20);
          }
          else {
            objcMsg_setHasData_(uVar8,auVar28._8_8_,1);
          }
          _objc_release(uVar19);
        }
        else {
          objcMsg_setHasData_(uVar8,auVar28._8_8_,1);
        }
        _objc_release(uVar3);
        iVar1 = objcMsg_hasData(uVar8);
        if (iVar1 == 0) {
          uVar3 = 0;
        }
        else {
          objcMsg_date(&_OBJC_CLASS___NSDate);
          auVar28 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setUpdatedAt_(uVar8,auVar28._8_8_,auVar28._0_8_);
          _objc_release(auVar28._0_8_);
          uVar3 = _objc_retain(uVar8);
        }
        _objc_release(uVar16);
        _objc_release(uVar14);
        _objc_release(uVar15);
        _objc_release(local_a8);
        _objc_release(uVar13);
        _objc_release(uVar10);
        _objc_release(uVar9);
        _objc_release(uVar8);
      }
      _objc_release(uVar6);
    }
    _objc_release(uVar5);
  }
  _objc_release(uVar4);
LAB_0001d730:
  _objc_release(uVar2);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_80) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  _objc_autoreleaseReturnValue(uVar3);
  return;
}

/* ---- 0x1d7cc  FUN_0001d7cc ---- */
void FUN_0001d7cc(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  _objc_retain(*(undefined8 *)(param_2 + 0x30));
  _objc_retain(*(undefined8 *)(param_2 + 0x38));
  _objc_copyWeak(param_1 + 0x40,param_2 + 0x40);
  return;
}

/* ---- 0x1d814  FUN_0001d814 ---- */
void FUN_0001d814(long param_1)

{
  _objc_destroyWeak(param_1 + 0x40);
  _objc_release(*(undefined8 *)(param_1 + 0x38));
  _objc_release(*(undefined8 *)(param_1 + 0x30));
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x1dbc8  FUN_0001dbc8 ---- */
void FUN_0001dbc8(long param_1,undefined param_2,undefined8 param_3)

{
  undefined8 uVar1;
  undefined *local_80;
  undefined8 local_78;
  code *local_70;
  undefined *puStack_68;
  undefined8 local_60;
  undefined8 local_58;
  undefined8 local_50;
  undefined auStack_48 [8];
  undefined8 local_40;
  undefined local_38;
  
  uVar1 = _objc_retain(param_3);
  local_80 = PTR___NSConcreteStackBlock_00050238;
  local_78 = 0xc2000000;
  local_70 = FUN_0001dcac;
  puStack_68 = &DAT_00050de0;
  _objc_copyWeak(auStack_48,param_1 + 0x30);
  local_40 = *(undefined8 *)(param_1 + 0x38);
  local_60 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  local_58 = _objc_retain(*(undefined8 *)(param_1 + 0x28));
  local_50 = uVar1;
  local_38 = param_2;
  uVar1 = _objc_retain(uVar1);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_80);
  _objc_release(local_50);
  _objc_release(local_58);
  _objc_release(local_60);
  _objc_release(uVar1);
  _objc_destroyWeak(auStack_48);
  return;
}

/* ---- 0x1dcac  FUN_0001dcac ---- */
void FUN_0001dcac(long param_1)

{
  long lVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  long lVar8;
  long lVar9;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  long lVar10;
  undefined auVar11 [16];
  undefined8 local_70;
  
  lVar1 = _objc_loadWeakRetained(param_1 + 0x38);
  if (lVar1 == 0) goto LAB_0001e290;
  lVar10 = *(long *)(param_1 + 0x40);
  auVar11 = objcMsg_fetchGeneration(lVar1);
  if (lVar10 != auVar11._0_8_) goto LAB_0001e290;
  objcMsg_setFetchInFlight_(lVar1,auVar11._8_8_,0);
  lVar10 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  if (lVar10 == 0) {
LAB_0001dd4c:
    uVar2 = 0;
  }
  else {
    uVar2 = _NSSelectorFromString(&cf_forecastModel);
    uVar3 = _objc_opt_respondsToSelector(lVar10,uVar2);
    if ((uVar3 & 1) == 0) goto LAB_0001dd4c;
    _objc_msgSend(lVar10,uVar2);
    uVar2 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_release(lVar10);
  FUN_0001e2b4(uVar2);
  auVar11 = _objc_retainAutoreleasedReturnValue();
  lVar10 = auVar11._0_8_;
  if (lVar10 == 0) {
    objcMsg_localizedDescription(*(undefined8 *)(param_1 + 0x30));
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar11._8_8_,&cf_V1Y_);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar4);
    _objc_release(auVar11._0_8_);
    objcMsg_handleRefreshFailure(lVar1);
  }
  else {
    objcMsg_setCurrentCityID_(lVar1,auVar11._8_8_,*(undefined8 *)(param_1 + 0x28));
    objcMsg_setRetryAttempt_(lVar1,extraout_x1,0);
    objcMsg_cancelPendingRefresh(lVar1);
    objcMsg_publishSnapshot_markSuccess_(lVar1,extraout_x1_00,lVar10,1);
    objcMsg_currentTempText(lVar10);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_conditionText(lVar10);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_highLowText(lVar10);
    uVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_aqiText(lVar10);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar11._8_8_,&cf_VbR);
    uVar7 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar7);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar6);
    _objc_release(uVar5);
    _objc_release(uVar4);
    objcMsg_aqiText(lVar10);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    lVar8 = objcMsg_length();
    _objc_release(uVar4);
    if (lVar8 == 0) {
      lVar8 = _objc_retain(uVar2);
      if (lVar8 == 0) {
LAB_0001df64:
        uVar4 = 0;
      }
      else {
        uVar4 = _NSSelectorFromString(&cf_airQualityConditions);
        uVar3 = _objc_opt_respondsToSelector(lVar8,uVar4);
        if ((uVar3 & 1) == 0) goto LAB_0001df64;
        _objc_msgSend(lVar8,uVar4);
        uVar4 = _objc_retainAutoreleasedReturnValue();
      }
      _objc_release(lVar8);
      uVar5 = _objc_retain(lVar8);
      if (lVar8 == 0) {
LAB_0001dfbc:
        uVar6 = 0;
      }
      else {
        uVar6 = _NSSelectorFromString(&cf_city);
        uVar3 = _objc_opt_respondsToSelector(uVar5,uVar6);
        if ((uVar3 & 1) == 0) goto LAB_0001dfbc;
        _objc_msgSend(uVar5,uVar6);
        uVar6 = _objc_retainAutoreleasedReturnValue();
      }
      _objc_release(uVar5);
      lVar8 = _objc_retain(uVar4);
      if (lVar8 != 0) {
        uVar4 = _NSSelectorFromString(&cf_temporarilyUnavailable);
        uVar3 = _objc_opt_respondsToSelector(lVar8,uVar4);
        if ((uVar3 & 1) != 0) {
          _objc_msgSend(lVar8,uVar4);
        }
      }
      _objc_release(lVar8);
      uVar4 = _objc_retain(lVar8);
      if (lVar8 != 0) {
        uVar5 = _NSSelectorFromString(&cf_localizedAirQualityIndex);
        uVar3 = _objc_opt_respondsToSelector(uVar4,uVar5);
        if ((uVar3 & 1) != 0) {
          _objc_msgSend(uVar4,uVar5);
        }
      }
      _objc_release(uVar4);
      uVar4 = _objc_retain(uVar4);
      if (lVar8 != 0) {
        uVar5 = _NSSelectorFromString(&cf_airQualityIndex);
        uVar3 = _objc_opt_respondsToSelector(uVar4,uVar5);
        if ((uVar3 & 1) != 0) {
          _objc_msgSend(uVar4,uVar5);
        }
      }
      _objc_release(uVar4);
      uVar4 = _objc_retain(uVar4);
      if (lVar8 == 0) {
LAB_0001e104:
        local_70 = 0;
      }
      else {
        uVar5 = _NSSelectorFromString(&cf_localizedAirQualityCategory);
        uVar3 = _objc_opt_respondsToSelector(uVar4,uVar5);
        if ((uVar3 & 1) == 0) goto LAB_0001e104;
        _objc_msgSend(uVar4,uVar5);
        local_70 = _objc_retainAutoreleasedReturnValue();
      }
      _objc_release(uVar4);
      lVar9 = _objc_retain(uVar6);
      if (lVar9 == 0) {
LAB_0001e15c:
        uVar5 = 0;
      }
      else {
        uVar5 = _NSSelectorFromString(&cf_airQualityIdx);
        uVar3 = _objc_opt_respondsToSelector(lVar9,uVar5);
        if ((uVar3 & 1) == 0) goto LAB_0001e15c;
        _objc_msgSend(lVar9,uVar5);
        uVar5 = _objc_retainAutoreleasedReturnValue();
      }
      _objc_release(lVar9);
      uVar6 = _objc_retain(lVar9);
      if (lVar9 != 0) {
        uVar7 = _NSSelectorFromString(&cf_airQualityTemporarilyUnavailable);
        uVar3 = _objc_opt_respondsToSelector(uVar6,uVar7);
        if ((uVar3 & 1) != 0) {
          _objc_msgSend(uVar6,uVar7);
        }
      }
      _objc_release(uVar6);
      auVar11._8_8_ = extraout_x1_01;
      auVar11._0_8_ = &cf_nil;
      if (lVar8 != 0) {
        _objc_opt_class(uVar4);
        _NSStringFromClass();
        auVar11 = _objc_retainAutoreleasedReturnValue();
      }
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar11._8_8_,&cf_zzl_);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar7);
      if (lVar8 != 0) {
        _objc_release(auVar11._0_8_);
      }
      _objc_release(uVar5);
      _objc_release(local_70);
      _objc_release(uVar6);
      _objc_release(uVar4);
    }
    objcMsg_restartTimerIfAllowed(lVar1);
  }
  _objc_release(lVar10);
  _objc_release(uVar2);
LAB_0001e290:
  _objc_release(lVar1);
  return;
}

/* ---- 0x1e2b4  FUN_0001e2b4 ---- */
/* WARNING: Removing unreachable block (ram,0x0001e51c) */

void FUN_0001e2b4(void)

{
  int iVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  ulong uVar5;
  ulong uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  ulong uVar9;
  long lVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  ulong uVar13;
  undefined8 uVar14;
  undefined8 uVar15;
  long lVar16;
  long lVar17;
  undefined8 uVar18;
  cfstringStruct *pcVar19;
  long lVar20;
  long lVar21;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  cfstringStruct *pcVar22;
  ulong uVar23;
  ulong uVar24;
  double dVar25;
  double dVar26;
  undefined auVar27 [16];
  undefined auVar28 [16];
  undefined8 local_170;
  long lStack_168;
  long *local_160;
  undefined8 uStack_158;
  undefined8 local_150;
  undefined8 uStack_148;
  undefined8 uStack_140;
  undefined8 uStack_138;
  ulong local_128;
  cfstringStruct *local_120;
  cfstringStruct *pcStack_118;
  undefined8 local_110;
  undefined8 uStack_108;
  undefined auStack_100 [128];
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  lVar2 = _objc_retain();
  if (lVar2 == 0) {
    uVar3 = 0;
    goto LAB_0001fbc8;
  }
  uVar3 = _objc_retain(lVar2);
  uVar4 = _NSSelectorFromString(&cf_currentConditions);
  uVar5 = _objc_opt_respondsToSelector(uVar3,uVar4);
  if ((uVar5 & 1) == 0) {
    uVar5 = 0;
  }
  else {
    _objc_msgSend(uVar3,uVar4);
    uVar5 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_release(uVar3);
  uVar3 = _objc_retain(uVar3);
  uVar4 = _NSSelectorFromString(&cf_city);
  uVar6 = _objc_opt_respondsToSelector(uVar3,uVar4);
  if ((uVar6 & 1) == 0) {
    uVar6 = 0;
  }
  else {
    _objc_msgSend(uVar3,uVar4);
    uVar6 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_release(uVar3);
  if ((uVar5 | uVar6) == 0) {
    uVar3 = 0;
  }
  else {
    uVar4 = _objc_alloc_init(&objc::class_t::DIWeatherSnapshot);
    uVar7 = _objc_retain(uVar5);
    if (uVar5 == 0) {
LAB_0001e410:
      lVar10 = 0;
    }
    else {
      uVar8 = _NSSelectorFromString(&cf_temperature);
      uVar9 = _objc_opt_respondsToSelector(uVar7,uVar8);
      if ((uVar9 & 1) == 0) goto LAB_0001e410;
      _objc_msgSend(uVar7,uVar8);
      lVar10 = _objc_retainAutoreleasedReturnValue();
    }
    _objc_release(uVar7);
    if (lVar10 == 0) {
      uVar8 = _objc_retain(uVar6);
      uVar9 = uVar6;
      if (uVar6 != 0) {
        uVar11 = _NSSelectorFromString(&cf_temperature);
        uVar9 = _objc_opt_respondsToSelector(uVar8,uVar11);
        if ((uVar9 & 1) == 0) {
          uVar9 = 0;
        }
        else {
          _objc_msgSend(uVar8,uVar11);
          uVar9 = _objc_retainAutoreleasedReturnValue();
        }
      }
      _objc_release(uVar8);
      uVar8 = _objc_retain(uVar9);
      _objc_release();
    }
    else {
      uVar8 = _objc_retain(lVar10);
    }
    _objc_release(lVar10);
    FUN_00022b1c(uVar8);
    auVar27 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCurrentTempText_(uVar4,auVar27._8_8_,auVar27._0_8_);
    _objc_release(auVar27._0_8_);
    if (uVar5 == 0) {
      lVar10 = -1;
LAB_0001e530:
      if (uVar6 != 0) {
        uVar7 = _objc_retain(uVar6);
        uVar11 = _NSSelectorFromString(&cf_conditionCode);
        uVar9 = _objc_opt_respondsToSelector(uVar7,uVar11);
        if ((uVar9 & 1) == 0) {
          lVar10 = -1;
        }
        else {
          lVar10 = _objc_msgSend(uVar7,uVar11);
        }
        _objc_release(uVar7);
      }
    }
    else {
      uVar7 = _objc_retain(uVar7);
      uVar11 = _NSSelectorFromString(&cf_conditionCode);
      uVar9 = _objc_opt_respondsToSelector(uVar7,uVar11);
      if ((uVar9 & 1) == 0) {
        lVar10 = -1;
      }
      else {
        lVar10 = _objc_msgSend(uVar7,uVar11);
      }
      _objc_release(uVar7);
      if (lVar10 < 0) goto LAB_0001e530;
    }
    FUN_00022bf8(lVar10);
    auVar27 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setConditionText_(uVar4,auVar27._8_8_,auVar27._0_8_);
    _objc_release(auVar27._0_8_);
    FUN_00022c8c(0x4034000000000000,lVar10);
    auVar27 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setConditionIcon_(uVar4,auVar27._8_8_,auVar27._0_8_);
    _objc_release(auVar27._0_8_);
    uVar3 = _objc_retain(uVar3);
    uVar7 = _NSSelectorFromString(&cf_dailyForecasts);
    uVar9 = _objc_opt_respondsToSelector(uVar3,uVar7);
    if ((uVar9 & 1) == 0) {
      uVar7 = 0;
    }
    else {
      _objc_msgSend(uVar3,uVar7);
      uVar7 = _objc_retainAutoreleasedReturnValue();
    }
    _objc_release(uVar3);
    uVar11 = _objc_opt_class(&_OBJC_CLASS___NSArray);
    uVar9 = _objc_opt_isKindOfClass(uVar7,uVar11);
    if (((uVar9 & 1) == 0) || (lVar10 = objcMsg_count(uVar7), uVar11 = uVar7, lVar10 == 0)) {
      uVar12 = _objc_retain(uVar6);
      if (uVar6 == 0) {
LAB_0001e6a4:
        uVar11 = 0;
      }
      else {
        uVar11 = _NSSelectorFromString(&cf_dayForecasts);
        uVar9 = _objc_opt_respondsToSelector(uVar12,uVar11);
        if ((uVar9 & 1) == 0) goto LAB_0001e6a4;
        _objc_msgSend(uVar12,uVar11);
        uVar11 = _objc_retainAutoreleasedReturnValue();
      }
      _objc_release(uVar12);
      _objc_release(uVar7);
    }
    uVar11 = _objc_retain(uVar11);
    uVar7 = _objc_opt_class(&_OBJC_CLASS___NSArray);
    uVar9 = _objc_opt_isKindOfClass(uVar11,uVar7);
    uVar7 = uVar11;
    if (((uVar9 & 1) != 0) && (lVar10 = objcMsg_count(uVar11), lVar10 != 0)) {
      auVar27 = objcMsg_count(uVar11);
      uVar7 = auVar27._8_8_;
      if (auVar27._0_8_ != 0) {
        uVar9 = 0;
        do {
          objcMsg_objectAtIndexedSubscript_(uVar11,uVar7,uVar9);
          lVar10 = _objc_retainAutoreleasedReturnValue();
          if (lVar10 != 0) {
            uVar7 = _objc_retain(lVar10);
            uVar12 = _NSSelectorFromString(&cf_isYesterday);
            uVar13 = _objc_opt_respondsToSelector(uVar7,uVar12);
            if ((uVar13 & 1) == 0) {
              _objc_release(uVar7);
            }
            else {
              iVar1 = _objc_msgSend(uVar7,uVar12);
              _objc_release(uVar7);
              if (iVar1 != 0) goto LAB_0001e778;
            }
            _objc_release(uVar7);
            _objc_release(uVar11);
            if (uVar9 == 0x7fffffffffffffff) goto LAB_0001ed68;
            goto LAB_0001e7d0;
          }
LAB_0001e778:
          _objc_release(lVar10);
          uVar9 = uVar9 + 1;
          auVar27 = objcMsg_count(uVar11);
          uVar7 = auVar27._8_8_;
        } while (uVar9 < auVar27._0_8_);
      }
      _objc_release(uVar11);
      uVar9 = 0;
LAB_0001e7d0:
      auVar27 = objcMsg_count(uVar11);
      uVar7 = auVar27._8_8_;
      if (uVar9 < auVar27._0_8_) {
        objcMsg_objectAtIndexedSubscript_(uVar11,uVar7,uVar9);
        _objc_retainAutoreleasedReturnValue();
        lVar10 = _objc_retain();
        _objc_release();
        uVar7 = extraout_x1;
        if (lVar10 != 0) {
          uVar7 = _objc_retain(lVar10);
          uVar12 = _NSSelectorFromString(&cf_high);
          uVar13 = _objc_opt_respondsToSelector(uVar7,uVar12);
          if ((uVar13 & 1) == 0) {
            uVar12 = 0;
          }
          else {
            _objc_msgSend(uVar7,uVar12);
            uVar12 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar7);
          FUN_00022b1c(uVar12);
          uVar14 = _objc_retainAutoreleasedReturnValue();
          _objc_release(uVar12);
          uVar7 = _objc_retain(uVar7);
          uVar12 = _NSSelectorFromString(&cf_low);
          uVar13 = _objc_opt_respondsToSelector(uVar7,uVar12);
          if ((uVar13 & 1) == 0) {
            uVar12 = 0;
          }
          else {
            _objc_msgSend(uVar7,uVar12);
            uVar12 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar7);
          FUN_00022b1c(uVar12);
          uVar15 = _objc_retainAutoreleasedReturnValue();
          _objc_release(uVar12);
          lVar10 = objcMsg_length(uVar14);
          if (lVar10 == 0) {
LAB_0001e93c:
            auVar27 = objcMsg_length(uVar14);
            uVar18 = auVar27._8_8_;
            uVar12 = uVar14;
            if (auVar27._0_8_ == 0) {
              auVar27 = objcMsg_length(uVar15);
              uVar18 = auVar27._8_8_;
              uVar12 = uVar15;
              if (auVar27._0_8_ == 0) goto LAB_0001e96c;
            }
            objcMsg_setHighLowText_(uVar4,uVar18,uVar12);
          }
          else {
            auVar27 = objcMsg_length(uVar15);
            if (auVar27._0_8_ == 0) goto LAB_0001e93c;
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar27._8_8_,&cf______);
            auVar27 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setHighLowText_(uVar4,auVar27._8_8_,auVar27._0_8_);
            _objc_release(auVar27._0_8_);
          }
LAB_0001e96c:
          _objc_release(uVar15);
          _objc_release(uVar14);
          _objc_release(uVar7);
          uVar7 = extraout_x1_00;
        }
      }
      objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,uVar7,3);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      lVar10 = 1;
      do {
        auVar27 = objcMsg_count(uVar11);
        if (auVar27._0_8_ <= uVar9 + lVar10) break;
        objcMsg_objectAtIndexedSubscript_(uVar11,auVar27._8_8_,uVar9 + lVar10);
        lVar16 = _objc_retainAutoreleasedReturnValue();
        if (lVar16 != 0) {
          uVar12 = _objc_retain();
          uVar14 = _NSSelectorFromString(&cf_low);
          uVar13 = _objc_opt_respondsToSelector(uVar12,uVar14);
          if ((uVar13 & 1) == 0) {
            uVar14 = 0;
          }
          else {
            _objc_msgSend(uVar12,uVar14);
            uVar14 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar12);
          uVar12 = _objc_retain(uVar12);
          uVar15 = _NSSelectorFromString(&cf_high);
          uVar13 = _objc_opt_respondsToSelector(uVar12,uVar15);
          if ((uVar13 & 1) == 0) {
            uVar15 = 0;
          }
          else {
            _objc_msgSend(uVar12,uVar15);
            uVar15 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar12);
          lVar16 = _objc_retain(uVar14);
          if (lVar16 == 0) {
LAB_0001eac8:
            dVar25 = NAN;
          }
          else {
            uVar14 = _NSSelectorFromString(&cf_celsius);
            uVar13 = _objc_opt_respondsToSelector(lVar16,uVar14);
            if ((uVar13 & 1) == 0) goto LAB_0001eac8;
            dVar25 = (double)_objc_msgSend(lVar16,uVar14);
          }
          _objc_release(lVar16);
          lVar17 = _objc_retain(uVar15);
          if (lVar17 == 0) {
LAB_0001eb1c:
            dVar26 = NAN;
          }
          else {
            uVar14 = _NSSelectorFromString(&cf_celsius);
            uVar13 = _objc_opt_respondsToSelector(lVar17,uVar14);
            if ((uVar13 & 1) == 0) goto LAB_0001eb1c;
            dVar26 = (double)_objc_msgSend(lVar17,uVar14);
          }
          _objc_release(lVar17);
          if ((ABS(dVar25) != INFINITY) && (ABS(dVar26) != INFINITY)) {
            uVar14 = _objc_alloc_init(&objc::class_t::DIDailyForecast);
            uVar15 = _objc_retain(uVar12);
            uVar18 = _NSSelectorFromString(&cf_dayOfWeek);
            uVar13 = _objc_opt_respondsToSelector(uVar15,uVar18);
            if ((uVar13 & 1) == 0) {
              uVar18 = 0;
            }
            else {
              uVar18 = _objc_msgSend(uVar15,uVar18);
            }
            _objc_release(uVar15);
            FUN_000229c8(uVar18);
            auVar27 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setWeekday_(uVar14,auVar27._8_8_,auVar27._0_8_);
            _objc_release(auVar27._0_8_);
            FUN_00022b1c(lVar16);
            auVar27 = _objc_retainAutoreleasedReturnValue();
            pcVar19 = auVar27._0_8_;
            pcVar22 = &cf___;
            if (pcVar19 != (cfstringStruct *)0x0) {
              pcVar22 = pcVar19;
            }
            objcMsg_setLowText_(uVar14,auVar27._8_8_,pcVar22);
            _objc_release(pcVar19);
            FUN_00022b1c(lVar17);
            auVar27 = _objc_retainAutoreleasedReturnValue();
            pcVar19 = auVar27._0_8_;
            pcVar22 = &cf___;
            if (pcVar19 != (cfstringStruct *)0x0) {
              pcVar22 = pcVar19;
            }
            objcMsg_setHighText_(uVar14,auVar27._8_8_,pcVar22);
            _objc_release(pcVar19);
            objcMsg_setLowValue_(dVar25,uVar14);
            objcMsg_setHighValue_(dVar26,uVar14);
            uVar15 = _objc_retain(uVar15);
            uVar18 = _NSSelectorFromString(&cf_icon);
            uVar13 = _objc_opt_respondsToSelector(uVar15,uVar18);
            if ((uVar13 & 1) == 0) {
              uVar18 = 0xffffffffffffffff;
            }
            else {
              uVar18 = _objc_msgSend(uVar15,uVar18);
            }
            _objc_release(uVar15);
            FUN_00022c8c(0x4030000000000000,uVar18);
            auVar27 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setIcon_(uVar14,auVar27._8_8_,auVar27._0_8_);
            _objc_release(auVar27._0_8_);
            objcMsg_addObject_(uVar7,extraout_x1_01,uVar14);
            _objc_release(uVar14);
          }
          _objc_release(lVar17);
          _objc_release(lVar16);
          _objc_release(uVar12);
        }
        lVar10 = lVar10 + 1;
      } while (lVar10 != 4);
      auVar27 = objcMsg_count(uVar7);
      if (auVar27._0_8_ == 0) {
        objcMsg_setDailyForecasts_(uVar4,auVar27._8_8_,0);
      }
      else {
        auVar27 = objcMsg_copy(uVar7);
        objcMsg_setDailyForecasts_(uVar4,auVar27._8_8_,auVar27._0_8_);
        _objc_release(auVar27._0_8_);
      }
    }
    _objc_release(uVar7);
LAB_0001ed68:
    uVar3 = _objc_retain(uVar3);
    uVar7 = _NSSelectorFromString(&cf_airQualityConditions);
    uVar9 = _objc_opt_respondsToSelector(uVar3,uVar7);
    if ((uVar9 & 1) == 0) {
      uVar7 = 0;
    }
    else {
      _objc_msgSend(uVar3,uVar7);
      uVar7 = _objc_retainAutoreleasedReturnValue();
    }
    _objc_release(uVar3);
    uVar4 = _objc_retain(uVar4);
    uVar7 = _objc_retain(uVar7);
    uVar12 = _objc_retain(uVar6);
    lVar10 = _objc_retain(uVar7);
    if (lVar10 == 0) {
      uVar9 = 0;
      lVar17 = 0;
      lVar16 = 0;
joined_r0x0001ee44:
      if (uVar6 != 0) {
        uVar7 = _objc_retain(uVar12);
        uVar14 = _NSSelectorFromString(&cf_airQualityTemporarilyUnavailable);
        uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
        if ((uVar13 & 1) == 0) {
          _objc_release(uVar7);
          if (uVar9 != 0) goto LAB_0001f0a0;
LAB_0001f0b4:
          uVar14 = _objc_retain(uVar7);
          uVar15 = _NSSelectorFromString(&cf_airQualityIdx);
          uVar9 = _objc_opt_respondsToSelector(uVar14,uVar15);
          if ((uVar9 & 1) == 0) {
            uVar15 = 0;
          }
          else {
            _objc_msgSend(uVar14,uVar15);
            uVar15 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar14);
          uVar14 = _objc_opt_class(&_OBJC_CLASS___NSNumber);
          uVar9 = _objc_opt_isKindOfClass(uVar15,uVar14);
          if ((uVar9 & 1) == 0) {
            uVar9 = 0;
          }
          else {
            uVar9 = objcMsg_longLongValue(uVar15);
            uVar9 = uVar9 & ((long)uVar9 >> 0x3f ^ 0xffffffffffffffffU);
          }
          _objc_release(uVar15);
          if (lVar16 != 0) goto LAB_0001f1f4;
LAB_0001f144:
          uVar7 = _objc_retain(uVar7);
          uVar14 = _NSSelectorFromString(&cf_airQualityCurrentScaleCategory);
          uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
          if ((uVar13 & 1) == 0) {
            _objc_release(uVar7);
          }
          else {
            _objc_msgSend(uVar7,uVar14);
            lVar16 = _objc_retainAutoreleasedReturnValue();
            _objc_release(uVar7);
            if (lVar16 != 0) goto LAB_0001f1f4;
          }
          uVar7 = _objc_retain(uVar7);
          uVar14 = _NSSelectorFromString(&cf_airQualityScaleCategory);
          uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
          if ((uVar13 & 1) == 0) {
            lVar16 = 0;
          }
          else {
            _objc_msgSend(uVar7,uVar14);
            lVar16 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar7);
        }
        else {
          uVar13 = _objc_msgSend(uVar7,uVar14);
          _objc_release(uVar7);
          if ((uVar13 & 1) == 0) {
            if (uVar9 == 0) goto LAB_0001f0b4;
LAB_0001f0a0:
            if (lVar16 == 0) goto LAB_0001f144;
          }
        }
      }
LAB_0001f1f4:
      lVar21 = objcMsg_length(lVar17);
      if ((lVar21 == 0) && (lVar16 != 0)) {
        uVar7 = _objc_retain(lVar16);
        uVar14 = _NSSelectorFromString(&cf_categoryName);
        uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
        if ((uVar13 & 1) == 0) {
          uVar14 = 0;
        }
        else {
          _objc_msgSend(uVar7,uVar14);
          uVar14 = _objc_retainAutoreleasedReturnValue();
        }
        _objc_release(uVar7);
        uVar15 = _objc_opt_class(&_OBJC_CLASS___NSString);
        uVar13 = _objc_opt_isKindOfClass(uVar14,uVar15);
        if (((uVar13 & 1) == 0) || (lVar21 = objcMsg_length(uVar14), lVar21 == 0)) {
          uVar7 = _objc_retain(uVar7);
          uVar15 = _NSSelectorFromString(&cf_localizedCategoryDescription);
          uVar13 = _objc_opt_respondsToSelector(uVar7,uVar15);
          if ((uVar13 & 1) == 0) {
            lVar21 = 0;
          }
          else {
            _objc_msgSend(uVar7,uVar15);
            lVar21 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar7);
          uVar7 = _objc_opt_class(&_OBJC_CLASS___NSString);
          uVar13 = _objc_opt_isKindOfClass(lVar21,uVar7);
          if (((uVar13 & 1) != 0) && (lVar20 = objcMsg_length(lVar21), lVar20 != 0)) {
            lVar21 = _objc_retain(lVar21);
            _objc_release(lVar17);
            lVar17 = lVar21;
          }
        }
        else {
          lVar20 = _objc_retain(uVar14);
          lVar21 = lVar17;
          lVar17 = lVar20;
        }
        _objc_release(lVar21);
        _objc_release(uVar14);
LAB_0001f344:
        uVar7 = _objc_retain(lVar16);
        uVar14 = _NSSelectorFromString(&cf_color);
        uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
        if ((uVar13 & 1) == 0) {
          uVar14 = 0;
        }
        else {
          _objc_msgSend(uVar7,uVar14);
          uVar14 = _objc_retainAutoreleasedReturnValue();
        }
        _objc_release(uVar7);
        uVar7 = _objc_opt_class(&_OBJC_CLASS___NSString);
        uVar13 = _objc_opt_isKindOfClass(uVar14,uVar7);
        if ((uVar13 & 1) == 0) {
          uVar7 = 0;
        }
        else {
          uVar7 = _objc_retain(uVar14);
        }
        _objc_release(uVar14);
      }
      else {
        if (lVar16 != 0) goto LAB_0001f344;
        uVar7 = 0;
      }
      uVar7 = _objc_retain(uVar7);
      uVar14 = _objc_opt_class(&_OBJC_CLASS___NSString);
      uVar13 = _objc_opt_isKindOfClass(uVar7,uVar14);
      if (((uVar13 & 1) == 0) || (lVar21 = objcMsg_length(uVar7), lVar21 == 0)) {
        _objc_release(uVar7);
LAB_0001f4f4:
        uVar13 = objcMsg_length(lVar17);
        if ((uVar13 | uVar9) == 0) {
          lVar21 = 0;
        }
        else {
          FUN_00021fc0(uVar9);
          lVar21 = _objc_retainAutoreleasedReturnValue();
        }
      }
      else {
        objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
        auVar27 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringByTrimmingCharactersInSet_(uVar7,auVar27._8_8_,auVar27._0_8_);
        auVar28 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringByReplacingOccurrencesOfString_withString_(auVar28._0_8_,auVar28._8_8_,&cf__,&cf___);
        uVar14 = _objc_retainAutoreleasedReturnValue();
        _objc_release(auVar28._0_8_);
        _objc_release(auVar27._0_8_);
        auVar27 = objcMsg_length(uVar14);
        uVar15 = auVar27._8_8_;
        if (auVar27._0_8_ == 6) {
LAB_0001f484:
          local_128 = 0;
          objcMsg_scannerWithString_(&_OBJC_CLASS___NSScanner,uVar15,uVar14);
          auVar27 = _objc_retainAutoreleasedReturnValue();
          uVar15 = auVar27._0_8_;
          iVar1 = objcMsg_scanHexLongLong_(uVar15,auVar27._8_8_,&local_128);
          lVar21 = 0;
          if (iVar1 != 0) {
            iVar1 = objcMsg_isAtEnd(uVar15);
            if (iVar1 == 0) {
              lVar21 = 0;
            }
            else {
              lVar21 = objcMsg_length(uVar14);
              if (lVar21 == 6) {
                dVar25 = 1.0;
                uVar13 = local_128;
                uVar23 = local_128 >> 8;
                uVar24 = local_128 >> 0x10;
              }
              else {
                uVar24 = local_128 >> 0x18;
                dVar25 = (double)(unkuint9)(local_128 & 0xff) / 255.0;
                uVar13 = local_128 >> 8;
                uVar23 = local_128 >> 0x10;
              }
              objcMsg_colorWithRed_green_blue_alpha_((double)(unkuint9)(uVar24 & 0xff) / 255.0,
                           (double)(unkuint9)(uVar23 & 0xff) / 255.0,
                           (double)(unkuint9)(uVar13 & 0xff) / 255.0,dVar25,&_OBJC_CLASS___UIColor);
              lVar21 = _objc_retainAutoreleasedReturnValue();
            }
          }
          _objc_release(uVar15);
        }
        else {
          auVar27 = objcMsg_length(uVar14);
          uVar15 = auVar27._8_8_;
          if (auVar27._0_8_ == 8) goto LAB_0001f484;
          lVar21 = 0;
        }
        _objc_release(uVar14);
        _objc_release(uVar7);
        if (lVar21 == 0) goto LAB_0001f4f4;
      }
      auVar27 = objcMsg_length(lVar17);
      lVar20 = auVar27._0_8_;
      if (auVar27._0_8_ == 0) {
LAB_0001f5f8:
        uVar14 = _objc_retain(lVar20);
      }
      else {
        auVar27 = objcMsg_hasPrefix_(lVar17,auVar27._8_8_,&cf_zzl);
        lVar20 = lVar17;
        if ((auVar27 & (undefined  [16])0x1) == (undefined  [16])0x0) goto LAB_0001f5f8;
        objcMsg_substringFromIndex_(lVar17,auVar27._8_8_,2);
        uVar14 = _objc_retainAutoreleasedReturnValue();
      }
      auVar27 = objcMsg_length();
      uVar15 = auVar27._8_8_;
      if ((auVar27._0_8_ == 0) || (uVar9 == 0)) {
        auVar27 = objcMsg_length(uVar14);
        uVar15 = auVar27._8_8_;
        if (auVar27._0_8_ == 0) {
          if (uVar9 != 0) {
            pcVar22 = &cf_AQI_llu;
            goto LAB_0001f620;
          }
        }
        else {
          objcMsg_setAqiText_(uVar4,uVar15,uVar14);
          uVar15 = extraout_x1_03;
        }
      }
      else {
        pcVar22 = &cf____llu;
LAB_0001f620:
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar15,pcVar22);
        auVar27 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setAqiText_(uVar4,auVar27._8_8_,auVar27._0_8_);
        _objc_release(auVar27._0_8_);
        uVar15 = extraout_x1_02;
      }
      objcMsg_setAqiColor_(uVar4,uVar15,lVar21);
      _objc_release(uVar14);
      _objc_release(lVar21);
      _objc_release(uVar7);
      _objc_release(lVar16);
      _objc_release(lVar17);
    }
    else {
      uVar7 = _NSSelectorFromString(&cf_temporarilyUnavailable);
      uVar9 = _objc_opt_respondsToSelector(lVar10,uVar7);
      if ((uVar9 & 1) == 0) {
        _objc_release(lVar10);
LAB_0001ee54:
        uVar7 = _objc_retain(lVar10);
        uVar14 = _NSSelectorFromString(&cf_localizedAirQualityIndex);
        uVar9 = _objc_opt_respondsToSelector(uVar7,uVar14);
        if ((uVar9 & 1) == 0) {
          _objc_release(uVar7);
LAB_0001eeb4:
          uVar14 = _objc_retain(uVar7);
          uVar15 = _NSSelectorFromString(&cf_airQualityIndex);
          uVar9 = _objc_opt_respondsToSelector(uVar14,uVar15);
          if ((uVar9 & 1) == 0) {
            uVar13 = 0;
          }
          else {
            uVar13 = _objc_msgSend(uVar14,uVar15);
          }
          _objc_release(uVar14);
        }
        else {
          uVar13 = _objc_msgSend(uVar7,uVar14);
          _objc_release(uVar7);
          if ((uVar13 == 0x7fffffffffffffff) || (uVar13 == 0)) goto LAB_0001eeb4;
        }
        uVar9 = 0;
        if (uVar13 != 0x7fffffffffffffff) {
          uVar9 = uVar13;
        }
        uVar7 = _objc_retain(uVar7);
        uVar14 = _NSSelectorFromString(&cf_localizedAirQualityCategory);
        uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
        uVar15 = 0;
        if ((uVar13 & 1) != 0) {
          _objc_msgSend(uVar7,uVar14);
          uVar15 = _objc_retainAutoreleasedReturnValue();
        }
        _objc_release(uVar7);
        uVar14 = _objc_opt_class(&_OBJC_CLASS___NSString);
        uVar13 = _objc_opt_isKindOfClass(uVar15,uVar14);
        if (((uVar13 & 1) == 0) || (lVar16 = objcMsg_length(uVar15), lVar16 == 0)) {
          lVar17 = 0;
        }
        else {
          lVar17 = _objc_retain(uVar15);
        }
        uVar7 = _objc_retain(uVar7);
        uVar14 = _NSSelectorFromString(&cf_localizedAirQualityScaleCategory);
        uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
        if ((uVar13 & 1) == 0) {
          _objc_release(uVar7);
LAB_0001eff4:
          uVar7 = _objc_retain(uVar7);
          uVar14 = _NSSelectorFromString(&cf_currentScaleCategory);
          uVar13 = _objc_opt_respondsToSelector(uVar7,uVar14);
          if ((uVar13 & 1) == 0) {
            lVar16 = 0;
          }
          else {
            _objc_msgSend(uVar7,uVar14);
            lVar16 = _objc_retainAutoreleasedReturnValue();
          }
          _objc_release(uVar7);
        }
        else {
          _objc_msgSend(uVar7,uVar14);
          lVar16 = _objc_retainAutoreleasedReturnValue();
          _objc_release(uVar7);
          if (lVar16 == 0) goto LAB_0001eff4;
        }
        _objc_release(uVar15);
        goto joined_r0x0001ee44;
      }
      uVar9 = _objc_msgSend(lVar10,uVar7);
      _objc_release(lVar10);
      if ((uVar9 & 1) == 0) goto LAB_0001ee54;
    }
    _objc_release(uVar12);
    _objc_release(lVar10);
    _objc_release(uVar4);
    uVar3 = _objc_retain(uVar3);
    uVar7 = _NSSelectorFromString(&cf_hourlyForecasts);
    uVar9 = _objc_opt_respondsToSelector(uVar3,uVar7);
    if ((uVar9 & 1) == 0) {
      uVar7 = 0;
    }
    else {
      _objc_msgSend(uVar3,uVar7);
      uVar7 = _objc_retainAutoreleasedReturnValue();
    }
    _objc_release(uVar3);
    uVar3 = _objc_opt_class(&_OBJC_CLASS___NSArray);
    uVar9 = _objc_opt_isKindOfClass(uVar7,uVar3);
    if (((uVar9 & 1) == 0) || (lVar16 = objcMsg_count(uVar7), uVar14 = uVar7, lVar16 == 0)) {
      uVar3 = _objc_retain(uVar12);
      if (uVar6 == 0) {
LAB_0001f77c:
        uVar14 = 0;
      }
      else {
        uVar12 = _NSSelectorFromString(&cf_hourlyForecasts);
        uVar9 = _objc_opt_respondsToSelector(uVar3,uVar12);
        if ((uVar9 & 1) == 0) goto LAB_0001f77c;
        _objc_msgSend(uVar3,uVar12);
        uVar14 = _objc_retainAutoreleasedReturnValue();
      }
      _objc_release(uVar3);
      _objc_release(uVar7);
    }
    uVar3 = _objc_opt_class(&_OBJC_CLASS___NSArray);
    uVar9 = _objc_opt_isKindOfClass(uVar14,uVar3);
    if ((uVar9 & 1) != 0) {
      auVar27 = objcMsg_count(uVar14);
      if (auVar27._0_8_ != 0) {
        objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar27._8_8_,0xc);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        lStack_168 = 0;
        local_170 = 0;
        uStack_158 = 0;
        local_160 = (long *)0x0;
        uStack_148 = 0;
        local_150 = 0;
        uStack_138 = 0;
        uStack_140 = 0;
        auVar27 = _objc_retain(uVar14);
        uVar7 = auVar27._0_8_;
        auVar27 = objcMsg_countByEnumeratingWithState_objects_count_(uVar7,auVar27._8_8_,&local_170,auStack_100,0x10);
        if (auVar27._0_8_ != 0) {
          lVar16 = *local_160;
          do {
            uVar12 = auVar27._8_8_;
            lVar17 = 0;
            do {
              if (*local_160 != lVar16) {
                _objc_enumerationMutation(uVar7);
                uVar12 = extraout_x1_04;
              }
              if (*(long *)(lStack_168 + lVar17 * 8) != 0) {
                uVar15 = _objc_retain();
                uVar12 = _NSSelectorFromString(&cf_eventType);
                uVar9 = _objc_opt_respondsToSelector(uVar15,uVar12);
                if ((uVar9 & 1) == 0) {
                  _objc_release(uVar15);
                }
                else {
                  lVar21 = _objc_msgSend(uVar15,uVar12);
                  _objc_release(uVar15);
                  uVar12 = extraout_x1_05;
                  if (lVar21 != 0) goto LAB_0001f9ec;
                }
                uVar12 = _objc_retain(uVar15);
                uVar15 = _NSSelectorFromString(&cf_time);
                uVar9 = _objc_opt_respondsToSelector(uVar12,uVar15);
                if ((uVar9 & 1) == 0) {
                  uVar15 = 0;
                }
                else {
                  _objc_msgSend(uVar12,uVar15);
                  uVar15 = _objc_retainAutoreleasedReturnValue();
                }
                _objc_release(uVar12);
                FUN_000220e8(uVar15);
                uVar18 = _objc_retainAutoreleasedReturnValue();
                _objc_release(uVar15);
                uVar12 = _objc_retain(uVar12);
                uVar15 = _NSSelectorFromString(&cf_conditionCode);
                uVar9 = _objc_opt_respondsToSelector(uVar12,uVar15);
                if ((uVar9 & 1) == 0) {
                  uVar15 = 0xffffffffffffffff;
                }
                else {
                  uVar15 = _objc_msgSend(uVar12,uVar15);
                }
                _objc_release(uVar12);
                FUN_00022bf8(uVar15);
                uVar12 = _objc_retainAutoreleasedReturnValue();
                lVar21 = objcMsg_length(uVar18);
                if (lVar21 != 0) {
                  auVar28 = objcMsg_length(uVar12);
                  if (auVar28._0_8_ != 0) {
                    local_120 = &cf_time;
                    pcStack_118 = &cf_cond;
                    local_110 = uVar18;
                    uStack_108 = uVar12;
                    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar28._8_8_,&local_110,&local_120,2);
                    auVar28 = _objc_retainAutoreleasedReturnValue();
                    objcMsg_addObject_(uVar3,auVar28._8_8_,auVar28._0_8_);
                    _objc_release(auVar28._0_8_);
                    uVar9 = objcMsg_count(uVar3);
                    if (0xb < uVar9) {
                      _objc_release(uVar12);
                      _objc_release(uVar18);
                      goto LAB_0001fa28;
                    }
                  }
                }
                _objc_release(uVar12);
                _objc_release(uVar18);
                uVar12 = extraout_x1_06;
              }
LAB_0001f9ec:
              lVar17 = lVar17 + 1;
            } while (auVar27._0_8_ != lVar17);
            auVar27 = objcMsg_countByEnumeratingWithState_objects_count_(uVar7,uVar12,&local_170,auStack_100,0x10);
          } while (auVar27._0_8_ != 0);
        }
LAB_0001fa28:
        _objc_release(uVar7);
        FUN_000222f4(uVar3);
        auVar27 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTrendText_(uVar4,auVar27._8_8_,auVar27._0_8_);
        _objc_release(auVar27._0_8_);
        _objc_release(uVar3);
      }
    }
    objcMsg_currentTempText(uVar4);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    auVar27 = objcMsg_length();
    if (auVar27._0_8_ == 0) {
      objcMsg_conditionText(uVar4);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      auVar27 = objcMsg_length();
      if (auVar27._0_8_ == 0) {
        objcMsg_highLowText(uVar4);
        uVar12 = _objc_retainAutoreleasedReturnValue();
        auVar27 = objcMsg_length();
        objcMsg_setHasData_(uVar4,auVar27._8_8_,auVar27._0_8_ != 0);
        _objc_release(uVar12);
      }
      else {
        objcMsg_setHasData_(uVar4,auVar27._8_8_,1);
      }
      _objc_release(uVar7);
    }
    else {
      objcMsg_setHasData_(uVar4,auVar27._8_8_,1);
    }
    _objc_release(uVar3);
    iVar1 = objcMsg_hasData(uVar4);
    if (iVar1 == 0) {
      uVar3 = 0;
    }
    else {
      objcMsg_date(&_OBJC_CLASS___NSDate);
      auVar27 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setUpdatedAt_(uVar4,auVar27._8_8_,auVar27._0_8_);
      _objc_release(auVar27._0_8_);
      uVar3 = _objc_retain(uVar4);
    }
    _objc_release(uVar14);
    _objc_release(lVar10);
    _objc_release(uVar11);
    _objc_release(uVar8);
    _objc_release(uVar4);
  }
  _objc_release(uVar6);
  _objc_release(uVar5);
LAB_0001fbc8:
  _objc_release(lVar2);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_80) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  _objc_autoreleaseReturnValue(uVar3);
  return;
}

/* ---- 0x1fc14  FUN_0001fc14 ---- */
void FUN_0001fc14(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  _objc_retain(*(undefined8 *)(param_2 + 0x30));
  _objc_copyWeak(param_1 + 0x38,param_2 + 0x38);
  return;
}

/* ---- 0x1fc54  FUN_0001fc54 ---- */
void FUN_0001fc54(long param_1)

{
  _objc_destroyWeak(param_1 + 0x38);
  _objc_release(*(undefined8 *)(param_1 + 0x30));
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x1fc8c  FUN_0001fc8c ---- */
void FUN_0001fc8c(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  _objc_copyWeak(param_1 + 0x30,param_2 + 0x30);
  return;
}

/* ---- 0x1fcc4  FUN_0001fcc4 ---- */
void FUN_0001fcc4(long param_1)

{
  _objc_destroyWeak(param_1 + 0x30);
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x204d8  FUN_000204d8 ---- */
void FUN_000204d8(long param_1,undefined8 param_2,undefined8 param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined *local_78;
  undefined8 local_70;
  code *local_68;
  undefined *puStack_60;
  undefined8 local_58;
  undefined8 local_50;
  undefined8 local_48;
  undefined auStack_40 [8];
  undefined8 local_38;
  
  uVar1 = _objc_retain(param_2);
  uVar2 = _objc_retain(param_3);
  local_78 = PTR___NSConcreteStackBlock_00050238;
  local_70 = 0xc2000000;
  local_68 = FUN_000205d0;
  puStack_60 = &DAT_00050e40;
  _objc_copyWeak(auStack_40,param_1 + 0x28);
  local_38 = *(undefined8 *)(param_1 + 0x30);
  local_58 = uVar1;
  local_50 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  local_48 = uVar2;
  uVar2 = _objc_retain(uVar2);
  uVar1 = _objc_retain(uVar1);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_78);
  _objc_release(local_48);
  _objc_release(local_50);
  _objc_release(local_58);
  _objc_release(uVar2);
  _objc_release(uVar1);
  _objc_destroyWeak(auStack_40);
  return;
}

/* ---- 0x205d0  FUN_000205d0 ---- */
void FUN_000205d0(long param_1)

{
  int iVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  long lVar4;
  undefined auVar5 [16];
  
  lVar2 = _objc_loadWeakRetained(param_1 + 0x38);
  if (lVar2 == 0) goto LAB_000207a0;
  lVar4 = *(long *)(param_1 + 0x40);
  auVar5 = objcMsg_fetchGeneration(lVar2);
  if (lVar4 != auVar5._0_8_) goto LAB_000207a0;
  objcMsg_setGeocodeInFlight_(lVar2,auVar5._8_8_,0);
  objcMsg_firstObject(*(undefined8 *)(param_1 + 0x20));
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_location();
  lVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  if (lVar4 == 0) {
LAB_00020728:
    objcMsg_localizedDescription(*(undefined8 *)(param_1 + 0x30));
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar5._8_8_,&cf_0Wt_x1Y_);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar3);
    _objc_release(auVar5._0_8_);
    objcMsg_publishStatusText_(lVar2,extraout_x1_01,&cf__g_b0RW__Wn__Nd__bbeQ);
  }
  else {
    objcMsg_coordinate(lVar4);
    iVar1 = _CLLocationCoordinate2DIsValid();
    if (iVar1 == 0) goto LAB_00020728;
    uVar3 = objcMsg_coordinate(lVar4);
    objcMsg_coordinate(lVar4);
    objcMsg_storeCachedCoordinateForCity_latitude_longitude_(uVar3,lVar2,extraout_x1,*(undefined8 *)(param_1 + 0x28));
    auVar5 = objcMsg_weatherSource(lVar2);
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar5._8_8_,&cf_________4f___4f);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar5._8_8_,&cf_0Wt_xbR);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar3);
    objcMsg_refreshWithLocation_locationName_cityID_(lVar2,extraout_x1_00,lVar4,*(undefined8 *)(param_1 + 0x28),auVar5._0_8_);
    _objc_release(auVar5._0_8_);
  }
  _objc_release(lVar4);
LAB_000207a0:
  _objc_release(lVar2);
  return;
}

/* ---- 0x210c0  FUN_000210c0 ---- */
void FUN_000210c0(long param_1,undefined8 param_2)

{
  objcMsg_refreshIfNeededWithReason_force_(*(undefined8 *)(param_1 + 0x20),param_2,*(undefined8 *)(param_1 + 0x28),
               *(undefined *)(param_1 + 0x30));
  return;
}

/* ---- 0x21180  FUN_00021180 ---- */
void FUN_00021180(long param_1)

{
  objcMsg_bubbleDidShow(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x21254  FUN_00021254 ---- */
void FUN_00021254(long param_1)

{
  objcMsg_bubbleDidHide(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x2136c  FUN_0002136c ---- */
void FUN_0002136c(long param_1,undefined8 param_2)

{
  objcMsg_setLockedOrBlanked_(*(undefined8 *)(param_1 + 0x20),param_2,*(undefined *)(param_1 + 0x28));
  return;
}

/* ---- 0x21404  FUN_00021404 ---- */
void FUN_00021404(long param_1)

{
  int iVar1;
  uint uVar2;
  int iVar3;
  long lVar4;
  long lVar5;
  undefined8 uVar6;
  long lVar7;
  long lVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  ulong uVar11;
  undefined8 uVar12;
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
  long lVar13;
  double dVar14;
  undefined auVar15 [16];
  undefined auVar16 [16];
  undefined8 local_80;
  undefined8 uStack_78;
  
  iVar1 = objcMsg_enabled(*(undefined8 *)(param_1 + 0x20));
  dVar14 = (double)objcMsg_refreshInterval(*(undefined8 *)(param_1 + 0x20));
  lVar4 = objcMsg_refreshMode(*(undefined8 *)(param_1 + 0x20));
  lVar13 = *(long *)(param_1 + 0x28);
  lVar5 = _DIWeatherSourceValue();
  _DICaiyunToken();
  uVar6 = _objc_retainAutoreleasedReturnValue();
  lVar7 = objcMsg_weatherSource(*(undefined8 *)(param_1 + 0x20));
  objcMsg_lastConfiguredToken(*(undefined8 *)(param_1 + 0x20));
  lVar8 = _objc_retainAutoreleasedReturnValue();
  if (lVar8 == 0) {
    uVar2 = 0;
  }
  else {
    objcMsg_lastConfiguredToken(*(undefined8 *)(param_1 + 0x20));
    auVar15 = _objc_retainAutoreleasedReturnValue();
    uVar2 = objcMsg_isEqualToString_(auVar15._0_8_,auVar15._8_8_,uVar6);
    uVar2 = uVar2 ^ 1;
    _objc_release(auVar15._0_8_);
  }
  _objc_release(lVar8);
  objcMsg_setEnabled_(*(undefined8 *)(param_1 + 0x20),extraout_x1,*(undefined *)(param_1 + 0x38));
  objcMsg_setRefreshMode_(*(undefined8 *)(param_1 + 0x20),extraout_x1_00,*(undefined8 *)(param_1 + 0x28));
  objcMsg_setRefreshInterval_(*(undefined8 *)(param_1 + 0x30),*(undefined8 *)(param_1 + 0x20));
  objcMsg_setWeatherSource_(*(undefined8 *)(param_1 + 0x20),extraout_x1_01,lVar5);
  objcMsg_setLastConfiguredToken_(*(undefined8 *)(param_1 + 0x20),extraout_x1_02,uVar6);
  if ((lVar7 != lVar5) || (uVar2 != 0)) {
    objcMsg_setCurrentCityID_(*(undefined8 *)(param_1 + 0x20),extraout_x1_03,0);
    objcMsg_setRetryAttempt_(*(undefined8 *)(param_1 + 0x20),extraout_x1_04,0);
  }
  _DIWeatherCity();
  uVar9 = _objc_retainAutoreleasedReturnValue();
  local_80 = 0;
  uStack_78 = 0;
  auVar15 = _DIWeatherCityCoordinate(uVar9,&uStack_78,&local_80);
  if ((auVar15 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    uVar10 = _objc_retain(uVar9);
  }
  else {
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,&cf______4f___4f_);
    uVar10 = _objc_retainAutoreleasedReturnValue();
  }
  objcMsg_lastConfiguredCityKey(*(undefined8 *)(param_1 + 0x20));
  auVar15 = _objc_retainAutoreleasedReturnValue();
  uVar12 = auVar15._8_8_;
  if (auVar15._0_8_ != 0) {
    objcMsg_lastConfiguredCityKey(*(undefined8 *)(param_1 + 0x20));
    auVar16 = _objc_retainAutoreleasedReturnValue();
    uVar11 = objcMsg_isEqualToString_(auVar16._0_8_,auVar16._8_8_,uVar10);
    _objc_release(auVar16._0_8_);
    _objc_release(auVar15._0_8_);
    uVar12 = extraout_x1_05;
    if ((uVar11 & 1) == 0) {
      objcMsg_lastConfiguredCityKey(*(undefined8 *)(param_1 + 0x20));
      auVar15 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,&cf_RbcW_);
      uVar12 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar12);
      _objc_release(auVar15._0_8_);
      uVar12 = extraout_x1_06;
    }
  }
  objcMsg_setLastConfiguredCityKey_(*(undefined8 *)(param_1 + 0x20),uVar12,uVar10);
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_07,&cf_Mn_);
  uVar12 = _objc_retainAutoreleasedReturnValue();
  _DIWeatherLog();
  _objc_release(uVar12);
  if (*(char *)(param_1 + 0x38) == '\0') {
    objcMsg_setRetryAttempt_(*(undefined8 *)(param_1 + 0x20),extraout_x1_08,0);
    objcMsg_activeCaiyunTask(*(undefined8 *)(param_1 + 0x20));
    lVar4 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar4 != 0) {
      uVar12 = *(undefined8 *)(param_1 + 0x20);
      auVar15 = objcMsg_fetchGeneration(uVar12);
      objcMsg_setFetchGeneration_(uVar12,auVar15._8_8_,auVar15._0_8_ + 1);
      objcMsg_setFetchInFlight_(*(undefined8 *)(param_1 + 0x20),extraout_x1_10,0);
      objcMsg_cancelActiveHTTPFetch(*(undefined8 *)(param_1 + 0x20));
    }
  }
  else {
    if (lVar4 != lVar13) {
      objcMsg_setRetryAttempt_(*(undefined8 *)(param_1 + 0x20),extraout_x1_08,0);
      objcMsg_setBubbleVisible_(*(undefined8 *)(param_1 + 0x20),extraout_x1_09,0);
      objcMsg_cancelPendingRefresh(*(undefined8 *)(param_1 + 0x20));
    }
    iVar3 = objcMsg_lockedOrBlanked(*(undefined8 *)(param_1 + 0x20));
    if (iVar3 == 0) {
      if (*(long *)(param_1 + 0x28) == 1) {
        objcMsg_stopTimer(*(undefined8 *)(param_1 + 0x20));
        if (lVar4 != lVar13) {
          _DIWeatherLog(&cf_7Re_j_);
        }
        goto LAB_000217b4;
      }
      iVar3 = 0;
      if (lVar4 == lVar13) {
        iVar3 = iVar1;
      }
      if ((iVar3 != 1) || (1.0 < ABS(dVar14 - *(double *)(param_1 + 0x30)))) {
LAB_00021840:
        objcMsg_restartTimerIfAllowed(*(undefined8 *)(param_1 + 0x20));
        uVar12 = extraout_x1_12;
      }
      else {
        objcMsg_refreshTimer(*(undefined8 *)(param_1 + 0x20));
        lVar4 = _objc_retainAutoreleasedReturnValue();
        _objc_release();
        if (lVar4 == 0) goto LAB_00021840;
        objcMsg_updateTimerLifecycle(*(undefined8 *)(param_1 + 0x20));
        uVar12 = extraout_x1_11;
      }
      objcMsg_refreshIfNeededWithReason_force_(*(undefined8 *)(param_1 + 0x20),uVar12,&cf_Mn_Sf,1);
      goto LAB_000217b4;
    }
  }
  objcMsg_cancelPendingRefresh(*(undefined8 *)(param_1 + 0x20));
  objcMsg_stopTimer(*(undefined8 *)(param_1 + 0x20));
LAB_000217b4:
  _objc_release(uVar10);
  _objc_release(uVar9);
  _objc_release(uVar6);
  return;
}

/* ---- 0x21a5c  FUN_00021a5c ---- */
void FUN_00021a5c(long param_1)

{
  undefined auVar1 [16];
  
  auVar1 = _objc_loadWeakRetained(param_1 + 0x20);
  objcMsg_refreshIfNeededWithReason_(auVar1._0_8_,auVar1._8_8_,&cf__ehV);
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x21d1c  FUN_00021d1c ---- */
void FUN_00021d1c(double param_1,undefined8 param_2,undefined8 param_3)

{
  undefined8 uVar1;
  
  uVar1 = 0;
  if (((param_1 <= 250.0) && (-150.0 <= param_1)) && (ABS(param_1) != INFINITY)) {
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,param_3,&cf__);
    uVar1 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_autoreleaseReturnValue(uVar1);
  return;
}

/* ---- 0x21d94  FUN_00021d94 ---- */
void FUN_00021d94(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 extraout_x1;
  undefined auVar4 [16];
  
  uVar1 = _objc_retain();
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
  uVar3 = _objc_opt_isKindOfClass(uVar1,uVar2);
  if (((uVar3 & 1) == 0) || (auVar4 = objcMsg_length(uVar1), uVar2 = auVar4._8_8_, auVar4._0_8_ == 0))
  {
    uVar2 = 0;
  }
  else {
    if (DAT_00066320 != -1) {
      _dispatch_once(&DAT_00066320,&PTR___NSConcreteGlobalBlock_00050f00);
      uVar2 = extraout_x1;
    }
    objcMsg_objectForKeyedSubscript_(DAT_00066318,uVar2,uVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_release(uVar1);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0x21e34  FUN_00021e34 ---- */
void FUN_00021e34(undefined8 param_1)

{
  long lVar1;
  undefined8 uVar2;
  ulong uVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined auVar7 [16];
  
  _objc_retain();
  lVar1 = _objc_retain();
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
  uVar3 = _objc_opt_isKindOfClass(lVar1,uVar2);
  if (((uVar3 & 1) == 0) || (auVar7 = objcMsg_length(lVar1), uVar2 = auVar7._8_8_, auVar7._0_8_ == 0))
  {
    uVar2 = 0;
    lVar4 = lVar1;
  }
  else {
    if (DAT_00066330 != -1) {
      _dispatch_once(&DAT_00066330,&PTR___NSConcreteGlobalBlock_00050f20);
      uVar2 = extraout_x1_01;
    }
    objcMsg_objectForKeyedSubscript_(DAT_00066328,uVar2,lVar1);
    lVar4 = _objc_retainAutoreleasedReturnValue();
    _objc_release(lVar1);
    if (lVar4 == 0) {
      uVar2 = 0;
      goto LAB_00021f7c;
    }
    objcMsg_configurationWithPointSize_weight_scale_(param_1,&_OBJC_CLASS___UIImageSymbolConfiguration,extraout_x1,4,2);
    _objc_retainAutoreleasedReturnValue();
    uVar5 = _objc_retain();
    auVar7 = _objc_opt_respondsToSelector
                       (&_OBJC_CLASS___UIImageSymbolConfiguration,
                        "configurationPreferringMulticolor");
    uVar2 = auVar7._8_8_;
    uVar6 = uVar5;
    if ((auVar7 & (undefined  [16])0x1) != (undefined  [16])0x0) {
      objcMsg_configurationPreferringMulticolor(&_OBJC_CLASS___UIImageSymbolConfiguration);
      auVar7 = _objc_retainAutoreleasedReturnValue();
      objcMsg_configurationByApplyingConfiguration_(uVar5,auVar7._8_8_,auVar7._0_8_);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      _objc_release(uVar5);
      _objc_release(auVar7._0_8_);
      uVar2 = extraout_x1_00;
    }
    objcMsg_systemImageNamed_withConfiguration_(&_OBJC_CLASS___UIImage,uVar2,lVar4,uVar6);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    _objc_release(uVar6);
    _objc_release(uVar5);
  }
  _objc_release(lVar4);
LAB_00021f7c:
  _objc_release(lVar1);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0x21fc0  FUN_00021fc0 ---- */
void FUN_00021fc0(ulong param_1)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  
  if (param_1 == 0) {
    objcMsg_systemGreenColor(&_OBJC_CLASS___UIColor);
    _objc_retainAutoreleasedReturnValue();
  }
  else {
    if (param_1 < 0x33) {
      uVar1 = 0x3fc999999999999a;
      uVar2 = 0x3fe8f5c28f5c28f6;
      uVar3 = 0x3fd6666666666666;
    }
    else if (param_1 < 0x65) {
      uVar1 = 0x3fee666666666666;
      uVar2 = 0x3fe8a3d70a3d70a4;
      uVar3 = 0x3faeb851eb851eb8;
    }
    else if (param_1 < 0x97) {
      uVar2 = 0x3fe28f5c28f5c28f;
      uVar1 = 0x3ff0000000000000;
      uVar3 = 0;
    }
    else if (param_1 < 0xc9) {
      uVar2 = 0x3fcd70a3d70a3d71;
      uVar3 = 0x3fc851eb851eb852;
      uVar1 = 0x3ff0000000000000;
    }
    else if (param_1 < 0x12d) {
      uVar1 = 0x3fe6147ae147ae14;
      uVar2 = 0x3fd47ae147ae147b;
      uVar3 = 0x3febd70a3d70a3d7;
    }
    else {
      uVar1 = 0x3fe199999999999a;
      uVar2 = 0x3fb999999999999a;
      uVar3 = 0x3fc999999999999a;
    }
    objcMsg_colorWithRed_green_blue_alpha_(uVar1,uVar2,uVar3,0x3ff0000000000000,&_OBJC_CLASS___UIColor);
    _objc_retainAutoreleasedReturnValue();
  }
  _objc_autoreleaseReturnValue();
  return;
}

/* ---- 0x220e8  FUN_000220e8 ---- */
void FUN_000220e8(void)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  ulong uVar4;
  long lVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined auVar6 [16];
  
  uVar2 = _objc_retain();
  uVar3 = _objc_opt_class(&_OBJC_CLASS___NSString);
  uVar4 = _objc_opt_isKindOfClass(uVar2,uVar3);
  if (((uVar4 & 1) != 0) && (auVar6 = objcMsg_length(uVar2), auVar6._0_8_ != 0)) {
    auVar6 = objcMsg_rangeOfString_(uVar2,auVar6._8_8_,&cf_T);
    uVar3 = auVar6._8_8_;
    lVar5 = auVar6._0_8_;
    if (lVar5 != 0x7fffffffffffffff) {
      auVar6 = objcMsg_length(uVar2);
      uVar3 = auVar6._8_8_;
      if (lVar5 + 6U <= auVar6._0_8_) {
        objcMsg_substringWithRange_(uVar2,uVar3,lVar5 + 1,5);
        auVar6 = _objc_retainAutoreleasedReturnValue();
        uVar3 = auVar6._0_8_;
        iVar1 = objcMsg_characterAtIndex_(uVar3,auVar6._8_8_,2);
        if (iVar1 == 0x3a) goto LAB_000222b0;
        _objc_release(uVar3);
        uVar3 = extraout_x1;
      }
    }
    lVar5 = objcMsg_rangeOfString_(uVar2,uVar3,&cf__);
    if ((lVar5 != 0) && (lVar5 != 0x7fffffffffffffff)) {
      auVar6 = objcMsg_length(uVar2);
      if (auVar6._0_8_ < lVar5 + 3U) goto LAB_000221fc;
      objcMsg_substringToIndex_(uVar2,auVar6._8_8_,lVar5);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      uVar4 = objcMsg_integerValue();
      _objc_release(uVar3);
      uVar3 = extraout_x1_00;
      if (0x17 < uVar4) goto LAB_000221fc;
LAB_000222d0:
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar3,&cf__02ld_00);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      goto LAB_000222b0;
    }
LAB_000221fc:
    auVar6 = objcMsg_length(uVar2);
    if (auVar6._0_8_ == 4) {
      iVar1 = objcMsg_characterAtIndex_(uVar2,auVar6._8_8_,0);
      if (iVar1 - 0x30U < 10) {
        iVar1 = objcMsg_characterAtIndex_(uVar2,extraout_x1_01,1);
        if (iVar1 - 0x30U < 10) {
          objcMsg_substringToIndex_(uVar2,extraout_x1_02,2);
          uVar3 = _objc_retainAutoreleasedReturnValue();
          uVar4 = objcMsg_integerValue();
          _objc_release(uVar3);
          uVar3 = extraout_x1_03;
          if (uVar4 < 0x18) goto LAB_000222d0;
        }
      }
    }
    auVar6 = objcMsg_length(uVar2);
    if (auVar6._0_8_ < 3) {
      iVar1 = objcMsg_characterAtIndex_(uVar2,auVar6._8_8_,0);
      uVar3 = 0;
      if (9 < iVar1 - 0x30U) goto LAB_000222b0;
      auVar6 = objcMsg_integerValue(uVar2);
      uVar3 = auVar6._8_8_;
      if (auVar6._0_8_ < 0x18) goto LAB_000222d0;
    }
  }
  uVar3 = 0;
LAB_000222b0:
  _objc_release(uVar2);
  _objc_autoreleaseReturnValue(uVar3);
  return;
}

/* ---- 0x222f4  FUN_000222f4 ---- */
void FUN_000222f4(void)

{
  cfstringStruct *pcVar1;
  int iVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  ulong uVar10;
  undefined8 uVar11;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  long lVar12;
  ulong uVar13;
  undefined8 uVar14;
  undefined auVar15 [16];
  undefined auVar16 [16];
  undefined auVar17 [16];
  undefined auVar18 [16];
  undefined8 local_160;
  long lStack_158;
  long *local_150;
  undefined8 uStack_148;
  undefined8 local_140;
  undefined8 uStack_138;
  undefined8 uStack_130;
  undefined8 uStack_128;
  cfstringStruct *local_120;
  cfstringStruct *pcStack_118;
  cfstringStruct *local_110;
  undefined8 local_108;
  undefined8 uStack_100;
  undefined8 local_f8;
  undefined auStack_f0 [128];
  long local_70;
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  uVar3 = _objc_retain();
  lVar4 = objcMsg_count();
  if (lVar4 == 0) {
    uVar9 = 0;
  }
  else {
    objcMsg_array(&_OBJC_CLASS___NSMutableArray);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    lStack_158 = 0;
    local_160 = 0;
    uStack_148 = 0;
    local_150 = (long *)0x0;
    uStack_138 = 0;
    local_140 = 0;
    uStack_128 = 0;
    uStack_130 = 0;
    auVar15 = _objc_retain(uVar3);
    uVar9 = auVar15._0_8_;
    auVar15 = objcMsg_countByEnumeratingWithState_objects_count_(uVar9,auVar15._8_8_,&local_160,auStack_f0,0x10);
    if (auVar15._0_8_ != 0) {
      lVar4 = *local_150;
      do {
        uVar8 = auVar15._8_8_;
        lVar12 = 0;
        do {
          if (*local_150 != lVar4) {
            _objc_enumerationMutation(uVar9);
            uVar8 = extraout_x1;
          }
          uVar14 = *(undefined8 *)(lStack_158 + lVar12 * 8);
          objcMsg_objectForKeyedSubscript_(uVar14,uVar8,&cf_time);
          auVar16 = _objc_retainAutoreleasedReturnValue();
          uVar8 = auVar16._0_8_;
          objcMsg_objectForKeyedSubscript_(uVar14,auVar16._8_8_,&cf_cond);
          uVar14 = _objc_retainAutoreleasedReturnValue();
          lVar6 = objcMsg_length(uVar8);
          if ((lVar6 != 0) && (lVar6 = objcMsg_length(uVar14), lVar6 != 0)) {
            objcMsg_lastObject(uVar5);
            auVar16 = _objc_retainAutoreleasedReturnValue();
            uVar7 = auVar16._8_8_;
            lVar6 = auVar16._0_8_;
            if (lVar6 == 0) {
LAB_00022468:
              local_120 = &cf_start;
              pcStack_118 = &cf_end;
              local_110 = &cf_cond;
              local_108 = uVar8;
              uStack_100 = uVar8;
              local_f8 = uVar14;
              objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,uVar7,&local_108,&local_120,3);
              uVar7 = _objc_retainAutoreleasedReturnValue();
              auVar16 = objcMsg_mutableCopy();
              objcMsg_addObject_(uVar5,auVar16._8_8_,auVar16._0_8_);
              _objc_release(auVar16._0_8_);
              _objc_release(uVar7);
            }
            else {
              objcMsg_objectForKeyedSubscript_(lVar6,uVar7,&cf_cond);
              auVar16 = _objc_retainAutoreleasedReturnValue();
              iVar2 = objcMsg_isEqualToString_(auVar16._0_8_,auVar16._8_8_,uVar14);
              _objc_release(auVar16._0_8_);
              uVar7 = extraout_x1_00;
              if (iVar2 == 0) goto LAB_00022468;
              objcMsg_setObject_forKeyedSubscript_(lVar6,extraout_x1_00,uVar8,&cf_end);
            }
            _objc_release(lVar6);
          }
          _objc_release(uVar14);
          _objc_release(uVar8);
          lVar12 = lVar12 + 1;
          uVar8 = extraout_x1_01;
        } while (auVar15._0_8_ != lVar12);
        auVar15 = objcMsg_countByEnumeratingWithState_objects_count_(uVar9,extraout_x1_01,&local_160,auStack_f0,0x10);
      } while (auVar15._0_8_ != 0);
    }
    _objc_release(uVar9);
    auVar15 = objcMsg_count(uVar5);
    if (auVar15._0_8_ == 0) {
      uVar9 = 0;
    }
    else {
      objcMsg_objectAtIndexedSubscript_(uVar5,auVar15._8_8_,0);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      auVar15 = objcMsg_count(uVar5);
      if (auVar15._0_8_ == 1) {
        objcMsg_count(uVar9);
        objcMsg_objectForKeyedSubscript_(uVar8,extraout_x1_02,&cf_cond);
        auVar15 = _objc_retainAutoreleasedReturnValue();
        uVar14 = auVar15._0_8_;
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,&cf__geg_);
        uVar9 = _objc_retainAutoreleasedReturnValue();
      }
      else {
        objcMsg_objectForKeyedSubscript_(uVar8,auVar15._8_8_,&cf_start);
        auVar15 = _objc_retainAutoreleasedReturnValue();
        objcMsg_objectForKeyedSubscript_(uVar8,auVar15._8_8_,&cf_end);
        auVar16 = _objc_retainAutoreleasedReturnValue();
        auVar17 = objcMsg_isEqualToString_(auVar15._0_8_,auVar16._8_8_,auVar16._0_8_);
        objcMsg_objectForKeyedSubscript_(uVar8,auVar17._8_8_,&cf_start);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        if ((auVar17 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          objcMsg_objectForKeyedSubscript_(uVar8,auVar18._8_8_,&cf_end);
          auVar17 = _objc_retainAutoreleasedReturnValue();
          uVar9 = auVar17._0_8_;
          objcMsg_objectForKeyedSubscript_(uVar8,auVar17._8_8_,&cf_cond);
          auVar17 = _objc_retainAutoreleasedReturnValue();
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar17._8_8_,&cf________);
          uVar14 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar17._0_8_);
        }
        else {
          objcMsg_objectForKeyedSubscript_(uVar8,auVar18._8_8_,&cf_cond);
          auVar17 = _objc_retainAutoreleasedReturnValue();
          uVar9 = auVar17._0_8_;
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar17._8_8_,&cf_____);
          uVar14 = _objc_retainAutoreleasedReturnValue();
        }
        _objc_release(uVar9);
        _objc_release(auVar18._0_8_);
        _objc_release(auVar16._0_8_);
        _objc_release(auVar15._0_8_);
        auVar15 = objcMsg_count(uVar5);
        uVar9 = auVar15._8_8_;
        if (1 < auVar15._0_8_) {
          uVar13 = 1;
          do {
            objcMsg_objectAtIndexedSubscript_(uVar5,uVar9,uVar13);
            auVar15 = _objc_retainAutoreleasedReturnValue();
            objcMsg_objectForKeyedSubscript_(auVar15._0_8_,auVar15._8_8_,&cf_cond);
            uVar9 = _objc_retainAutoreleasedReturnValue();
            uVar10 = FUN_00022a54();
            _objc_release(uVar9);
            _objc_release(auVar15._0_8_);
            if ((uVar10 & 1) != 0) {
              objcMsg_objectAtIndexedSubscript_(uVar5,extraout_x1_03,uVar13);
              auVar15 = _objc_retainAutoreleasedReturnValue();
              uVar9 = auVar15._8_8_;
              if (auVar15._0_8_ != 0) goto LAB_000227ac;
              break;
            }
            uVar13 = uVar13 + 1;
            auVar15 = objcMsg_count(uVar5);
            uVar9 = auVar15._8_8_;
          } while (uVar13 < auVar15._0_8_);
        }
        objcMsg_objectAtIndexedSubscript_(uVar5,uVar9,1);
        auVar15 = _objc_retainAutoreleasedReturnValue();
LAB_000227ac:
        uVar7 = auVar15._0_8_;
        objcMsg_objectForKeyedSubscript_(uVar7,auVar15._8_8_,&cf_cond);
        uVar9 = _objc_retainAutoreleasedReturnValue();
        iVar2 = FUN_00022a54();
        objcMsg_objectForKeyedSubscript_(uVar7,extraout_x1_04,&cf_start);
        auVar15 = _objc_retainAutoreleasedReturnValue();
        objcMsg_objectForKeyedSubscript_(uVar7,auVar15._8_8_,&cf_cond);
        auVar16 = _objc_retainAutoreleasedReturnValue();
        pcVar1 = &cf__;
        if (iVar2 == 0) {
          pcVar1 = &cf__;
        }
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar16._8_8_,pcVar1);
        uVar11 = _objc_retainAutoreleasedReturnValue();
        _objc_release(auVar16._0_8_);
        _objc_release(auVar15._0_8_);
        _objc_release(uVar9);
        objcMsg_stringByAppendingString_(uVar14,extraout_x1_05,uVar11);
        uVar9 = _objc_retainAutoreleasedReturnValue();
        _objc_release(uVar11);
        _objc_release(uVar7);
      }
      _objc_release(uVar14);
      _objc_release(uVar8);
    }
    _objc_release(uVar5);
  }
  _objc_release(uVar3);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_70) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  _objc_autoreleaseReturnValue(uVar9);
  return;
}

/* ---- 0x228dc  FUN_000228dc ---- */
void FUN_000228dc(void)

{
  undefined8 uVar1;
  
  uVar1 = DAT_00066318;
  DAT_00066318 = &PTR__OBJC_CLASS___NSConstantDictionary_0005f880;
  _objc_release(uVar1);
  return;
}

/* ---- 0x228f4  FUN_000228f4 ---- */
void FUN_000228f4(void)

{
  undefined8 uVar1;
  
  uVar1 = DAT_00066328;
  DAT_00066328 = &PTR__OBJC_CLASS___NSConstantDictionary_0005f8a8;
  _objc_release(uVar1);
  return;
}

/* ---- 0x2290c  FUN_0002290c ---- */
void FUN_0002290c(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined auVar3 [16];
  
  auVar3 = _objc_alloc(&_OBJC_CLASS___NSCalendar);
  uVar2 = objcMsg_initWithCalendarIdentifier_(auVar3._0_8_,auVar3._8_8_,
                       *(undefined8 *)PTR__NSCalendarIdentifierGregorian_00050158);
  uVar1 = DAT_00066340;
  DAT_00066340 = uVar2;
  _objc_release(uVar1);
  uVar2 = _objc_alloc_init(&_OBJC_CLASS___NSDateFormatter);
  uVar1 = DAT_00066338;
  DAT_00066338 = uVar2;
  _objc_release(uVar1);
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,extraout_x1,&cf_en_US_POSIX);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLocale_(DAT_00066338,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_setCalendar_(DAT_00066338,extraout_x1_00,DAT_00066340);
  objcMsg_setDateFormat_(DAT_00066338,extraout_x1_01,&cf_yyyy_MM_dd);
  return;
}

/* ---- 0x229c8  FUN_000229c8 ---- */
void FUN_000229c8(long param_1,undefined8 param_2)

{
  cfstringStruct *pcVar1;
  undefined8 extraout_x1;
  
  if (DAT_00066358 != -1) {
    _dispatch_once(&DAT_00066358,&PTR___NSConcreteGlobalBlock_00050f60);
    param_2 = extraout_x1;
  }
  if (param_1 - 1U < 7) {
    objcMsg_objectAtIndexedSubscript_(DAT_00066350,param_2,param_1);
    pcVar1 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
  }
  else {
    pcVar1 = &cf___;
  }
  _objc_autoreleaseReturnValue(pcVar1);
  return;
}

/* ---- 0x22a3c  FUN_00022a3c ---- */
void FUN_00022a3c(void)

{
  undefined8 uVar1;
  
  uVar1 = DAT_00066350;
  DAT_00066350 = &PTR__OBJC_CLASS___NSConstantArray_0005f868;
  _objc_release(uVar1);
  return;
}

/* ---- 0x22a54  FUN_00022a54 ---- */
undefined8 FUN_00022a54(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined auVar3 [16];
  
  auVar3 = _objc_retain();
  uVar1 = auVar3._0_8_;
  auVar3 = objcMsg_containsString_(uVar1,auVar3._8_8_,&cf__);
  if ((((auVar3 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
      (auVar3 = objcMsg_containsString_(uVar1,auVar3._8_8_,&cf__),
      (auVar3 & (undefined  [16])0x1) == (undefined  [16])0x0)) &&
     (auVar3 = objcMsg_containsString_(uVar1,auVar3._8_8_,&cf__),
     (auVar3 & (undefined  [16])0x1) == (undefined  [16])0x0)) {
    uVar2 = objcMsg_containsString_(uVar1,auVar3._8_8_,&cf__);
  }
  else {
    uVar2 = 1;
  }
  _objc_release(uVar1);
  return uVar2;
}

/* ---- 0x22ad4  FUN_00022ad4 ---- */
void FUN_00022ad4(void)

{
  long lVar1;
  
  _dlopen("/System/Library/PrivateFrameworks/WeatherFoundation.framework/WeatherFoundation",1);
  lVar1 = _dlopen("/System/Library/PrivateFrameworks/Weather.framework/Weather",1);
  if (lVar1 != 0) {
    DAT_00066368 = _dlsym(lVar1,"WAConditionsLineStringFromConditionCode");
  }
  return;
}

/* ---- 0x22b1c  FUN_00022b1c ---- */
void FUN_00022b1c(void)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 uVar3;
  double dVar4;
  undefined auVar5 [16];
  
  lVar1 = _objc_retain();
  if (lVar1 == 0) {
    uVar2 = 0;
  }
  else {
    uVar2 = _NSSelectorFromString(&cf_celsius);
    auVar5 = _objc_opt_respondsToSelector(lVar1,uVar2);
    uVar3 = auVar5._8_8_;
    if ((auVar5 & (undefined  [16])0x1) == (undefined  [16])0x0) {
      dVar4 = NAN;
    }
    else {
      dVar4 = (double)_objc_msgSend(lVar1,uVar2);
      uVar3 = extraout_x1;
    }
    uVar2 = 0;
    if (((dVar4 <= 250.0) && (-150.0 <= dVar4)) && (ABS(dVar4) != INFINITY)) {
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar3,&cf__);
      uVar2 = _objc_retainAutoreleasedReturnValue();
    }
  }
  _objc_release(lVar1);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0x22bf8  FUN_00022bf8 ---- */
void FUN_00022bf8(ulong param_1)

{
  undefined *puVar1;
  undefined8 uVar2;
  ulong uVar3;
  long lVar4;
  
  if ((param_1 < 0x30) && (DAT_00066368 != (code *)0x0)) {
    (*DAT_00066368)(param_1);
    puVar1 = (undefined *)_objc_retainAutoreleasedReturnValue();
    uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
    uVar3 = _objc_opt_isKindOfClass(puVar1,uVar2);
    if (((uVar3 & 1) != 0) && (lVar4 = objcMsg_length(puVar1), lVar4 != 0)) goto LAB_00022c7c;
    _objc_release(puVar1);
  }
  if (param_1 < 0x30) {
    puVar1 = (&PTR_cf_wS_00050fa0)[param_1];
  }
  else {
    puVar1 = (undefined *)0x0;
  }
LAB_00022c7c:
  _objc_autoreleaseReturnValue(puVar1);
  return;
}

/* ---- 0x22c8c  FUN_00022c8c ---- */
void FUN_00022c8c(ulong param_1,undefined8 param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 uVar4;
  ulong uVar5;
  undefined8 extraout_x1;
  undefined *puVar6;
  undefined auVar7 [16];
  
  if (param_1 < 0x30) {
    puVar6 = (&PTR_cf_tornado_00051120)[param_1];
    objcMsg_configurationWithPointSize_weight_scale_(&_OBJC_CLASS___UIImageSymbolConfiguration,param_2,4,2);
    _objc_retainAutoreleasedReturnValue();
    uVar1 = _objc_retain();
    auVar7 = _objc_opt_respondsToSelector
                       (&_OBJC_CLASS___UIImageSymbolConfiguration,
                        "configurationPreferringMulticolor");
    uVar4 = auVar7._8_8_;
    uVar2 = uVar1;
    if ((auVar7 & (undefined  [16])0x1) != (undefined  [16])0x0) {
      objcMsg_configurationPreferringMulticolor(&_OBJC_CLASS___UIImageSymbolConfiguration);
      auVar7 = _objc_retainAutoreleasedReturnValue();
      objcMsg_configurationByApplyingConfiguration_(uVar1,auVar7._8_8_,auVar7._0_8_);
      uVar2 = _objc_retainAutoreleasedReturnValue();
      _objc_release(uVar1);
      _objc_release(auVar7._0_8_);
      uVar4 = extraout_x1;
    }
    objcMsg_systemImageNamed_withConfiguration_(&_OBJC_CLASS___UIImage,uVar4,puVar6,uVar2);
    lVar3 = _objc_retainAutoreleasedReturnValue();
    _objc_release(uVar2);
    _objc_release(uVar1);
    if ((lVar3 != 0) || (lVar3 = _objc_getClass("WeatherImageLoader"), lVar3 == 0))
    goto LAB_00022de8;
    uVar4 = _NSSelectorFromString(&cf_conditionImageWithConditionIndex_);
    uVar5 = _objc_opt_respondsToSelector(lVar3,uVar4);
    if ((uVar5 & 1) != 0) {
      _objc_msgSend(lVar3,uVar4,param_1);
      uVar2 = _objc_retainAutoreleasedReturnValue();
      uVar4 = _objc_opt_class(&_OBJC_CLASS___UIImage);
      uVar5 = _objc_opt_isKindOfClass(uVar2,uVar4);
      uVar4 = uVar2;
      if ((uVar5 & 1) == 0) {
        uVar4 = 0;
      }
      lVar3 = _objc_retain(uVar4);
      _objc_release(uVar2);
      goto LAB_00022de8;
    }
  }
  lVar3 = 0;
LAB_00022de8:
  _objc_autoreleaseReturnValue(lVar3);
  return;
}

/* ---- 0x22e00  FUN_00022e00 ---- */
void FUN_00022e00(long param_1)

{
  undefined auVar1 [16];
  
  objcMsg_sharedProvider(&objc::class_t::DIWeatherProvider);
  auVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_handleNetworkReachable_(auVar1._0_8_,auVar1._8_8_,*(undefined *)(param_1 + 0x20));
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x22e40  _DIWeatherLog ---- */
void _DIWeatherLog(void)

{
  undefined8 uVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined *local_58;
  undefined8 local_50;
  code *local_48;
  undefined *puStack_40;
  undefined8 local_38;
  
  uVar1 = _objc_retain();
  lVar2 = objcMsg_length();
  if (lVar2 != 0) {
    uVar3 = objcMsg_copy(uVar1);
    FUN_00022efc();
    uVar4 = _objc_retainAutoreleasedReturnValue();
    local_58 = PTR___NSConcreteStackBlock_00050238;
    local_50 = 0xc2000000;
    local_48 = FUN_00022f3c;
    puStack_40 = &DAT_000509a0;
    local_38 = uVar3;
    uVar3 = _objc_retain(uVar3);
    _dispatch_async(uVar4,&local_58);
    _objc_release(uVar4);
    _objc_release(local_38);
    _objc_release(uVar3);
  }
  _objc_release(uVar1);
  return;
}

/* ---- 0x22efc  FUN_00022efc ---- */
void FUN_00022efc(void)

{
  if (DAT_00066378 != -1) {
    _dispatch_once(&DAT_00066378,&PTR___NSConcreteGlobalBlock_000512c0);
  }
  _objc_retainAutoreleaseReturnValue(DAT_00066370);
  return;
}

/* ---- 0x22f3c  FUN_00022f3c ---- */
void FUN_00022f3c(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 uVar4;
  ulong uVar5;
  long lVar6;
  undefined8 uVar7;
  ulong uVar8;
  ulong uVar9;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  ulong uVar10;
  ulong uVar11;
  undefined auVar12 [16];
  undefined auVar13 [16];
  undefined auVar14 [16];
  undefined auVar15 [16];
  undefined auStack_88 [32];
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_autoreleasePoolPush();
  FUN_000231f8(auStack_88);
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1,&cf__s__);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  FUN_0002324c();
  objcMsg_defaultManager(&_OBJC_CLASS___NSFileManager);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  auVar13 = objcMsg_fileExistsAtPath_(auVar12._0_8_,auVar12._8_8_,
                         &cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log);
  if ((auVar13 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    objcMsg_writeToFile_atomically_encoding_error_(uVar2,auVar13._8_8_,&cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log,1,4,0)
    ;
  }
  else {
    objcMsg_fileHandleForWritingAtPath_(&_OBJC_CLASS___NSFileHandle,auVar13._8_8_,
                 &cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log);
    lVar3 = _objc_retainAutoreleasedReturnValue();
    if (lVar3 != 0) {
      objcMsg_seekToEndOfFile(lVar3);
      objcMsg_dataUsingEncoding_(uVar2,extraout_x1_00,4);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_writeData_(lVar3,auVar13._8_8_,auVar13._0_8_);
      _objc_release(auVar13._0_8_);
      objcMsg_closeFile(lVar3);
      objcMsg_defaultManager(&_OBJC_CLASS___NSFileManager);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_attributesOfItemAtPath_error_(auVar13._0_8_,auVar13._8_8_,
                   &cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log,0);
      auVar14 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectForKeyedSubscript_(auVar14._0_8_,auVar14._8_8_,*(undefined8 *)PTR__NSFileSize_00050188);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      uVar5 = objcMsg_unsignedLongLongValue();
      _objc_release(uVar4);
      if (0x20000 < uVar5) {
        objcMsg_dataWithContentsOfFile_(&_OBJC_CLASS___NSData,extraout_x1_01,
                     &cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        uVar5 = objcMsg_length();
        if (0x10000 < uVar5) {
          lVar6 = objcMsg_length(uVar4);
          uVar10 = lVar6 - 0x10000;
          uVar7 = _objc_retainAutorelease(uVar4);
          lVar6 = objcMsg_bytes();
          uVar8 = objcMsg_length(uVar7);
          uVar5 = uVar10;
          uVar11 = uVar10;
          if (uVar10 < uVar8) {
            do {
              uVar8 = uVar11 + 1;
              uVar5 = uVar8;
              if (*(char *)(lVar6 + uVar11) == '\n') break;
              uVar9 = objcMsg_length(uVar7);
              uVar5 = uVar10;
              uVar11 = uVar8;
            } while (uVar8 < uVar9);
          }
          auVar15 = objcMsg_length(uVar7);
          objcMsg_subdataWithRange_(uVar7,auVar15._8_8_,uVar5,auVar15._0_8_ - uVar5);
          auVar15 = _objc_retainAutoreleasedReturnValue();
          objcMsg_writeToFile_atomically_(auVar15._0_8_,auVar15._8_8_,
                       &cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log,1);
          _objc_release(auVar15._0_8_);
        }
        _objc_release(uVar4);
      }
      _objc_release(auVar14._0_8_);
      _objc_release(auVar13._0_8_);
    }
    _objc_release(lVar3);
  }
  _objc_release(auVar12._0_8_);
  _objc_release(uVar2);
  _objc_autoreleasePoolPop(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_68) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  return;
}

/* ---- 0x231f8  FUN_000231f8 ---- */
void FUN_000231f8(char *param_1)

{
  tm tStack_60;
  time_t local_28;
  
  local_28 = _time((time_t *)0x0);
  _localtime_r(&local_28,&tStack_60);
  _strftime(param_1,0x20,"%Y-%m-%d %H:%M:%S",&tStack_60);
  return;
}

/* ---- 0x2324c  FUN_0002324c ---- */
void FUN_0002324c(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined auVar3 [16];
  undefined8 local_48;
  undefined **ppuStack_40;
  long local_38;
  
  local_38 = *(long *)PTR____stack_chk_guard_00050260;
  objcMsg_stringByDeletingLastPathComponent(&cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_defaultManager(&_OBJC_CLASS___NSFileManager);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  uVar2 = auVar3._0_8_;
  auVar3 = objcMsg_fileExistsAtPath_(uVar2,auVar3._8_8_,uVar1);
  if ((auVar3 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    local_48 = *(undefined8 *)PTR__NSFilePosixPermissions_00050170;
    ppuStack_40 = &PTR__OBJC_CLASS___NSConstantIntegerNumber_0005f8d0;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar3._8_8_,&ppuStack_40,&local_48,1);
    auVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_createDirectoryAtPath_withIntermediateDirectories_attributes_error_(uVar2,auVar3._8_8_,uVar1,1,auVar3._0_8_,0);
    _objc_release(auVar3._0_8_);
  }
  _objc_release(uVar2);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_38) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x23348  _DIWeatherLogClear ---- */
void _DIWeatherLogClear(void)

{
  undefined8 uVar1;
  
  FUN_00022efc();
  uVar1 = _objc_retainAutoreleasedReturnValue();
  _dispatch_async(uVar1,&PTR___NSConcreteGlobalBlock_000512a0);
  _objc_release(uVar1);
  return;
}

/* ---- 0x23380  FUN_00023380 ---- */
void FUN_00023380(void)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 in_x6;
  undefined8 in_x7;
  undefined auVar2 [16];
  undefined *puVar3;
  undefined auStack_48 [32];
  long local_28;
  
  local_28 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_autoreleasePoolPush();
  FUN_0002324c();
  puVar3 = auStack_48;
  FUN_000231f8(auStack_48);
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1,&cf__);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_writeToFile_atomically_encoding_error_(auVar2._0_8_,auVar2._8_8_,&cf__var_mobile_Library_Caches_com_zhuifeng_dateinfo_log,1,
               4,0,in_x6,in_x7,puVar3);
  _objc_release(auVar2._0_8_);
  _objc_autoreleasePoolPop(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_28) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x23430  FUN_00023430 ---- */
void FUN_00023430(void)

{
  undefined8 uVar1;
  dispatch_queue_t pdVar2;
  
  pdVar2 = _dispatch_queue_create("com.zhuifeng.dateinfo.weatherlog",(dispatch_queue_attr_t)0x0);
  uVar1 = DAT_00066370;
  DAT_00066370 = pdVar2;
  _objc_release(uVar1);
  return;
}

/* ---- 0x237d4  FUN_000237d4 ---- */
bool FUN_000237d4(undefined param_1 [16],undefined param_2 [16],double param_3,double param_4,
                 undefined8 param_5,double *param_6)

{
  char *pcVar1;
  bool bVar2;
  int iVar3;
  long lVar4;
  long lVar5;
  undefined8 uVar6;
  ulong uVar7;
  long lVar8;
  undefined8 uVar9;
  ulong uVar10;
  long lVar11;
  undefined8 extraout_x1;
  double dVar12;
  double dVar13;
  double dVar14;
  double dVar15;
  double dVar16;
  double dVar17;
  double dVar18;
  undefined auVar19 [16];
  cfstringStruct *local_c0 [3];
  long local_a8;
  
  local_a8 = *(long *)PTR____stack_chk_guard_00050260;
  lVar4 = _objc_retain();
  bVar2 = false;
  if ((lVar4 == 0) || (param_6 == (double *)0x0)) goto LAB_00023ab0;
  objcMsg_superview(lVar4);
  lVar5 = _objc_retainAutoreleasedReturnValue();
  if (lVar5 == 0) {
LAB_00023a6c:
    bVar2 = false;
  }
  else {
    uVar6 = _NSSelectorFromString(&cf_frameForDisplayItemWithIdentifier_);
    uVar7 = _objc_opt_respondsToSelector(lVar5,uVar6);
    if ((uVar7 & 1) == 0) goto LAB_00023a6c;
    _objc_opt_class(lVar5);
    _NSStringFromClass();
    auVar19 = _objc_retainAutoreleasedReturnValue();
    iVar3 = objcMsg_hasPrefix_(auVar19._0_8_,auVar19._8_8_,&cf_STUI);
    pcVar1 = "STUIStatusBarTimeItem";
    if (iVar3 == 0) {
      pcVar1 = "_UIStatusBarTimeItem";
    }
    lVar8 = _objc_getClass(pcVar1);
    if (lVar8 == 0) {
      bVar2 = false;
    }
    else {
      local_c0[1] = &cf_shortTimeDisplayIdentifier;
      local_c0[0] = &cf_timeDisplayIdentifier;
      local_c0[2] = &cf_pillTimeDisplayIdentifier;
      objcMsg_bounds(lVar4);
      dVar12 = (double)_CGRectGetWidth();
      uVar7 = 0;
      bVar2 = true;
      dVar15 = -10.0;
      do {
        uVar9 = _NSSelectorFromString(local_c0[uVar7]);
        uVar10 = _objc_opt_respondsToSelector(lVar8,uVar9);
        dVar16 = dVar15;
        dVar17 = param_3;
        dVar18 = param_4;
        if ((uVar10 & 1) != 0) {
          _objc_msgSend(lVar8,uVar9);
          lVar11 = _objc_retainAutoreleasedReturnValue();
          dVar16 = dVar15;
          dVar17 = param_3;
          dVar18 = param_4;
          if (lVar11 != 0) {
            _objc_msgSend(lVar5,uVar6,lVar11);
            dVar13 = (double)objcMsg_convertRect_fromView_(lVar4,extraout_x1,lVar5);
            dVar16 = dVar15;
            dVar17 = param_3;
            dVar18 = param_4;
            uVar10 = _CGRectIsEmpty();
            if ((((((uVar10 & 1) == 0) &&
                  (dVar16 = dVar15, dVar17 = param_3, dVar18 = param_4,
                  uVar10 = _CGRectIsNull(dVar13), (uVar10 & 1) == 0)) &&
                 (dVar16 = dVar15, dVar17 = param_3, dVar18 = param_4,
                 uVar10 = _CGRectIsInfinite(dVar13), (uVar10 & 1) == 0)) &&
                (((dVar16 = INFINITY, ABS(dVar13) != INFINITY &&
                  (dVar16 = INFINITY, ABS(dVar15) != INFINITY)) &&
                 ((dVar16 = INFINITY, ABS(param_3) != INFINITY &&
                  ((dVar16 = INFINITY, ABS(param_4) != INFINITY && (10.0 <= param_3)))))))) &&
               ((param_3 <= 160.0 &&
                ((((6.0 <= param_4 && (param_4 <= 60.0)) &&
                  (dVar16 = dVar15, dVar17 = param_3, dVar18 = param_4,
                  dVar14 = (double)_CGRectGetMidX(dVar13), 10.0 <= dVar14)) &&
                 (dVar14 <= dVar12 + -10.0)))))) {
              *param_6 = dVar13;
              param_6[1] = dVar15;
              param_6[2] = param_3;
              param_6[3] = param_4;
              _objc_release(lVar11);
              goto LAB_00023a78;
            }
          }
          _objc_release(lVar11);
        }
        bVar2 = uVar7 < 2;
        uVar7 = uVar7 + 1;
        dVar15 = dVar16;
        param_3 = dVar17;
        param_4 = dVar18;
      } while (uVar7 != 3);
      bVar2 = false;
LAB_00023a78:
      lVar8 = 0x10;
      do {
        _objc_release(*(undefined8 *)((long)local_c0 + lVar8));
        lVar8 = lVar8 + -8;
      } while (lVar8 != -8);
    }
    _objc_release(auVar19._0_8_);
  }
  _objc_release(lVar5);
LAB_00023ab0:
  _objc_release(lVar4);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_a8) {
    return bVar2;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x23b10  _DIInstallStatusBarHotspot ---- */
void _DIInstallStatusBarHotspot(undefined8 param_1,undefined8 param_2)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined *local_60;
  undefined8 local_58;
  code *local_50;
  undefined *puStack_48;
  undefined8 local_40;
  undefined8 local_38;
  
  uVar2 = _objc_retain();
  local_38 = _objc_retain(param_2);
  lVar1 = DAT_000663a8;
  local_60 = PTR___NSConcreteStackBlock_00050238;
  local_58 = 0xc2000000;
  local_50 = FUN_00023bd0;
  puStack_48 = &DAT_000512e0;
  local_40 = uVar2;
  uVar3 = _objc_retain();
  uVar2 = _objc_retain(uVar2);
  if (lVar1 != -1) {
    _dispatch_once(&DAT_000663a8,&local_60);
  }
  _objc_release(local_38);
  _objc_release(local_40);
  _objc_release(uVar3);
  _objc_release(uVar2);
  return;
}

/* ---- 0x23bd0  FUN_00023bd0 ---- */
void FUN_00023bd0(long param_1)

{
  undefined8 uVar1;
  undefined8 uVar2;
  
  uVar2 = objcMsg_copy(*(undefined8 *)(param_1 + 0x20));
  uVar1 = DAT_00066380;
  DAT_00066380 = uVar2;
  _objc_release(uVar1);
  uVar2 = objcMsg_copy(*(undefined8 *)(param_1 + 0x28));
  uVar1 = DAT_00066388;
  DAT_00066388 = uVar2;
  _objc_release(uVar1);
  uVar2 = _objc_alloc_init(&objc::class_t::DIClockTapTarget);
  uVar1 = DAT_000663a0;
  DAT_000663a0 = uVar2;
  _objc_release(uVar1);
  objcMsg_weakObjectsHashTable(&_OBJC_CLASS___NSHashTable);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar1 = DAT_00066390;
  DAT_00066390 = uVar2;
  _objc_release(uVar1);
  objcMsg_weakObjectsHashTable(&_OBJC_CLASS___NSHashTable);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar1 = DAT_00066398;
  DAT_00066398 = uVar2;
  _objc_release(uVar1);
  FUN_00023ca4(&cf__UIStatusBarForegroundView);
  FUN_00023ca4(&cf_STUIStatusBarForegroundView);
  return;
}

/* ---- 0x23ca4  FUN_00023ca4 ---- */
void FUN_00023ca4(void)

{
  long lVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  ulong uVar5;
  undefined *local_70;
  undefined8 local_68;
  code *local_60;
  undefined *puStack_58;
  undefined8 local_50;
  char *pcStack_48;
  
  _objc_retainAutorelease();
  objcMsg_UTF8String();
  lVar1 = _objc_getClass();
  if (lVar1 != 0) {
    lVar2 = _class_getInstanceMethod(lVar1,"layoutSubviews");
    if (lVar2 != 0) {
      local_50 = _method_getImplementation();
      local_70 = PTR___NSConcreteStackBlock_00050238;
      local_68 = 0xc0000000;
      local_60 = FUN_00023fd4;
      puStack_58 = &DAT_00051328;
      pcStack_48 = "layoutSubviews";
      uVar3 = _objc_retainBlock(&local_70);
      uVar4 = _imp_implementationWithBlock();
      _objc_release(uVar3);
      uVar3 = _method_getTypeEncoding(lVar2);
      uVar5 = _class_addMethod(lVar1,"layoutSubviews",uVar4,uVar3);
      if ((uVar5 & 1) == 0) {
        _method_setImplementation(lVar2,uVar4);
      }
    }
  }
  return;
}

/* ---- 0x23d7c  FUN_00023d7c ---- */
void FUN_00023d7c(long param_1,long param_2)

{
  __Block_object_assign((void *)(param_1 + 0x20),*(void **)(param_2 + 0x20),7);
  __Block_object_assign((void *)(param_1 + 0x28),*(void **)(param_2 + 0x28),7);
  return;
}

/* ---- 0x23db8  _DISetStatusBarHotspotEnabled ---- */
void _DISetStatusBarHotspotEnabled(undefined8 param_1)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  long lVar3;
  long lVar4;
  undefined auVar5 [16];
  undefined8 local_110;
  long lStack_108;
  long *local_100;
  undefined8 uStack_f8;
  undefined8 local_f0;
  undefined8 uStack_e8;
  undefined8 uStack_e0;
  undefined8 uStack_d8;
  undefined auStack_c8 [128];
  long local_48;
  
  local_48 = *(long *)PTR____stack_chk_guard_00050260;
  DAT_000660e0 = (undefined)param_1;
  lStack_108 = 0;
  local_110 = 0;
  uStack_f8 = 0;
  local_100 = (long *)0x0;
  uStack_e8 = 0;
  local_f0 = 0;
  uStack_d8 = 0;
  uStack_e0 = 0;
  auVar5 = _objc_retain(DAT_00066390);
  uVar1 = auVar5._0_8_;
  auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar5._8_8_,&local_110,auStack_c8,0x10);
  if (auVar5._0_8_ != 0) {
    lVar3 = *local_100;
    do {
      uVar2 = auVar5._8_8_;
      lVar4 = 0;
      do {
        if (*local_100 != lVar3) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1;
        }
        objcMsg_setUserInteractionEnabled_(*(undefined8 *)(lStack_108 + lVar4 * 8),uVar2,param_1);
        lVar4 = lVar4 + 1;
        uVar2 = extraout_x1_00;
      } while (auVar5._0_8_ != lVar4);
      auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_00,&local_110,auStack_c8,0x10);
    } while (auVar5._0_8_ != 0);
  }
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_48) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x23eb8  _DIStatusBarHotspotRefresh ---- */
void _DIStatusBarHotspotRefresh(void)

{
  undefined8 uVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  long lVar4;
  long lVar5;
  undefined auVar6 [16];
  undefined8 local_110;
  long lStack_108;
  long *local_100;
  undefined8 uStack_f8;
  undefined8 local_f0;
  undefined8 uStack_e8;
  undefined8 uStack_e0;
  undefined8 uStack_d8;
  undefined auStack_c8 [128];
  long local_48;
  
  local_48 = *(long *)PTR____stack_chk_guard_00050260;
  lStack_108 = 0;
  local_110 = 0;
  uStack_f8 = 0;
  local_100 = (long *)0x0;
  uStack_e8 = 0;
  local_f0 = 0;
  uStack_d8 = 0;
  uStack_e0 = 0;
  auVar6 = _objc_retain(DAT_00066390);
  uVar1 = auVar6._0_8_;
  lVar2 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar6._8_8_,&local_110,auStack_c8,0x10);
  if (lVar2 != 0) {
    lVar4 = *local_100;
    do {
      lVar5 = 0;
      do {
        if (*local_100 != lVar4) {
          _objc_enumerationMutation(uVar1);
        }
        objcMsg_superview(*(undefined8 *)(lStack_108 + lVar5 * 8));
        uVar3 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setNeedsLayout();
        objcMsg_layoutIfNeeded(uVar3);
        _objc_release(uVar3);
        lVar5 = lVar5 + 1;
      } while (lVar2 != lVar5);
      lVar2 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1,&local_110,auStack_c8,0x10);
    } while (lVar2 != 0);
  }
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_48) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x23fc8  _DISetAvoidActivity ---- */
void _DISetAvoidActivity(undefined param_1)

{
  DAT_000661a8 = param_1;
  _DIStatusBarHotspotRefresh();
  return;
}

/* ---- 0x23fd4  FUN_00023fd4 ---- */
void FUN_00023fd4(undefined param_1 [16],undefined param_2 [16],double param_3,long param_4,
                 undefined8 param_5)

{
  uint uVar1;
  undefined *puVar2;
  int iVar3;
  undefined8 uVar4;
  long lVar5;
  ulong uVar6;
  long lVar7;
  long lVar8;
  undefined8 uVar9;
  long lVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  long lVar13;
  long lVar14;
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
  uint uVar15;
  long lVar16;
  long lVar17;
  double dVar18;
  double dVar19;
  double dVar20;
  double dVar21;
  undefined auVar22 [16];
  undefined8 local_170;
  undefined8 uStack_168;
  double local_160;
  undefined8 uStack_158;
  undefined8 local_150;
  long lStack_148;
  long *local_140;
  undefined8 uStack_138;
  undefined8 local_130;
  undefined8 uStack_128;
  undefined8 uStack_120;
  undefined8 uStack_118;
  undefined auStack_110 [128];
  long local_90;
  
  local_90 = *(long *)PTR____stack_chk_guard_00050260;
  uVar4 = _objc_retain(param_5);
  (**(code **)(param_4 + 0x20))(uVar4,*(undefined8 *)(param_4 + 0x28));
  lVar5 = _objc_retain(uVar4);
  uVar4 = _objc_opt_class(&_OBJC_CLASS___UIView);
  uVar6 = _objc_opt_isKindOfClass(lVar5,uVar4);
  if ((uVar6 & 1) == 0) goto LAB_000246c0;
  objcMsg_bounds(lVar5);
  dVar18 = (double)_CGRectGetWidth();
  if ((dVar18 < 200.0) || (DAT_000663b0 == lVar5)) goto LAB_000246c0;
  lVar7 = _objc_retain();
  puVar2 = PTR__CGRectZero_000500f8;
  uStack_168 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 8);
  local_170 = *(undefined8 *)PTR__CGRectZero_000500f8;
  uStack_158 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18);
  local_160 = *(double *)(PTR__CGRectZero_000500f8 + 0x10);
  DAT_000663b0 = lVar5;
  iVar3 = FUN_000237d4(lVar5,&local_170);
  _objc_getAssociatedObject(lVar5,&DAT_000663b8);
  lVar8 = _objc_retainAutoreleasedReturnValue();
  if (lVar8 == 0) {
    _objc_alloc(&_OBJC_CLASS___UIView);
    param_3 = *(double *)(puVar2 + 0x10);
    lVar8 = objcMsg_initWithFrame_(*(undefined8 *)puVar2,*(undefined8 *)(puVar2 + 8),param_3,
                         *(undefined8 *)(puVar2 + 0x18));
    objcMsg_clearColor(&_OBJC_CLASS___UIColor);
    auVar22 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setBackgroundColor_(lVar8,auVar22._8_8_,auVar22._0_8_);
    _objc_release(auVar22._0_8_);
    objcMsg_setOpaque_(lVar8,extraout_x1,0);
    objcMsg_setUserInteractionEnabled_(lVar8,extraout_x1_00,DAT_000660e0);
    objcMsg_setMultipleTouchEnabled_(lVar8,extraout_x1_01,0);
    auVar22 = _objc_alloc(&_OBJC_CLASS___UITapGestureRecognizer);
    auVar22 = objcMsg_initWithTarget_action_(auVar22._0_8_,auVar22._8_8_,DAT_000663a0,"handleTap:");
    uVar4 = auVar22._0_8_;
    objcMsg_setNumberOfTapsRequired_(uVar4,auVar22._8_8_,1);
    objcMsg_setNumberOfTouchesRequired_(uVar4,extraout_x1_02,1);
    objcMsg_setCancelsTouchesInView_(uVar4,extraout_x1_03,1);
    objcMsg_setDelegate_(uVar4,extraout_x1_04,DAT_000663a0);
    objcMsg_addGestureRecognizer_(lVar8,extraout_x1_05,uVar4);
    objcMsg_addSubview_(lVar5,extraout_x1_06,lVar8);
    _objc_setAssociatedObject(lVar5,&DAT_000663b8,lVar8,1);
    objcMsg_addObject_(DAT_00066390,extraout_x1_07,lVar8);
    if (iVar3 == 0) goto LAB_0002426c;
LAB_000240f4:
    dVar18 = (double)_CGRectGetMidX(local_170,uStack_168,local_160,uStack_158);
    dVar19 = (double)_CGRectGetHeight(local_170,uStack_168,local_160,uStack_158);
    dVar19 = dVar19 + 16.0;
    if (dVar19 <= 38.0) {
      dVar19 = 38.0;
    }
    objcMsg_bounds(lVar5);
    dVar20 = (double)_CGRectGetHeight();
    dVar21 = dVar20;
    if ((dVar19 <= dVar20 || dVar20 == 0.0) || dVar20 < dVar19 && dVar20 < 0.0) {
      dVar21 = dVar19;
    }
    dVar20 = dVar20 - dVar21;
    if (dVar20 <= 0.0) {
      dVar20 = 0.0;
    }
    param_3 = local_160;
    dVar19 = (double)_CGRectGetMidY(local_170,uStack_168,local_160,uStack_158);
    dVar19 = dVar19 + dVar21 * -0.5;
    if (dVar19 <= 0.0) {
      dVar19 = 0.0;
    }
    if (dVar20 <= dVar19) {
      dVar19 = dVar20;
    }
  }
  else {
    objcMsg_gestureRecognizers();
    uVar9 = _objc_retainAutoreleasedReturnValue();
    objcMsg_firstObject();
    uVar4 = _objc_retainAutoreleasedReturnValue();
    _objc_release(uVar9);
    if (iVar3 != 0) goto LAB_000240f4;
LAB_0002426c:
    if (DAT_00066380 == 0) {
      objcMsg_bounds(lVar5);
      dVar18 = (double)_CGRectGetMidX();
    }
    else {
      dVar18 = (double)(**(code **)(DAT_00066380 + 0x10))();
    }
    dVar21 = 38.0;
    dVar19 = 2.0;
  }
  objcMsg_frame(lVar8);
  dVar20 = 74.0;
  auVar22 = _CGRectEqualToRect();
  uVar9 = auVar22._8_8_;
  if ((auVar22 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    objcMsg_setFrame_(dVar18 + -37.0,dVar19,0x4052800000000000,dVar21,lVar8);
    uVar9 = extraout_x1_08;
    param_3 = dVar20;
  }
  objcMsg_bringSubviewToFront_(lVar5,uVar9,lVar8);
  uVar9 = extraout_x1_09;
  if (DAT_000661a8 == '\0') {
    uVar15 = 1;
  }
  else {
    if (lVar5 == 0) {
      uVar15 = 0;
    }
    else {
      objcMsg_arrayWithObject_(&_OBJC_CLASS___NSMutableArray,extraout_x1_09,lVar5);
      uVar9 = _objc_retainAutoreleasedReturnValue();
      lVar10 = objcMsg_count();
      if (lVar10 == 0) {
        uVar15 = 0;
      }
      else {
        do {
          objcMsg_lastObject(uVar9);
          uVar11 = _objc_retainAutoreleasedReturnValue();
          objcMsg_removeLastObject(uVar9);
          uVar11 = _objc_retain(uVar11);
          _objc_opt_class();
          _NSStringFromClass();
          auVar22 = _objc_retainAutoreleasedReturnValue();
          uVar12 = auVar22._0_8_;
          auVar22 = objcMsg_isEqualToString_(uVar12,auVar22._8_8_,&cf__UIStatusBarPillView);
          dVar18 = param_3;
          if (((((auVar22 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
               (iVar3 = objcMsg_isEqualToString_(uVar12,auVar22._8_8_,&cf_STUIStatusBarPillView),
               dVar18 = param_3, iVar3 == 0)) ||
              (uVar6 = objcMsg_isHidden(uVar11), param_3 = dVar18, (uVar6 & 1) != 0)) ||
             (dVar21 = (double)objcMsg_alpha(uVar11), param_3 = dVar18, dVar21 < 0.5)) {
            _objc_release(uVar12);
            _objc_release(uVar11);
          }
          else {
            objcMsg_bounds(uVar11);
            objcMsg_convertRect_toView_(uVar11,extraout_x1_10,0);
            param_3 = dVar18;
            _objc_release(uVar12);
            _objc_release(uVar11);
            if (52.0 <= dVar18) {
              _objc_release(uVar11);
              uVar15 = 1;
              goto LAB_00024480;
            }
          }
          objcMsg_subviews(uVar11);
          auVar22 = _objc_retainAutoreleasedReturnValue();
          objcMsg_addObjectsFromArray_(uVar9,auVar22._8_8_,auVar22._0_8_);
          _objc_release(auVar22._0_8_);
          _objc_release(uVar11);
          lVar10 = objcMsg_count(uVar9);
        } while (lVar10 != 0);
        uVar15 = 0;
      }
LAB_00024480:
      _objc_release(uVar9);
      uVar9 = extraout_x1_11;
    }
    uVar15 = uVar15 ^ 1;
  }
  objcMsg_setEnabled_(uVar4,uVar9,uVar15);
  uVar1 = 0;
  if (DAT_000660e0 != '\0') {
    uVar1 = uVar15;
  }
  objcMsg_setUserInteractionEnabled_(lVar8,extraout_x1_12,uVar1);
  lVar10 = _objc_retain(uVar4);
  objcMsg_superview(lVar5);
  lVar13 = _objc_retainAutoreleasedReturnValue();
  if ((lVar10 != 0) && (lVar13 != 0)) {
    uVar4 = _NSSelectorFromString(&cf_actionGestureRecognizer);
    uVar6 = _objc_opt_respondsToSelector(lVar13,uVar4);
    if ((uVar6 & 1) == 0) {
LAB_00024538:
      uStack_128 = 0;
      local_130 = 0;
      uStack_118 = 0;
      uStack_120 = 0;
      lStack_148 = 0;
      local_150 = 0;
      uStack_138 = 0;
      local_140 = (long *)0x0;
      objcMsg_gestureRecognizers(lVar13);
      auVar22 = _objc_retainAutoreleasedReturnValue();
      uVar4 = auVar22._0_8_;
      lVar14 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar22._8_8_,&local_150,auStack_110,0x10);
      if (lVar14 != 0) {
        lVar16 = *local_140;
        do {
          lVar17 = 0;
          do {
            if (*local_140 != lVar16) {
              _objc_enumerationMutation(uVar4);
            }
            uVar11 = *(undefined8 *)(lStack_148 + lVar17 * 8);
            _objc_opt_class(uVar11);
            _NSStringFromClass();
            auVar22 = _objc_retainAutoreleasedReturnValue();
            uVar9 = auVar22._0_8_;
            auVar22 = objcMsg_hasPrefix_(uVar9,auVar22._8_8_,&cf__UIStatusBarAction);
            if (((auVar22 & (undefined  [16])0x1) != (undefined  [16])0x0) ||
               (uVar6 = objcMsg_hasPrefix_(uVar9,auVar22._8_8_,&cf_STUIStatusBarAction), (uVar6 & 1) != 0)
               ) {
              lVar14 = _objc_retain(uVar11);
              _objc_release(uVar9);
              _objc_release(uVar4);
              uVar4 = extraout_x1_14;
              if (lVar14 != 0) goto LAB_00024660;
              goto LAB_0002468c;
            }
            _objc_release(uVar9);
            lVar17 = lVar17 + 1;
          } while (lVar14 != lVar17);
          lVar14 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,extraout_x1_13,&local_150,auStack_110,0x10);
        } while (lVar14 != 0);
      }
      _objc_release(uVar4);
      lVar14 = 0;
    }
    else {
      _objc_msgSend(lVar13,uVar4);
      lVar14 = _objc_retainAutoreleasedReturnValue();
      uVar4 = _objc_opt_class(&_OBJC_CLASS___UIGestureRecognizer);
      auVar22 = _objc_opt_isKindOfClass(lVar14,uVar4);
      uVar4 = auVar22._8_8_;
      if ((auVar22 & (undefined  [16])0x1) == (undefined  [16])0x0) {
        _objc_release(lVar14);
        goto LAB_00024538;
      }
      if (lVar14 == 0) goto LAB_00024538;
LAB_00024660:
      auVar22 = objcMsg_containsObject_(DAT_00066398,uVar4,lVar14);
      if ((auVar22 & (undefined  [16])0x1) == (undefined  [16])0x0) {
        objcMsg_requireGestureRecognizerToFail_(lVar14,auVar22._8_8_,lVar10);
        objcMsg_addObject_(DAT_00066398,extraout_x1_15,lVar14);
      }
    }
LAB_0002468c:
    _objc_release(lVar14);
  }
  _objc_release(lVar13);
  _objc_release(lVar10);
  DAT_000663b0 = lVar7;
  _objc_release(lVar8);
  _objc_release(lVar10);
  _objc_release(lVar7);
LAB_000246c0:
  _objc_release(lVar5);
  _objc_release(lVar5);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_90) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x24714  _DILookupCity ---- */
undefined8
_DILookupCity(undefined8 param_1,double *param_2,double *param_3,cfstringStruct **param_4)

{
  double dVar1;
  int iVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  char *pcVar8;
  size_t sVar9;
  char *pcVar10;
  size_t sVar11;
  cfstringStruct *pcVar12;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar13;
  ulong uVar14;
  double dVar15;
  undefined **ppuVar16;
  char *pcVar17;
  undefined auVar18 [16];
  double local_90;
  double local_88;
  long local_80;
  long local_78;
  
  local_78 = *(long *)PTR____stack_chk_guard_00050260;
  uVar3 = _objc_retain();
  if (param_4 == (cfstringStruct **)0x0) {
    lVar4 = objcMsg_length(uVar3);
    if (lVar4 != 0) goto LAB_0002478c;
  }
  else {
    *param_4 = (cfstringStruct *)0x0;
    lVar4 = objcMsg_length(uVar3);
    if (lVar4 != 0) {
LAB_0002478c:
      uVar13 = objcMsg_mutableCopy(uVar3);
      auVar18 = objcMsg_length();
      objcMsg_replaceOccurrencesOfString_withString_options_range_(uVar13,auVar18._8_8_,&cf_format_s_,&cf__,0,0,auVar18._0_8_);
      objcMsg_whitespaceAndNewlineCharacterSet(&_OBJC_CLASS___NSCharacterSet);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_componentsSeparatedByCharactersInSet_(uVar13,auVar18._8_8_,auVar18._0_8_);
      uVar5 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar18._0_8_);
      objcMsg_componentsJoinedByString_(uVar5,extraout_x1,&cf___);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      objcMsg_lowercaseString();
      uVar7 = _objc_retainAutoreleasedReturnValue();
      _objc_release(uVar6);
      _objc_release(uVar5);
      _objc_release(uVar13);
      auVar18 = objcMsg_length(uVar7);
      if (auVar18._0_8_ == 0) {
LAB_00024b30:
        if (param_4 != (cfstringStruct **)0x0) {
          *param_4 = &cf__g6eU_W_SeQW_Tb;
        }
        uVar13 = 1;
      }
      else {
        iVar2 = objcMsg_containsString_(uVar7,auVar18._8_8_,&cf__);
        if (iVar2 != 0) {
          objcMsg_componentsSeparatedByString_(uVar7,extraout_x1_00,&cf__);
          uVar13 = _objc_retainAutoreleasedReturnValue();
          auVar18 = objcMsg_count();
          if (auVar18._0_8_ == 2) {
            local_90 = 0.0;
            local_88 = 0.0;
            objcMsg_objectAtIndexedSubscript_(uVar13,auVar18._8_8_,0);
            uVar5 = _objc_retainAutoreleasedReturnValue();
            auVar18 = FUN_00024bf4(uVar5,&local_88);
            if ((auVar18 & (undefined  [16])0x1) == (undefined  [16])0x0) {
              _objc_release(uVar5);
            }
            else {
              objcMsg_objectAtIndexedSubscript_(uVar13,auVar18._8_8_,1);
              uVar6 = _objc_retainAutoreleasedReturnValue();
              iVar2 = FUN_00024bf4(uVar6,&local_90);
              _objc_release(uVar6);
              _objc_release(uVar5);
              dVar1 = local_88;
              dVar15 = local_90;
              if (((((iVar2 != 0) && (-90.0 <= local_88)) && (local_88 <= 90.0)) &&
                  ((-180.0 <= local_90 && (local_90 <= 180.0)))) &&
                 ((local_88 != 0.0 || (local_90 != 0.0)))) {
                _objc_release(uVar13);
                if (param_2 != (double *)0x0) {
                  *param_2 = dVar1;
                }
                uVar13 = 0;
                if (param_3 != (double *)0x0) {
                  *param_3 = dVar15;
                }
                goto LAB_00024b44;
              }
            }
          }
          _objc_release(uVar13);
          goto LAB_00024b30;
        }
        _objc_retainAutorelease(uVar7);
        pcVar8 = (char *)objcMsg_UTF8String();
        local_88 = 0.0;
        local_80 = 0;
        if ((pcVar8 == (char *)0x0) || (*pcVar8 == '\0')) goto LAB_00024b30;
        uVar14 = 0;
        dVar15 = 0.0;
        ppuVar16 = &PTR_s__00051348;
        do {
          if ((*ppuVar16 != (char *)0x0) && (iVar2 = _strcmp(*ppuVar16,pcVar8), iVar2 == 0)) {
            (&local_88)[uVar14] = dVar15;
            uVar14 = uVar14 + 1;
          }
          if (0x39a < (ulong)dVar15) break;
          dVar15 = (double)((long)dVar15 + 1);
          ppuVar16 = ppuVar16 + 5;
        } while (uVar14 < 2);
        if (uVar14 == 0) {
          sVar9 = _strlen(pcVar8);
          dVar15 = 0.0;
          do {
            iVar2 = _strcmp((&PTR_s__00051350)[(long)dVar15 * 5],pcVar8);
            if (iVar2 == 0) {
LAB_00024a6c:
              (&local_88)[uVar14] = dVar15;
              uVar14 = uVar14 + 1;
            }
            else if (sVar9 != 0) {
              pcVar17 = (&PTR_s_beijing_00051358)[(long)dVar15 * 5];
              do {
                if (*pcVar17 == '\0') break;
                pcVar10 = _strchr(pcVar17,0x7c);
                if (pcVar10 == (char *)0x0) {
                  sVar11 = _strlen(pcVar17);
                }
                else {
                  sVar11 = (long)pcVar10 - (long)pcVar17;
                }
                if ((sVar11 == sVar9) && (iVar2 = _strncmp(pcVar17,pcVar8,sVar9), iVar2 == 0))
                goto LAB_00024a6c;
                pcVar17 = pcVar10 + 1;
              } while (pcVar10 != (char *)0x0);
            }
          } while (((ulong)dVar15 < 0x39b) && (dVar15 = (double)((long)dVar15 + 1), uVar14 < 2));
        }
        if (uVar14 == 1) {
          if (param_2 != (double *)0x0) {
            *param_2 = (double)*(float *)(&DAT_00051364 + (long)local_88 * 0x28);
          }
          if (param_3 == (double *)0x0) {
            uVar13 = 0;
          }
          else {
            uVar13 = 0;
            *param_3 = (double)*(float *)(&DAT_00051368 + (long)local_88 * 0x28);
          }
        }
        else {
          if (uVar14 == 0) goto LAB_00024b30;
          if (param_4 != (cfstringStruct **)0x0) {
            FUN_00024cec(&PTR_s__00051348 + (long)local_88 * 5);
            uVar13 = _objc_retainAutoreleasedReturnValue();
            FUN_00024cec(&PTR_s__00051348 + local_80 * 5);
            auVar18 = _objc_retainAutoreleasedReturnValue();
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar18._8_8_,&cf_W_TN_U);
            uVar5 = _objc_retainAutoreleasedReturnValue();
            _objc_release(auVar18._0_8_);
            _objc_release(uVar13);
            pcVar12 = (cfstringStruct *)_objc_autorelease(uVar5);
            *param_4 = pcVar12;
          }
          uVar13 = 2;
        }
      }
LAB_00024b44:
      _objc_release(uVar7);
      goto LAB_00024b4c;
    }
    *param_4 = &cf__g6eU_W_SeQW_Tb;
  }
  uVar13 = 1;
LAB_00024b4c:
  _objc_release(uVar3);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_78) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  return uVar13;
}

/* ---- 0x24bf4  FUN_00024bf4 ---- */
undefined8 FUN_00024bf4(undefined8 param_1,double *param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  undefined8 uVar4;
  undefined auVar5 [16];
  double local_38;
  
  uVar2 = _objc_retain();
  auVar5 = objcMsg_length();
  if (auVar5._0_8_ == 0) {
    uVar4 = 0;
  }
  else {
    objcMsg_scannerWithString_(&_OBJC_CLASS___NSScanner,auVar5._8_8_,uVar2);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    uVar3 = auVar5._0_8_;
    objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,auVar5._8_8_,&cf_en_US_POSIX);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setLocale_(uVar3,auVar5._8_8_,auVar5._0_8_);
    _objc_release(auVar5._0_8_);
    local_38 = 0.0;
    iVar1 = objcMsg_scanDouble_(uVar3,extraout_x1,&local_38);
    if ((iVar1 == 0) || (iVar1 = objcMsg_isAtEnd(uVar3), iVar1 == 0)) {
      uVar4 = 0;
    }
    else {
      uVar4 = 0;
      if (ABS(local_38) != INFINITY) {
        *param_2 = local_38;
        uVar4 = 1;
      }
    }
    _objc_release(uVar3);
  }
  _objc_release(uVar2);
  return uVar4;
}

/* ---- 0x24cec  FUN_00024cec ---- */
void FUN_00024cec(undefined8 *param_1,undefined8 param_2)

{
  char *pcVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 extraout_x1;
  char *pcVar4;
  size_t sVar5;
  undefined auVar6 [16];
  
  if (((*(char *)(param_1 + 3) != '\0') && (pcVar4 = (char *)param_1[2], pcVar4 != (char *)0x0)) &&
     (*pcVar4 != '\0')) {
    pcVar1 = _strchr(pcVar4,0x7c);
    if (pcVar1 == (char *)0x0) {
      sVar5 = _strlen(pcVar4);
    }
    else {
      sVar5 = (long)pcVar1 - (long)pcVar4;
    }
    auVar6 = _objc_alloc(&_OBJC_CLASS___NSString);
    uVar2 = objcMsg_initWithBytes_length_encoding_(auVar6._0_8_,auVar6._8_8_,param_1[2],sVar5,4);
    lVar3 = objcMsg_length();
    if (lVar3 != 0) goto LAB_00024d84;
    _objc_release(uVar2);
    param_2 = extraout_x1;
  }
  objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString,param_2,*param_1);
  uVar2 = _objc_retainAutoreleasedReturnValue();
LAB_00024d84:
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0x24e9c  FUN_00024e9c ---- */
void FUN_00024e9c(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  
  uVar2 = _objc_alloc_init(&objc::class_t::DIHolidayProvider);
  uVar1 = DAT_000663c0;
  DAT_000663c0 = uVar2;
  _objc_release(uVar1);
  return;
}

/* ---- 0x250a8  FUN_000250a8 ---- */
void FUN_000250a8(long param_1)

{
  undefined auVar1 [16];
  
  auVar1 = _objc_loadWeakRetained(param_1 + 0x20);
  objcMsg_refreshIfNeededWithReason_(auVar1._0_8_,auVar1._8_8_,&cf__TR);
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x2564c  FUN_0002564c ---- */
undefined8 FUN_0002564c(void)

{
  undefined8 uVar1;
  long lVar2;
  
  uVar1 = _objc_retain();
  _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
  lVar2 = _CFPreferencesCopyAppValue(uVar1,&cf_com_zhuifeng_dateinfo);
  _objc_release(uVar1);
  uVar1 = _objc_retainAutoreleaseReturnValue(lVar2);
  if (lVar2 != 0) {
    _objc_release(uVar1);
  }
  return uVar1;
}

/* ---- 0x256b0  FUN_000256b0 ---- */
void FUN_000256b0(void)

{
  undefined auVar1 [16];
  
  if (DAT_000663d8 != -1) {
    _dispatch_once(&DAT_000663d8,&PTR___NSConcreteGlobalBlock_0005a580);
  }
  objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
  auVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTimeZone_(DAT_000663d0,auVar1._8_8_,auVar1._0_8_);
  _objc_release(auVar1._0_8_);
  _objc_retainAutoreleaseReturnValue(DAT_000663d0);
  return;
}

/* ---- 0x25d1c  FUN_00025d1c ---- */
void FUN_00025d1c(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  long lVar7;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  long lVar8;
  undefined8 uVar9;
  long lVar10;
  undefined auVar11 [16];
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
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_retain();
  auVar11 = objcMsg_count();
  objcMsg_dictionaryWithCapacity_(&_OBJC_CLASS___NSMutableDictionary,auVar11._8_8_,auVar11._0_8_);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  lStack_128 = 0;
  local_130 = 0;
  uStack_118 = 0;
  local_120 = (long *)0x0;
  uStack_108 = 0;
  local_110 = 0;
  uStack_f8 = 0;
  uStack_100 = 0;
  auVar11 = _objc_retain(uVar1);
  uVar1 = auVar11._0_8_;
  lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar11._8_8_,&local_130,auStack_f0,0x10);
  if (lVar3 != 0) {
    lVar10 = *local_120;
    do {
      lVar8 = 0;
      do {
        if (*local_120 != lVar10) {
          _objc_enumerationMutation(uVar1);
        }
        uVar9 = *(undefined8 *)(lStack_128 + lVar8 * 8);
        objcMsg_name(uVar9);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        objcMsg_start(uVar9);
        uVar5 = _objc_retainAutoreleasedReturnValue();
        objcMsg_timeIntervalSince1970();
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1,&cf______0f);
        uVar6 = _objc_retainAutoreleasedReturnValue();
        _objc_release(uVar5);
        _objc_release(uVar4);
        objcMsg_objectForKeyedSubscript_(uVar2,extraout_x1_00,uVar6);
        lVar7 = _objc_retainAutoreleasedReturnValue();
        _objc_release();
        if (lVar7 == 0) {
          objcMsg_setObject_forKeyedSubscript_(uVar2,extraout_x1_01,uVar9,uVar6);
        }
        _objc_release(uVar6);
        lVar8 = lVar8 + 1;
      } while (lVar3 != lVar8);
      lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_02,&local_130,auStack_f0,0x10);
    } while (lVar3 != 0);
  }
  _objc_release(uVar1);
  objcMsg_allValues(uVar2);
  auVar11 = _objc_retainAutoreleasedReturnValue();
  objcMsg_sortedArrayUsingComparator_(auVar11._0_8_,auVar11._8_8_,&PTR___NSConcreteGlobalBlock_0005a5c0);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar11._0_8_);
  _objc_release(uVar2);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    _objc_autoreleaseReturnValue(uVar4);
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x265d0  FUN_000265d0 ---- */
void FUN_000265d0(undefined8 param_1,undefined8 param_2)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  long lVar10;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  cfstringStruct *pcVar11;
  long lVar12;
  long lVar13;
  undefined8 uVar14;
  undefined auVar15 [16];
  undefined8 local_138;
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
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  lVar1 = _objc_retain();
  uVar2 = _objc_retain(param_2);
  if (lVar1 == 0) {
    local_138 = 0;
  }
  else {
    FUN_000256b0();
    auVar15 = _objc_retainAutoreleasedReturnValue();
    uVar3 = auVar15._0_8_;
    objcMsg_startOfDayForDate_(uVar3,auVar15._8_8_,uVar2);
    auVar15 = _objc_retainAutoreleasedReturnValue();
    uVar4 = auVar15._0_8_;
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar15._8_8_,4);
    local_138 = _objc_retainAutoreleasedReturnValue();
    lStack_128 = 0;
    local_130 = 0;
    uStack_118 = 0;
    local_120 = (long *)0x0;
    uStack_108 = 0;
    local_110 = 0;
    uStack_f8 = 0;
    uStack_100 = 0;
    auVar15 = _objc_retain(lVar1);
    uVar5 = auVar15._0_8_;
    lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar5,auVar15._8_8_,&local_130,auStack_f0,0x10);
    if (lVar6 != 0) {
      lVar13 = *local_120;
      do {
        lVar12 = 0;
        do {
          if (*local_120 != lVar13) {
            _objc_enumerationMutation(uVar5);
          }
          uVar14 = *(undefined8 *)(lStack_128 + lVar12 * 8);
          objcMsg_start(uVar14);
          auVar15 = _objc_retainAutoreleasedReturnValue();
          objcMsg_startOfDayForDate_(uVar3,auVar15._8_8_,auVar15._0_8_);
          uVar7 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar15._0_8_);
          objcMsg_end(uVar14);
          auVar15 = _objc_retainAutoreleasedReturnValue();
          objcMsg_startOfDayForDate_(uVar3,auVar15._8_8_,auVar15._0_8_);
          uVar8 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar15._0_8_);
          auVar15 = objcMsg_compare_(uVar8,extraout_x1,uVar4);
          if (auVar15._0_8_ != -1) {
            objcMsg_components_fromDate_toDate_options_(uVar3,auVar15._8_8_,0x10,uVar4,uVar7,0);
            uVar9 = _objc_retainAutoreleasedReturnValue();
            lVar10 = objcMsg_day();
            _objc_release(uVar9);
            auVar15 = objcMsg_isEqualToDate_(uVar7,extraout_x1_00,uVar4);
            pcVar11 = &cf_N_Y;
            if ((((auVar15 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
                (pcVar11 = &cf_f_Y, lVar10 != 1)) && (pcVar11 = &cf_GPg_N, 1 < lVar10)) {
              objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,&cf__);
              pcVar11 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
            }
            uVar9 = _objc_alloc_init(&objc::class_t::DIHolidayCountdown);
            objcMsg_name(uVar14);
            auVar15 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setName_(uVar9,auVar15._8_8_,auVar15._0_8_);
            _objc_release(auVar15._0_8_);
            objcMsg_setDetail_(uVar9,extraout_x1_01,pcVar11);
            objcMsg_addObject_(local_138,extraout_x1_02,uVar9);
            lVar10 = objcMsg_count(local_138);
            _objc_release(uVar9);
            _objc_release(pcVar11);
            if (lVar10 == 4) {
              _objc_release(uVar8);
              _objc_release(uVar7);
              goto LAB_00026898;
            }
          }
          _objc_release(uVar8);
          _objc_release(uVar7);
          lVar12 = lVar12 + 1;
        } while (lVar6 != lVar12);
        lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar5,extraout_x1_03,&local_130,auStack_f0,0x10);
      } while (lVar6 != 0);
    }
LAB_00026898:
    _objc_release(uVar5);
    _objc_release(uVar4);
    _objc_release(uVar3);
  }
  _objc_release(uVar2);
  _objc_release(lVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_70) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  _objc_autoreleaseReturnValue(local_138);
  return;
}

/* ---- 0x26b28  FUN_00026b28 ---- */
void FUN_00026b28(long param_1)

{
  undefined auVar1 [16];
  
  auVar1 = _objc_loadWeakRetained(param_1 + 0x20);
  objcMsg_setLockedOrBlanked_(auVar1._0_8_,auVar1._8_8_,*(undefined *)(param_1 + 0x28));
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x26ed4  FUN_00026ed4 ---- */
void FUN_00026ed4(long param_1)

{
  undefined auVar1 [16];
  
  auVar1 = _objc_loadWeakRetained(param_1 + 0x28);
  objcMsg_refreshIfNeededWithReason_(auVar1._0_8_,auVar1._8_8_,*(undefined8 *)(param_1 + 0x20));
  _objc_release(auVar1._0_8_);
  return;
}

/* ---- 0x26f08  FUN_00026f08 ---- */
uint FUN_00026f08(void)

{
  int iVar1;
  long lVar2;
  uint uVar3;
  uint local_3c;
  undefined8 local_38;
  undefined8 uStack_30;
  long local_28;
  
  local_28 = *(long *)PTR____stack_chk_guard_00050260;
  uStack_30 = 0;
  local_38 = 0x210;
  lVar2 = _SCNetworkReachabilityCreateWithAddress
                    (*(undefined8 *)PTR__kCFAllocatorDefault_00050398,&local_38);
  if (lVar2 == 0) {
    uVar3 = 1;
  }
  else {
    local_3c = 0;
    iVar1 = _SCNetworkReachabilityGetFlags(lVar2,&local_3c);
    uVar3 = 0;
    if (iVar1 != 0) {
      uVar3 = local_3c >> 1 & 1;
    }
    uVar3 = ((uint)((local_3c & 4) == 0) | uVar3 ^ 0xffffffff | local_3c >> 5) & uVar3;
    _CFRelease(lVar2);
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_28) {
    return uVar3;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x2752c  FUN_0002752c ---- */
void FUN_0002752c(long param_1,undefined8 param_2,undefined8 param_3,undefined8 param_4)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  ulong uVar6;
  long lVar7;
  long lVar8;
  undefined8 uVar9;
  long lVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  undefined8 uVar13;
  undefined8 uVar14;
  undefined8 uVar15;
  undefined8 uVar16;
  ulong uVar17;
  long lVar18;
  long lVar19;
  undefined8 uVar20;
  undefined8 uVar21;
  long lVar22;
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
  undefined *puVar23;
  long lVar24;
  undefined8 uVar25;
  long lVar26;
  undefined8 uVar27;
  undefined8 uVar28;
  undefined auVar29 [16];
  undefined auVar30 [16];
  undefined8 local_1b0;
  undefined8 local_1a8;
  undefined *local_1a0;
  undefined8 local_198;
  code *local_190;
  undefined *puStack_188;
  undefined8 local_180;
  undefined8 local_178;
  undefined *local_170;
  long local_168;
  undefined8 local_160;
  undefined auStack_158 [8];
  undefined8 local_150;
  undefined8 local_148;
  long local_140;
  undefined local_138;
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
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  uVar2 = _objc_retain(param_2);
  uVar3 = _objc_retain(param_3);
  lVar4 = _objc_retain(param_4);
  uVar5 = _objc_opt_class(&_OBJC_CLASS___NSHTTPURLResponse);
  uVar6 = _objc_opt_isKindOfClass(uVar3,uVar5);
  if ((uVar6 & 1) == 0) {
    lVar7 = 0;
  }
  else {
    lVar7 = objcMsg_statusCode(uVar3);
  }
  FUN_00027e04(uVar3);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  puVar23 = (undefined *)0x0;
  if (((lVar4 == 0) && (199 < lVar7)) && (lVar7 < 300)) {
    lVar8 = objcMsg_length(uVar2);
    if (lVar8 == 0) {
      puVar23 = (undefined *)0x0;
    }
    else {
      lVar24 = *(long *)(param_1 + 0x38);
      uVar9 = _objc_retain(uVar2);
      lVar8 = objcMsg_length();
      puVar23 = PTR____NSArray0__struct_00050248;
      if (lVar8 != 0) {
        auVar29 = _objc_alloc(&_OBJC_CLASS___NSString);
        lVar8 = objcMsg_initWithData_encoding_(auVar29._0_8_,auVar29._8_8_,uVar9,4);
        if (lVar8 == 0) {
          auVar29 = _objc_alloc(&_OBJC_CLASS___NSString);
          lVar8 = objcMsg_initWithData_encoding_(auVar29._0_8_,auVar29._8_8_,uVar9,5);
        }
        lVar10 = objcMsg_length();
        puVar23 = PTR____NSArray0__struct_00050248;
        if (lVar10 != 0) {
          uVar11 = objcMsg_mutableCopy(lVar8);
          auVar29 = objcMsg_length();
          objcMsg_replaceOccurrencesOfString_withString_options_range_(uVar11,auVar29._8_8_,&cf_format_s_,&cf___,0,0,auVar29._0_8_);
          auVar29 = objcMsg_length(uVar11);
          objcMsg_replaceOccurrencesOfString_withString_options_range_(uVar11,auVar29._8_8_,&cf_format_s_,&cf___,0,0,auVar29._0_8_);
          auVar29 = objcMsg_length(uVar11);
          objcMsg_replaceOccurrencesOfString_withString_options_range_(uVar11,auVar29._8_8_,&cf_format_s_,&cf_newline_s_,0,0,auVar29._0_8_);
          auVar29 = objcMsg_length(uVar11);
          objcMsg_replaceOccurrencesOfString_withString_options_range_(uVar11,auVar29._8_8_,&cf_format_s_,&cf___,0,0,auVar29._0_8_);
          auVar29 = objcMsg_length(uVar11);
          objcMsg_replaceOccurrencesOfString_withString_options_range_(uVar11,auVar29._8_8_,&cf_format_s_,&cf___,0,0,auVar29._0_8_);
          FUN_000256b0();
          uVar12 = _objc_retainAutoreleasedReturnValue();
          objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
          uVar13 = _objc_retainAutoreleasedReturnValue();
          objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
          auVar29 = _objc_retainAutoreleasedReturnValue();
          uVar14 = auVar29._0_8_;
          objcMsg_componentsSeparatedByString_(uVar11,auVar29._8_8_,&cf_BEGIN_VEVENT);
          uVar15 = _objc_retainAutoreleasedReturnValue();
          auVar29 = objcMsg_count();
          uVar21 = auVar29._8_8_;
          if (1 < auVar29._0_8_) {
            uVar6 = 1;
            do {
              objcMsg_objectAtIndexedSubscript_(uVar15,uVar21,uVar6);
              auVar29 = _objc_retainAutoreleasedReturnValue();
              uVar27 = auVar29._0_8_;
              auVar29 = objcMsg_rangeOfString_(uVar27,auVar29._8_8_,&cf_END_VEVENT);
              uVar21 = auVar29._8_8_;
              uVar16 = uVar27;
              if (auVar29._0_8_ != 0x7fffffffffffffff) {
                objcMsg_substringToIndex_(uVar27,uVar21,auVar29._0_8_);
                uVar16 = _objc_retainAutoreleasedReturnValue();
                _objc_release(uVar27);
                uVar21 = extraout_x1;
              }
              uStack_108 = 0;
              local_110 = 0;
              uStack_f8 = 0;
              uStack_100 = 0;
              lStack_128 = 0;
              local_130 = 0;
              uStack_118 = 0;
              local_120 = (long *)0x0;
              objcMsg_componentsSeparatedByString_(uVar16,uVar21,&cf_newline_s_);
              auVar29 = _objc_retainAutoreleasedReturnValue();
              uVar21 = auVar29._0_8_;
              auVar29 = objcMsg_countByEnumeratingWithState_objects_count_(uVar21,auVar29._8_8_,&local_130,auStack_f0,0x10);
              if (auVar29._0_8_ == 0) {
                local_1b0 = 0;
                local_1a8 = 0;
                uVar27 = 0;
                uVar28 = 0;
              }
              else {
                local_1b0 = 0;
                local_1a8 = 0;
                uVar27 = 0;
                uVar28 = 0;
                lVar10 = *local_120;
                do {
                  uVar20 = auVar29._8_8_;
                  lVar26 = 0;
                  do {
                    if (*local_120 != lVar10) {
                      _objc_enumerationMutation(uVar21);
                      uVar20 = extraout_x1_00;
                    }
                    uVar25 = *(undefined8 *)(lStack_128 + lVar26 * 8);
                    auVar30 = objcMsg_hasPrefix_(uVar25,uVar20,&cf_DTSTART_);
                    if (((auVar30 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
                       (iVar1 = objcMsg_hasPrefix_(uVar25,auVar30._8_8_,&cf_DTSTART_), iVar1 == 0)) {
                      auVar30 = objcMsg_hasPrefix_(uVar25,extraout_x1_01,&cf_DTEND_);
                      if (((auVar30 & (undefined  [16])0x1) != (undefined  [16])0x0) ||
                         (iVar1 = objcMsg_hasPrefix_(uVar25,auVar30._8_8_,&cf_DTEND_), iVar1 != 0)) {
                        FUN_0002a304(uVar25);
                        uVar25 = _objc_retainAutoreleasedReturnValue();
                        uVar20 = uVar27;
                        uVar27 = uVar25;
                        goto LAB_000278d0;
                      }
                      auVar30 = objcMsg_hasPrefix_(uVar25,extraout_x1_03,&cf_SUMMARY_);
                      if (((auVar30 & (undefined  [16])0x1) != (undefined  [16])0x0) ||
                         (iVar1 = objcMsg_hasPrefix_(uVar25,auVar30._8_8_,&cf_SUMMARY_), iVar1 != 0)) {
                        FUN_0002a304(uVar25);
                        uVar25 = _objc_retainAutoreleasedReturnValue();
                        uVar20 = local_1a8;
                        local_1a8 = uVar25;
                        goto LAB_000278d0;
                      }
                      iVar1 = objcMsg_hasPrefix_(uVar25,extraout_x1_04,&cf_X_APPLE_SPECIAL_DAY_);
                      uVar20 = extraout_x1_05;
                      if (iVar1 != 0) {
                        FUN_0002a304(uVar25);
                        uVar25 = _objc_retainAutoreleasedReturnValue();
                        uVar20 = local_1b0;
                        local_1b0 = uVar25;
                        goto LAB_000278d0;
                      }
                    }
                    else {
                      FUN_0002a304(uVar25);
                      uVar25 = _objc_retainAutoreleasedReturnValue();
                      uVar20 = uVar28;
                      uVar28 = uVar25;
LAB_000278d0:
                      _objc_release(uVar20);
                      uVar20 = extraout_x1_02;
                    }
                    lVar26 = lVar26 + 1;
                  } while (auVar29._0_8_ != lVar26);
                  auVar29 = objcMsg_countByEnumeratingWithState_objects_count_(uVar21,uVar20,&local_130,auStack_f0,0x10);
                } while (auVar29._0_8_ != 0);
              }
              _objc_release(uVar21);
              lVar10 = objcMsg_length(local_1a8);
              if (lVar10 != 0) {
                auVar29 = objcMsg_length(uVar28);
                if (7 < auVar29._0_8_) {
                  auVar29 = objcMsg_isEqualToString_(local_1b0,auVar29._8_8_,&cf_ALTERNATE_WORKDAY);
                  if ((auVar29 & (undefined  [16])0x1) == (undefined  [16])0x0) {
                    auVar29 = objcMsg_containsString_(local_1a8,auVar29._8_8_,&cf_s);
                    if ((((auVar29 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
                        (uVar17 = objcMsg_containsString_(local_1a8,auVar29._8_8_,&cf___Oe), (uVar17 & 1) == 0)
                        ) && (lVar10 = FUN_0002a368(local_1a8), -1 < lVar10)) {
                      FUN_0002a47c(uVar28);
                      lVar26 = _objc_retainAutoreleasedReturnValue();
                      if (lVar26 != 0) {
                        uVar25 = _objc_retain();
                        auVar29 = objcMsg_length(uVar27);
                        uVar21 = auVar29._8_8_;
                        uVar20 = uVar25;
                        if (7 < auVar29._0_8_) {
                          FUN_0002a47c(uVar27);
                          auVar29 = _objc_retainAutoreleasedReturnValue();
                          lVar22 = auVar29._0_8_;
                          if (lVar22 != 0) {
                            objcMsg_dateByAddingUnit_value_toDate_options_(uVar12,auVar29._8_8_,0x10,0xffffffffffffffff,lVar22,0);
                            lVar18 = _objc_retainAutoreleasedReturnValue();
                            if ((lVar18 != 0) && (lVar19 = objcMsg_compare_(), lVar19 != -1)) {
                              uVar20 = _objc_retain(lVar18);
                              _objc_release(uVar25);
                            }
                            _objc_release(lVar18);
                          }
                          _objc_release(lVar22);
                          uVar21 = extraout_x1_06;
                        }
                        objcMsg_components_fromDate_(uVar12,uVar21,4,uVar20);
                        uVar21 = _objc_retainAutoreleasedReturnValue();
                        lVar22 = objcMsg_year();
                        _objc_release(uVar21);
                        if (lVar24 <= lVar22) {
                          objcMsg_components_fromDate_(uVar12,extraout_x1_07,4,uVar25);
                          uVar21 = _objc_retainAutoreleasedReturnValue();
                          lVar22 = objcMsg_year();
                          _objc_release(uVar21);
                          auVar29 = objcMsg_isEqualToString_(local_1b0,extraout_x1_08,&cf_WORK_HOLIDAY);
                          uVar21 = uVar13;
                          if ((auVar29 & (undefined  [16])0x1) == (undefined  [16])0x0) {
                            auVar29 = objcMsg_containsString_(local_1a8,auVar29._8_8_,&cf_O);
                            if (((auVar29 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
                               (iVar1 = objcMsg_containsString_(local_1a8,auVar29._8_8_,&cf__), iVar1 == 0)) {
                              uVar21 = uVar14;
                            }
                          }
                          FUN_0002a568(uVar21,lVar10 + lVar22 * 10,lVar10,uVar25,uVar20);
                        }
                        _objc_release(uVar20);
                      }
                      _objc_release(lVar26);
                    }
                  }
                }
              }
              _objc_release(local_1b0);
              _objc_release(local_1a8);
              _objc_release(uVar27);
              _objc_release(uVar28);
              _objc_release(uVar16);
              uVar6 = uVar6 + 1;
              auVar29 = objcMsg_count(uVar15);
              uVar21 = auVar29._8_8_;
            } while (uVar6 < auVar29._0_8_);
          }
          lVar24 = objcMsg_count(uVar13);
          uVar21 = uVar14;
          if (lVar24 != 0) {
            uVar21 = uVar13;
          }
          FUN_0002a738(uVar21);
          puVar23 = (undefined *)_objc_retainAutoreleasedReturnValue();
          _objc_release(uVar15);
          _objc_release(uVar14);
          _objc_release(uVar13);
          _objc_release(uVar12);
          _objc_release(uVar11);
        }
        _objc_release(lVar8);
      }
      _objc_release(uVar9);
    }
  }
  local_1a0 = PTR___NSConcreteStackBlock_00050238;
  local_198 = 0xc2000000;
  local_190 = FUN_00027f08;
  puStack_188 = &DAT_0005a460;
  _objc_copyWeak(auStack_158,param_1 + 0x30);
  local_150 = *(undefined8 *)(param_1 + 0x40);
  local_138 = lVar4 == 0 && lVar7 == 0x130;
  local_180 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  local_148 = *(undefined8 *)(param_1 + 0x48);
  local_178 = uVar5;
  local_170 = puVar23;
  local_168 = lVar4;
  local_140 = lVar7;
  local_160 = _objc_retain(*(undefined8 *)(param_1 + 0x28));
  uVar9 = _objc_retain(lVar4);
  uVar11 = _objc_retain(puVar23);
  uVar5 = _objc_retain(uVar5);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_1a0);
  _objc_release(local_160);
  _objc_release(local_168);
  _objc_release(local_170);
  _objc_release(local_178);
  _objc_release(local_180);
  _objc_release(uVar9);
  _objc_release(uVar11);
  _objc_release(uVar5);
  _objc_destroyWeak(auStack_158);
  _objc_release(uVar3);
  _objc_release(uVar2);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x27e04  FUN_00027e04 ---- */
void FUN_00027e04(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined auVar7 [16];
  
  uVar1 = _objc_retain();
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSHTTPURLResponse);
  uVar3 = _objc_opt_isKindOfClass(uVar1,uVar2);
  if ((uVar3 & 1) == 0) {
    uVar2 = 0;
  }
  else {
    objcMsg_allHeaderFields(uVar1);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    uVar4 = auVar7._0_8_;
    objcMsg_objectForKeyedSubscript_(uVar4,auVar7._8_8_,&cf_ETag);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    lVar6 = auVar7._0_8_;
    if (lVar6 == 0) {
      objcMsg_objectForKeyedSubscript_(uVar4,auVar7._8_8_,&cf_etag);
      uVar5 = _objc_retainAutoreleasedReturnValue();
    }
    else {
      uVar5 = _objc_retain(lVar6);
    }
    _objc_release(lVar6);
    uVar2 = _objc_opt_class(&_OBJC_CLASS___NSString);
    uVar3 = _objc_opt_isKindOfClass(uVar5,uVar2);
    if ((uVar3 & 1) == 0) {
      uVar2 = 0;
    }
    else {
      lVar6 = objcMsg_length(uVar5);
      uVar2 = 0;
      if (lVar6 != 0) {
        uVar2 = uVar5;
      }
    }
    uVar2 = _objc_retain(uVar2);
    _objc_release(uVar5);
    _objc_release(uVar4);
  }
  _objc_release(uVar1);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0x27f08  FUN_00027f08 ---- */
void FUN_00027f08(long param_1)

{
  long lVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  long lVar4;
  undefined8 uVar5;
  undefined auVar6 [16];
  
  lVar1 = _objc_loadWeakRetained(param_1 + 0x48);
  if ((lVar1 != 0) &&
     (lVar4 = *(long *)(param_1 + 0x50), lVar2 = objcMsg_generation(lVar1), lVar4 == lVar2)) {
    if ((*(char *)(param_1 + 0x68) == '\0') ||
       (lVar2 = objcMsg_count(*(undefined8 *)(param_1 + 0x20)), lVar2 == 0)) {
      lVar2 = objcMsg_count(*(undefined8 *)(param_1 + 0x30));
      if (lVar2 == 0) {
        _CFAbsoluteTimeGetCurrent();
        if (*(long *)(param_1 + 0x38) == 0) {
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_00,&cf_H);
          auVar6 = _objc_retainAutoreleasedReturnValue();
        }
        else {
          objcMsg_localizedDescription();
          auVar6 = _objc_retainAutoreleasedReturnValue();
        }
        uVar5 = auVar6._0_8_;
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar6._8_8_,&cf_GPeA);
        uVar3 = _objc_retainAutoreleasedReturnValue();
        _DIWeatherLog();
        _objc_release(uVar3);
        objcMsg_beginFallbackJSONFetchForYears_generation_startedAt_(*(undefined8 *)(param_1 + 0x58),lVar1,extraout_x1_01,
                     *(undefined8 *)(param_1 + 0x40),*(undefined8 *)(param_1 + 0x50));
      }
      else {
        lVar2 = objcMsg_length(*(undefined8 *)(param_1 + 0x28));
        if (lVar2 != 0) {
          uVar5 = *(undefined8 *)(param_1 + 0x28);
          objcMsg_mutableETags(lVar1);
          auVar6 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setObject_forKeyedSubscript_(auVar6._0_8_,auVar6._8_8_,uVar5,&cf_ics);
          _objc_release(auVar6._0_8_);
        }
        FUN_00025d1c(*(undefined8 *)(param_1 + 0x30));
        auVar6 = _objc_retainAutoreleasedReturnValue();
        uVar5 = auVar6._0_8_;
        objcMsg_completeSuccessWithPeriods_sourceName_startedAt_generation_(*(undefined8 *)(param_1 + 0x58),lVar1,auVar6._8_8_,uVar5,&cf_AppleICS,
                     *(undefined8 *)(param_1 + 0x50));
      }
      _objc_release(uVar5);
    }
    else {
      auVar6 = objcMsg_length(*(undefined8 *)(param_1 + 0x28));
      uVar5 = auVar6._8_8_;
      if (auVar6._0_8_ != 0) {
        uVar5 = *(undefined8 *)(param_1 + 0x28);
        objcMsg_mutableETags(lVar1);
        auVar6 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setObject_forKeyedSubscript_(auVar6._0_8_,auVar6._8_8_,uVar5,&cf_ics);
        _objc_release(auVar6._0_8_);
        uVar5 = extraout_x1;
      }
      objcMsg_completeSuccessWithPeriods_sourceName_startedAt_generation_(*(undefined8 *)(param_1 + 0x58),lVar1,uVar5,*(undefined8 *)(param_1 + 0x20),
                   &cf_AppleICS_304_,*(undefined8 *)(param_1 + 0x50));
    }
  }
  _objc_release(lVar1);
  return;
}

/* ---- 0x280f4  FUN_000280f4 ---- */
void FUN_000280f4(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  _objc_retain(*(undefined8 *)(param_2 + 0x30));
  _objc_retain(*(undefined8 *)(param_2 + 0x38));
  _objc_retain(*(undefined8 *)(param_2 + 0x40));
  _objc_copyWeak(param_1 + 0x48,param_2 + 0x48);
  return;
}

/* ---- 0x28144  FUN_00028144 ---- */
void FUN_00028144(long param_1)

{
  _objc_destroyWeak(param_1 + 0x48);
  _objc_release(*(undefined8 *)(param_1 + 0x40));
  _objc_release(*(undefined8 *)(param_1 + 0x38));
  _objc_release(*(undefined8 *)(param_1 + 0x30));
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x28460  FUN_00028460 ---- */
void FUN_00028460(long param_1,undefined8 param_2,ulong param_3,int param_4,undefined8 param_5,
                 undefined8 param_6,undefined8 param_7)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  long lVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  long lVar8;
  long lVar9;
  undefined8 uVar10;
  long lVar11;
  cfstringStruct *pcVar12;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  long lVar13;
  undefined8 uVar14;
  long lVar15;
  undefined8 uVar16;
  long lVar17;
  undefined auVar18 [16];
  undefined8 local_160;
  long lStack_158;
  long *local_150;
  undefined8 uStack_148;
  undefined8 local_140;
  undefined8 uStack_138;
  undefined8 uStack_130;
  undefined8 uStack_128;
  undefined *local_120;
  undefined8 local_118;
  code *local_110;
  undefined *puStack_108;
  undefined8 local_100;
  long lStack_f8;
  undefined auStack_f0 [128];
  long local_70;
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  lVar1 = _objc_retain(param_2);
  uVar2 = _objc_retain(param_5);
  uVar3 = _objc_retain(param_6);
  uVar4 = _objc_retain(param_7);
  lVar5 = _objc_loadWeakRetained(param_1 + 0x48);
  if ((lVar5 != 0) &&
     (lVar13 = *(long *)(param_1 + 0x50), auVar18 = objcMsg_generation(lVar5), uVar6 = auVar18._8_8_,
     lVar13 == auVar18._0_8_)) {
    if (param_4 != 0) {
      *(undefined *)(*(long *)(*(long *)(param_1 + 0x38) + 8) + 0x18) = 1;
      auVar18 = objcMsg_length(uVar2);
      uVar6 = auVar18._8_8_;
      if (auVar18._0_8_ != 0) {
        objcMsg_addObject_(*(undefined8 *)(param_1 + 0x20),uVar6,uVar2);
        uVar6 = extraout_x1;
      }
      if ((lVar1 != 0) && ((param_3 & 1) == 0)) {
        objcMsg_setObject_forKeyedSubscript_(*(undefined8 *)(param_1 + 0x28),uVar6,lVar1,*(undefined8 *)(param_1 + 0x30));
      }
      auVar18 = objcMsg_length(uVar3);
      uVar6 = auVar18._8_8_;
      if ((auVar18._0_8_ != 0) &&
         (auVar18 = objcMsg_length(uVar4), uVar6 = auVar18._8_8_, auVar18._0_8_ != 0)) {
        objcMsg_mutableETags(lVar5);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setObject_forKeyedSubscript_(auVar18._0_8_,auVar18._8_8_,uVar4,uVar3);
        _objc_release(auVar18._0_8_);
        uVar6 = extraout_x1_00;
      }
    }
    lVar13 = *(long *)(*(long *)(param_1 + 0x40) + 8);
    *(long *)(lVar13 + 0x18) = *(long *)(lVar13 + 0x18) + -1;
    if (*(long *)(*(long *)(*(long *)(param_1 + 0x40) + 8) + 0x18) == 0) {
      if (*(char *)(*(long *)(*(long *)(param_1 + 0x38) + 8) + 0x18) == '\0') {
        objcMsg_completeFailureWithGeneration_(lVar5,uVar6,*(undefined8 *)(param_1 + 0x50));
      }
      else {
        objcMsg_array(&_OBJC_CLASS___NSMutableArray);
        uVar6 = _objc_retainAutoreleasedReturnValue();
        objcMsg_periods(lVar5);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        lVar13 = auVar18._0_8_;
        if (lVar13 != 0) {
          objcMsg_addObjectsFromArray_(uVar6,auVar18._8_8_,lVar13);
        }
        uVar16 = *(undefined8 *)(param_1 + 0x28);
        local_120 = PTR___NSConcreteStackBlock_00050238;
        local_118 = 0xc2000000;
        local_110 = FUN_00028900;
        puStack_108 = &DAT_0005a4c0;
        auVar18 = _objc_retain(uVar6);
        uVar6 = auVar18._0_8_;
        local_100 = uVar6;
        lStack_f8 = lVar5;
        objcMsg_enumerateKeysAndObjectsUsingBlock_(uVar16,auVar18._8_8_,&local_120);
        FUN_000256b0();
        uVar16 = _objc_retainAutoreleasedReturnValue();
        objcMsg_date(&_OBJC_CLASS___NSDate);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_components_fromDate_(uVar16,auVar18._8_8_,4,auVar18._0_8_);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        lVar8 = objcMsg_year();
        _objc_release(uVar7);
        _objc_release(auVar18._0_8_);
        _objc_release(uVar16);
        auVar18 = objcMsg_count(uVar6);
        objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar18._8_8_,auVar18._0_8_);
        uVar16 = _objc_retainAutoreleasedReturnValue();
        lStack_158 = 0;
        local_160 = 0;
        uStack_148 = 0;
        local_150 = (long *)0x0;
        uStack_138 = 0;
        local_140 = 0;
        uStack_128 = 0;
        uStack_130 = 0;
        auVar18 = _objc_retain(uVar6);
        uVar6 = auVar18._0_8_;
        lVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar6,auVar18._8_8_,&local_160,auStack_f0,0x10);
        if (lVar9 != 0) {
          lVar15 = *local_150;
          do {
            lVar17 = 0;
            do {
              if (*local_150 != lVar15) {
                _objc_enumerationMutation(uVar6);
              }
              uVar14 = *(undefined8 *)(lStack_158 + lVar17 * 8);
              FUN_000256b0();
              uVar7 = _objc_retainAutoreleasedReturnValue();
              objcMsg_end(uVar14);
              auVar18 = _objc_retainAutoreleasedReturnValue();
              objcMsg_components_fromDate_(uVar7,auVar18._8_8_,4,auVar18._0_8_);
              uVar10 = _objc_retainAutoreleasedReturnValue();
              lVar11 = objcMsg_year();
              _objc_release(uVar10);
              _objc_release(auVar18._0_8_);
              _objc_release(uVar7);
              uVar7 = extraout_x1_01;
              if (lVar8 <= lVar11) {
                objcMsg_addObject_(uVar16,extraout_x1_01,uVar14);
                uVar7 = extraout_x1_02;
              }
              lVar17 = lVar17 + 1;
            } while (lVar9 != lVar17);
            lVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar6,uVar7,&local_160,auStack_f0,0x10);
          } while (lVar9 != 0);
        }
        _objc_release(uVar6);
        lVar8 = objcMsg_count(*(undefined8 *)(param_1 + 0x20));
        if (lVar8 == 0) {
          pcVar12 = &cf_VQYn;
        }
        else {
          objcMsg_allObjects(*(undefined8 *)(param_1 + 0x20));
          auVar18 = _objc_retainAutoreleasedReturnValue();
          objcMsg_componentsJoinedByString_(auVar18._0_8_,auVar18._8_8_,&cf__);
          pcVar12 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
          _objc_release(auVar18._0_8_);
        }
        FUN_00025d1c(uVar16);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_completeSuccessWithPeriods_sourceName_startedAt_generation_(*(undefined8 *)(param_1 + 0x58),lVar5,auVar18._8_8_,auVar18._0_8_,pcVar12,
                     *(undefined8 *)(param_1 + 0x50));
        _objc_release(auVar18._0_8_);
        _objc_release(pcVar12);
        _objc_release(uVar16);
        _objc_release(local_100);
        _objc_release(lVar13);
        _objc_release(uVar6);
      }
    }
  }
  _objc_release(lVar5);
  _objc_release(uVar4);
  _objc_release(uVar3);
  _objc_release(uVar2);
  _objc_release(lVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x28900  FUN_00028900 ---- */
void FUN_00028900(long param_1,undefined8 param_2,undefined8 param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 uVar6;
  long lVar7;
  long lVar8;
  undefined auVar9 [16];
  undefined auVar10 [16];
  undefined8 local_130;
  long lStack_128;
  long *local_120;
  undefined8 uStack_118;
  undefined8 local_110;
  undefined8 uStack_108;
  undefined8 uStack_100;
  undefined8 uStack_f8;
  undefined auStack_e8 [128];
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_retain(param_3);
  uVar2 = objcMsg_integerValue(param_2);
  auVar9 = objcMsg_count(*(undefined8 *)(param_1 + 0x20));
  objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar9._8_8_,auVar9._0_8_);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  lStack_128 = 0;
  local_130 = 0;
  uStack_118 = 0;
  local_120 = (long *)0x0;
  uStack_108 = 0;
  local_110 = 0;
  uStack_f8 = 0;
  uStack_100 = 0;
  auVar9 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  uVar4 = auVar9._0_8_;
  auVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar9._8_8_,&local_130,auStack_e8,0x10);
  if (auVar9._0_8_ != 0) {
    lVar7 = *local_120;
    do {
      uVar5 = auVar9._8_8_;
      lVar8 = 0;
      do {
        if (*local_120 != lVar7) {
          _objc_enumerationMutation(uVar4);
          uVar5 = extraout_x1;
        }
        uVar6 = *(undefined8 *)(lStack_128 + lVar8 * 8);
        auVar10 = objcMsg_period_isInYear_(*(undefined8 *)(param_1 + 0x28),uVar5,uVar6,uVar2);
        uVar5 = auVar10._8_8_;
        if ((auVar10 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          objcMsg_addObject_(uVar3,uVar5,uVar6);
          uVar5 = extraout_x1_00;
        }
        lVar8 = lVar8 + 1;
      } while (auVar9._0_8_ != lVar8);
      auVar9 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,uVar5,&local_130,auStack_e8,0x10);
    } while (auVar9._0_8_ != 0);
  }
  _objc_release(uVar4);
  objcMsg_setArray_(*(undefined8 *)(param_1 + 0x20),extraout_x1_01,uVar3);
  objcMsg_addObjectsFromArray_(*(undefined8 *)(param_1 + 0x20),extraout_x1_02,uVar1);
  _objc_release(uVar3);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x28a88  FUN_00028a88 ---- */
void FUN_00028a88(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  _objc_retain(*(undefined8 *)(param_2 + 0x30));
  __Block_object_assign((void *)(param_1 + 0x38),*(void **)(param_2 + 0x38),8);
  __Block_object_assign((void *)(param_1 + 0x40),*(void **)(param_2 + 0x40),8);
  _objc_copyWeak(param_1 + 0x48,param_2 + 0x48);
  return;
}

/* ---- 0x28ae8  FUN_00028ae8 ---- */
void FUN_00028ae8(long param_1)

{
  _objc_destroyWeak(param_1 + 0x48);
  __Block_object_dispose(*(void **)(param_1 + 0x40),8);
  __Block_object_dispose(*(void **)(param_1 + 0x38),8);
  _objc_release(*(undefined8 *)(param_1 + 0x30));
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x28ef8  FUN_00028ef8 ---- */
void FUN_00028ef8(long param_1,undefined8 param_2,undefined8 param_3,undefined8 param_4)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  ulong uVar6;
  long lVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  long lVar12;
  undefined8 uVar13;
  undefined8 uVar14;
  undefined8 uVar15;
  long lVar16;
  undefined *puVar17;
  undefined8 uVar18;
  long lVar19;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 uVar20;
  long lVar21;
  undefined8 uVar22;
  long lVar23;
  undefined auVar24 [16];
  undefined *local_1b0;
  undefined8 local_1a8;
  code *local_1a0;
  undefined *puStack_198;
  undefined8 local_190;
  undefined8 local_188;
  undefined8 local_180;
  undefined8 local_178;
  long local_170;
  undefined8 local_168;
  undefined auStack_160 [8];
  undefined8 local_158;
  long local_150;
  undefined8 uStack_148;
  undefined8 local_140;
  undefined local_138;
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
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  uVar2 = _objc_retain(param_2);
  uVar3 = _objc_retain(param_3);
  lVar4 = _objc_retain(param_4);
  uVar5 = _objc_opt_class(&_OBJC_CLASS___NSHTTPURLResponse);
  uVar6 = _objc_opt_isKindOfClass(uVar3,uVar5);
  if ((uVar6 & 1) == 0) {
    lVar7 = 0;
  }
  else {
    lVar7 = objcMsg_statusCode(uVar3);
  }
  FUN_00027e04(uVar3);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  uVar22 = 0;
  if (((lVar4 == 0) && (199 < lVar7)) && (lVar7 < 300)) {
    auVar24 = objcMsg_length(uVar2);
    if (auVar24._0_8_ == 0) {
      uVar22 = 0;
    }
    else {
      objcMsg_JSONObjectWithData_options_error_(&_OBJC_CLASS___NSJSONSerialization,auVar24._8_8_,uVar2,0,0);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      uVar22 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
      uVar6 = _objc_opt_isKindOfClass(uVar8,uVar22);
      uVar22 = 0;
      if ((uVar6 & 1) != 0) {
        if (*(long *)(param_1 + 0x40) == 0) {
          uVar22 = _objc_retain(uVar8);
          uVar9 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
          uVar6 = _objc_opt_isKindOfClass(uVar22,uVar9);
          puVar17 = PTR____NSArray0__struct_00050248;
          if ((uVar6 & 1) != 0) {
            objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
            uVar9 = _objc_retainAutoreleasedReturnValue();
            FUN_0002a218();
            uVar10 = _objc_retainAutoreleasedReturnValue();
            lStack_128 = 0;
            local_130 = 0;
            uStack_118 = 0;
            local_120 = (long *)0x0;
            uStack_108 = 0;
            local_110 = 0;
            uStack_f8 = 0;
            uStack_100 = 0;
            objcMsg_allValues(uVar22);
            auVar24 = _objc_retainAutoreleasedReturnValue();
            uVar11 = auVar24._0_8_;
            lVar12 = objcMsg_countByEnumeratingWithState_objects_count_(uVar11,auVar24._8_8_,&local_130,auStack_f0,0x10);
            if (lVar12 != 0) {
              lVar23 = *local_120;
              do {
                lVar21 = 0;
                do {
                  if (*local_120 != lVar23) {
                    _objc_enumerationMutation(uVar11);
                  }
                  uVar13 = *(undefined8 *)(lStack_128 + lVar21 * 8);
                  uVar18 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
                  auVar24 = _objc_opt_isKindOfClass(uVar13,uVar18);
                  uVar18 = auVar24._8_8_;
                  if ((auVar24 & (undefined  [16])0x1) != (undefined  [16])0x0) {
                    auVar24 = _objc_retain(uVar13);
                    uVar18 = auVar24._0_8_;
                    objcMsg_objectForKeyedSubscript_(uVar18,auVar24._8_8_,&cf_isOffDay);
                    uVar13 = _objc_retainAutoreleasedReturnValue();
                    iVar1 = objcMsg_boolValue();
                    _objc_release(uVar13);
                    if (iVar1 != 0) {
                      objcMsg_objectForKeyedSubscript_(uVar18,extraout_x1_01,&cf_name);
                      auVar24 = _objc_retainAutoreleasedReturnValue();
                      uVar13 = auVar24._0_8_;
                      objcMsg_objectForKeyedSubscript_(uVar18,auVar24._8_8_,&cf_date);
                      uVar20 = _objc_retainAutoreleasedReturnValue();
                      uVar14 = _objc_opt_class(&_OBJC_CLASS___NSString);
                      uVar6 = _objc_opt_isKindOfClass(uVar13,uVar14);
                      if ((uVar6 & 1) != 0) {
                        uVar14 = _objc_opt_class(&_OBJC_CLASS___NSString);
                        auVar24 = _objc_opt_isKindOfClass(uVar20,uVar14);
                        if ((auVar24 & (undefined  [16])0x1) != (undefined  [16])0x0) {
                          auVar24 = objcMsg_containsString_(uVar13,auVar24._8_8_,&cf_s);
                          if (((auVar24 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
                             (uVar6 = objcMsg_containsString_(uVar13,auVar24._8_8_,&cf___Oe), (uVar6 & 1) == 0)
                             ) {
                            auVar24 = FUN_0002a368(uVar13);
                            lVar19 = auVar24._0_8_;
                            if (-1 < lVar19) {
                              objcMsg_dateFromString_(uVar10,auVar24._8_8_,uVar20);
                              lVar16 = _objc_retainAutoreleasedReturnValue();
                              if (lVar16 != 0) {
                                FUN_0002a568(uVar9,lVar19,lVar19,lVar16,lVar16);
                              }
                              _objc_release(lVar16);
                            }
                          }
                        }
                      }
                      _objc_release(uVar20);
                      _objc_release(uVar13);
                    }
                    _objc_release(uVar18);
                    uVar18 = extraout_x1_02;
                  }
                  lVar21 = lVar21 + 1;
                } while (lVar12 != lVar21);
                lVar12 = objcMsg_countByEnumeratingWithState_objects_count_(uVar11,uVar18,&local_130,auStack_f0,0x10);
              } while (lVar12 != 0);
            }
            _objc_release(uVar11);
            FUN_0002a738(uVar9);
            puVar17 = (undefined *)_objc_retainAutoreleasedReturnValue();
            _objc_release(uVar10);
            _objc_release(uVar9);
          }
        }
        else {
          uVar22 = _objc_retain(uVar8);
          uVar9 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
          auVar24 = _objc_opt_isKindOfClass(uVar22,uVar9);
          puVar17 = PTR____NSArray0__struct_00050248;
          if ((auVar24 & (undefined  [16])0x1) != (undefined  [16])0x0) {
            objcMsg_objectForKeyedSubscript_(uVar22,auVar24._8_8_,&cf_holiday);
            uVar9 = _objc_retainAutoreleasedReturnValue();
            uVar10 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
            uVar6 = _objc_opt_isKindOfClass(uVar9,uVar10);
            puVar17 = PTR____NSArray0__struct_00050248;
            if ((uVar6 & 1) != 0) {
              objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
              uVar10 = _objc_retainAutoreleasedReturnValue();
              FUN_0002a218();
              uVar11 = _objc_retainAutoreleasedReturnValue();
              lStack_128 = 0;
              local_130 = 0;
              uStack_118 = 0;
              local_120 = (long *)0x0;
              uStack_108 = 0;
              local_110 = 0;
              uStack_f8 = 0;
              uStack_100 = 0;
              objcMsg_allValues(uVar9);
              auVar24 = _objc_retainAutoreleasedReturnValue();
              uVar18 = auVar24._0_8_;
              lVar12 = objcMsg_countByEnumeratingWithState_objects_count_(uVar18,auVar24._8_8_,&local_130,auStack_f0,0x10);
              if (lVar12 != 0) {
                lVar23 = *local_120;
                do {
                  lVar21 = 0;
                  do {
                    if (*local_120 != lVar23) {
                      _objc_enumerationMutation(uVar18);
                    }
                    uVar20 = *(undefined8 *)(lStack_128 + lVar21 * 8);
                    uVar13 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
                    auVar24 = _objc_opt_isKindOfClass(uVar20,uVar13);
                    uVar13 = auVar24._8_8_;
                    if ((auVar24 & (undefined  [16])0x1) != (undefined  [16])0x0) {
                      auVar24 = _objc_retain(uVar20);
                      uVar13 = auVar24._0_8_;
                      objcMsg_objectForKeyedSubscript_(uVar13,auVar24._8_8_,&cf_holiday);
                      uVar20 = _objc_retainAutoreleasedReturnValue();
                      iVar1 = objcMsg_boolValue();
                      _objc_release(uVar20);
                      if (iVar1 != 0) {
                        objcMsg_objectForKeyedSubscript_(uVar13,extraout_x1,&cf_name);
                        auVar24 = _objc_retainAutoreleasedReturnValue();
                        uVar20 = auVar24._0_8_;
                        objcMsg_objectForKeyedSubscript_(uVar13,auVar24._8_8_,&cf_date);
                        uVar14 = _objc_retainAutoreleasedReturnValue();
                        uVar15 = _objc_opt_class(&_OBJC_CLASS___NSString);
                        uVar6 = _objc_opt_isKindOfClass(uVar20,uVar15);
                        if ((uVar6 & 1) != 0) {
                          uVar15 = _objc_opt_class(&_OBJC_CLASS___NSString);
                          auVar24 = _objc_opt_isKindOfClass(uVar14,uVar15);
                          if ((auVar24 & (undefined  [16])0x1) != (undefined  [16])0x0) {
                            auVar24 = objcMsg_containsString_(uVar20,auVar24._8_8_,&cf_s);
                            if (((auVar24 & (undefined  [16])0x1) == (undefined  [16])0x0) &&
                               (uVar6 = objcMsg_containsString_(uVar20,auVar24._8_8_,&cf___Oe),
                               (uVar6 & 1) == 0)) {
                              auVar24 = FUN_0002a368(uVar20);
                              lVar19 = auVar24._0_8_;
                              if (-1 < lVar19) {
                                objcMsg_dateFromString_(uVar11,auVar24._8_8_,uVar14);
                                lVar16 = _objc_retainAutoreleasedReturnValue();
                                if (lVar16 != 0) {
                                  FUN_0002a568(uVar10,lVar19,lVar19,lVar16,lVar16);
                                }
                                _objc_release(lVar16);
                              }
                            }
                          }
                        }
                        _objc_release(uVar14);
                        _objc_release(uVar20);
                      }
                      _objc_release(uVar13);
                      uVar13 = extraout_x1_00;
                    }
                    lVar21 = lVar21 + 1;
                  } while (lVar12 != lVar21);
                  lVar12 = objcMsg_countByEnumeratingWithState_objects_count_(uVar18,uVar13,&local_130,auStack_f0,0x10);
                } while (lVar12 != 0);
              }
              _objc_release(uVar18);
              FUN_0002a738(uVar10);
              puVar17 = (undefined *)_objc_retainAutoreleasedReturnValue();
              _objc_release(uVar11);
              _objc_release(uVar10);
            }
            _objc_release(uVar9);
          }
        }
        _objc_release(uVar22);
        uVar22 = _objc_retain(puVar17);
        _objc_release();
      }
      _objc_release(uVar8);
    }
  }
  local_1b0 = PTR___NSConcreteStackBlock_00050238;
  local_1a8 = 0xc2000000;
  local_1a0 = FUN_000296f0;
  puStack_198 = &DAT_0005a520;
  _objc_copyWeak(auStack_160,param_1 + 0x38);
  local_158 = *(undefined8 *)(param_1 + 0x48);
  local_190 = uVar22;
  local_138 = lVar4 == 0 && lVar7 == 0x130;
  local_168 = _objc_retain(*(undefined8 *)(param_1 + 0x30));
  local_188 = _objc_retain(*(undefined8 *)(param_1 + 0x20));
  local_180 = _objc_retain(*(undefined8 *)(param_1 + 0x28));
  uStack_148 = *(undefined8 *)(param_1 + 0x50);
  local_140 = *(undefined8 *)(param_1 + 0x40);
  local_178 = uVar5;
  local_170 = lVar4;
  local_150 = lVar7;
  uVar8 = _objc_retain(lVar4);
  uVar5 = _objc_retain(uVar5);
  uVar22 = _objc_retain(uVar22);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_1b0);
  _objc_release(local_170);
  _objc_release(local_178);
  _objc_release(local_180);
  _objc_release(local_188);
  _objc_release(local_168);
  _objc_release(local_190);
  _objc_release(uVar8);
  _objc_release(uVar5);
  _objc_release(uVar22);
  _objc_destroyWeak(auStack_160);
  _objc_release(uVar3);
  _objc_release(uVar2);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x296f0  FUN_000296f0 ---- */
void FUN_000296f0(long param_1)

{
  bool bVar1;
  long lVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 extraout_x1;
  long lVar5;
  undefined auVar6 [16];
  
  lVar2 = _objc_loadWeakRetained(param_1 + 0x50);
  if ((lVar2 != 0) &&
     (lVar5 = *(long *)(param_1 + 0x58), lVar3 = objcMsg_generation(lVar2), lVar5 == lVar3)) {
    if (*(char *)(param_1 + 0x78) == '\0') {
      auVar6 = objcMsg_count(*(undefined8 *)(param_1 + 0x20));
      if (auVar6._0_8_ == 0) {
        if (*(long *)(param_1 + 0x40) == 0) {
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar6._8_8_,&cf_H);
          auVar6 = _objc_retainAutoreleasedReturnValue();
        }
        else {
          objcMsg_localizedDescription();
          auVar6 = _objc_retainAutoreleasedReturnValue();
        }
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar6._8_8_,&cf_GPe_);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        _DIWeatherLog();
        _objc_release(uVar4);
        objcMsg_fetchFallbackYear_generation_sourceIndex_completion_(lVar2,extraout_x1,*(undefined8 *)(param_1 + 0x68),
                     *(undefined8 *)(param_1 + 0x58),*(long *)(param_1 + 0x70) + 1,
                     *(undefined8 *)(param_1 + 0x48));
        _objc_release(auVar6._0_8_);
        goto LAB_0002976c;
      }
      bVar1 = *(char *)(param_1 + 0x78) != '\0';
    }
    else {
      bVar1 = true;
    }
    (**(code **)(*(long *)(param_1 + 0x48) + 0x10))
              (*(long *)(param_1 + 0x48),*(undefined8 *)(param_1 + 0x20),bVar1,1,
               *(undefined8 *)(param_1 + 0x28),*(undefined8 *)(param_1 + 0x30),
               *(undefined8 *)(param_1 + 0x38));
  }
LAB_0002976c:
  _objc_release(lVar2);
  return;
}

/* ---- 0x29820  FUN_00029820 ---- */
void FUN_00029820(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  _objc_retain(*(undefined8 *)(param_2 + 0x30));
  _objc_retain(*(undefined8 *)(param_2 + 0x38));
  _objc_retain(*(undefined8 *)(param_2 + 0x40));
  __Block_object_assign((void *)(param_1 + 0x48),*(void **)(param_2 + 0x48),7);
  _objc_copyWeak(param_1 + 0x50,param_2 + 0x50);
  return;
}

/* ---- 0x29880  FUN_00029880 ---- */
void FUN_00029880(long param_1)

{
  _objc_destroyWeak(param_1 + 0x50);
  _objc_release(*(undefined8 *)(param_1 + 0x48));
  _objc_release(*(undefined8 *)(param_1 + 0x40));
  _objc_release(*(undefined8 *)(param_1 + 0x38));
  _objc_release(*(undefined8 *)(param_1 + 0x30));
  _objc_release(*(undefined8 *)(param_1 + 0x28));
  _objc_release(*(undefined8 *)(param_1 + 0x20));
  return;
}

/* ---- 0x298d0  FUN_000298d0 ---- */
void FUN_000298d0(long param_1,long param_2)

{
  _objc_retain(*(undefined8 *)(param_2 + 0x20));
  _objc_retain(*(undefined8 *)(param_2 + 0x28));
  __Block_object_assign((void *)(param_1 + 0x30),*(void **)(param_2 + 0x30),7);
  _objc_copyWeak(param_1 + 0x38,param_2 + 0x38);
  return;
}

/* ---- 0x2a0b0  FUN_0002a0b0 ---- */
void FUN_0002a0b0(undefined8 param_1,undefined8 param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined auVar3 [16];
  
  objcMsg_calendarWithIdentifier_(&_OBJC_CLASS___NSCalendar,param_2,
               *(undefined8 *)PTR__NSCalendarIdentifierGregorian_00050158);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar1 = DAT_000663d0;
  DAT_000663d0 = uVar2;
  _objc_release(uVar1);
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,extraout_x1,&cf_zh_CN);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLocale_(DAT_000663d0,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  return;
}

/* ---- 0x2a12c  FUN_0002a12c ---- */
long FUN_0002a12c(undefined8 param_1,undefined8 param_2,undefined8 param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined auVar5 [16];
  
  uVar1 = _objc_retain(param_2);
  uVar2 = _objc_retain(param_3);
  objcMsg_start(uVar1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_start(uVar2);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  lVar4 = objcMsg_compare_(uVar3,auVar5._8_8_,auVar5._0_8_);
  _objc_release(auVar5._0_8_);
  _objc_release(uVar3);
  if (lVar4 == 0) {
    objcMsg_name(uVar1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_name(uVar2);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    lVar4 = objcMsg_localizedCompare_(uVar3,auVar5._8_8_,auVar5._0_8_);
    _objc_release(auVar5._0_8_);
    _objc_release(uVar3);
  }
  _objc_release(uVar2);
  _objc_release(uVar1);
  return lVar4;
}

/* ---- 0x2a218  FUN_0002a218 ---- */
void FUN_0002a218(void)

{
  undefined auVar1 [16];
  
  if (DAT_000663e8 != -1) {
    _dispatch_once(&DAT_000663e8,&PTR___NSConcreteGlobalBlock_0005a730);
  }
  objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
  auVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTimeZone_(DAT_000663e0,auVar1._8_8_,auVar1._0_8_);
  _objc_release(auVar1._0_8_);
  _objc_retainAutoreleaseReturnValue(DAT_000663e0);
  return;
}

/* ---- 0x2a28c  FUN_0002a28c ---- */
void FUN_0002a28c(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar3 [16];
  
  uVar2 = _objc_alloc_init(&_OBJC_CLASS___NSDateFormatter);
  uVar1 = DAT_000663e0;
  DAT_000663e0 = uVar2;
  _objc_release(uVar1);
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,extraout_x1,&cf_en_US_POSIX);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLocale_(DAT_000663e0,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_setDateFormat_(DAT_000663e0,extraout_x1_00,&cf_yyyy_MM_dd);
  return;
}

/* ---- 0x2a304  FUN_0002a304 ---- */
void FUN_0002a304(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined auVar3 [16];
  
  auVar3 = _objc_retain();
  uVar1 = auVar3._0_8_;
  auVar3 = objcMsg_rangeOfString_(uVar1,auVar3._8_8_,&cf__);
  if (auVar3._0_8_ == 0x7fffffffffffffff) {
    uVar2 = 0;
  }
  else {
    objcMsg_substringFromIndex_(uVar1,auVar3._8_8_,auVar3._0_8_ + 1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
  }
  _objc_release(uVar1);
  _objc_autoreleaseReturnValue(uVar2);
  return;
}

/* ---- 0x2a368  FUN_0002a368 ---- */
undefined8 FUN_0002a368(void)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  
  auVar4 = _objc_retain();
  uVar2 = auVar4._0_8_;
  auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_CQe);
  if ((auVar4 & (undefined  [16])0x1) != (undefined  [16])0x0) {
    uVar3 = 0;
    goto LAB_0002a3c0;
  }
  auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf__f);
  if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_dY);
    if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
      auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_nf);
      if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
        auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_RR);
        if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
          auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_N);
          if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
            auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_zHS);
            if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
              auVar4 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf_V_);
              if ((auVar4 & (undefined  [16])0x1) == (undefined  [16])0x0) {
                iVar1 = objcMsg_containsString_(uVar2,auVar4._8_8_,&cf__Ny);
                uVar3 = 5;
                if (iVar1 == 0) {
                  uVar3 = 0xffffffffffffffff;
                }
              }
              else {
                uVar3 = 6;
              }
            }
            else {
              uVar3 = 4;
            }
            goto LAB_0002a3c0;
          }
        }
        uVar3 = 3;
      }
      else {
        uVar3 = 2;
      }
      goto LAB_0002a3c0;
    }
  }
  uVar3 = 1;
LAB_0002a3c0:
  _objc_release(uVar2);
  return uVar3;
}

/* ---- 0x2a47c  FUN_0002a47c ---- */
void FUN_0002a47c(void)

{
  undefined8 uVar1;
  ulong uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  undefined auVar5 [16];
  
  uVar1 = _objc_retain();
  uVar2 = objcMsg_length();
  if (uVar2 < 8) {
    uVar3 = 0;
  }
  else {
    if (DAT_000663f8 != -1) {
      _dispatch_once(&DAT_000663f8,&PTR___NSConcreteGlobalBlock_0005a750);
    }
    objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
    auVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTimeZone_(DAT_000663f0,auVar4._8_8_,auVar4._0_8_);
    _objc_release(auVar4._0_8_);
    auVar4 = _objc_retain(DAT_000663f0);
    objcMsg_substringToIndex_(uVar1,auVar4._8_8_,8);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_dateFromString_(auVar4._0_8_,auVar5._8_8_,auVar5._0_8_);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar4._0_8_);
    _objc_release(auVar5._0_8_);
  }
  _objc_release(uVar1);
  _objc_autoreleaseReturnValue(uVar3);
  return;
}

/* ---- 0x2a568  FUN_0002a568 ---- */
void FUN_0002a568(undefined8 param_1,undefined8 param_2,undefined8 param_3,undefined8 param_4,
                 undefined8 param_5)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  long lVar5;
  undefined8 extraout_x1;
  undefined8 uVar6;
  undefined8 extraout_x1_00;
  undefined auVar7 [16];
  undefined auVar8 [16];
  undefined auVar9 [16];
  
  uVar1 = _objc_retain();
  uVar2 = _objc_retain(param_4);
  auVar7 = _objc_retain(param_5);
  uVar3 = auVar7._0_8_;
  objcMsg_numberWithInteger_(&_OBJC_CLASS___NSNumber,auVar7._8_8_,param_2);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  uVar4 = auVar7._0_8_;
  objcMsg_objectForKeyedSubscript_(uVar1,auVar7._8_8_,uVar4);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  lVar5 = auVar7._0_8_;
  if (lVar5 == 0) {
    objcMsg_numberWithInteger_(&_OBJC_CLASS___NSNumber,auVar7._8_8_,param_3);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_dictionaryWithObjectsAndKeys_(&_OBJC_CLASS___NSMutableDictionary,auVar7._8_8_,auVar7._0_8_);
    lVar5 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar7._0_8_);
    objcMsg_setObject_forKeyedSubscript_(uVar1,extraout_x1_00,lVar5,uVar4);
  }
  else {
    objcMsg_objectForKeyedSubscript_(lVar5,auVar7._8_8_,&cf_start);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectForKeyedSubscript_(lVar5,auVar7._8_8_,&cf_end);
    auVar8 = _objc_retainAutoreleasedReturnValue();
    auVar9 = objcMsg_compare_(uVar2,auVar8._8_8_,auVar7._0_8_);
    uVar6 = auVar9._8_8_;
    if (auVar9._0_8_ == -1) {
      objcMsg_setObject_forKeyedSubscript_(lVar5,uVar6,uVar2,&cf_start);
      uVar6 = extraout_x1;
    }
    auVar9 = objcMsg_compare_(uVar3,uVar6,auVar8._0_8_);
    if (auVar9._0_8_ == 1) {
      objcMsg_setObject_forKeyedSubscript_(lVar5,auVar9._8_8_,uVar3,&cf_end);
    }
    _objc_release(auVar8._0_8_);
    _objc_release(auVar7._0_8_);
  }
  _objc_release(lVar5);
  _objc_release(uVar4);
  _objc_release(uVar3);
  _objc_release(uVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0x2a738  FUN_0002a738 ---- */
void FUN_0002a738(void)

{
  undefined8 uVar1;
  undefined auVar2 [16];
  undefined *local_48;
  undefined8 local_40;
  code *local_38;
  undefined *puStack_30;
  undefined8 local_28;
  
  uVar1 = _objc_retain();
  auVar2 = objcMsg_count();
  objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar2._8_8_,auVar2._0_8_);
  _objc_retainAutoreleasedReturnValue();
  local_48 = PTR___NSConcreteStackBlock_00050238;
  local_40 = 0xc2000000;
  local_38 = FUN_0002a850;
  puStack_30 = &DAT_0005a770;
  auVar2 = _objc_retain();
  local_28 = auVar2._0_8_;
  objcMsg_enumerateKeysAndObjectsUsingBlock_(uVar1,auVar2._8_8_,&local_48);
  _objc_release(uVar1);
  _objc_release(local_28);
  _objc_autoreleaseReturnValue(auVar2._0_8_);
  return;
}

/* ---- 0x2a7d8  FUN_0002a7d8 ---- */
void FUN_0002a7d8(void)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar3 [16];
  
  uVar2 = _objc_alloc_init(&_OBJC_CLASS___NSDateFormatter);
  uVar1 = DAT_000663f0;
  DAT_000663f0 = uVar2;
  _objc_release(uVar1);
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,extraout_x1,&cf_en_US_POSIX);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLocale_(DAT_000663f0,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_setDateFormat_(DAT_000663f0,extraout_x1_00,&cf_yyyyMMdd);
  return;
}

/* ---- 0x2a850  FUN_0002a850 ---- */
void FUN_0002a850(long param_1,undefined8 param_2,undefined8 param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  ulong uVar3;
  long lVar4;
  long lVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined auVar6 [16];
  
  auVar6 = _objc_retain(param_3);
  uVar1 = auVar6._0_8_;
  objcMsg_objectForKeyedSubscript_(uVar1,auVar6._8_8_,&cf_festival);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar3 = objcMsg_integerValue();
  _objc_release(uVar2);
  objcMsg_objectForKeyedSubscript_(uVar1,extraout_x1,&cf_start);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  lVar4 = auVar6._0_8_;
  objcMsg_objectForKeyedSubscript_(uVar1,auVar6._8_8_,&cf_end);
  lVar5 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar1);
  if (((uVar3 < 7) && (lVar4 != 0)) && (lVar5 != 0)) {
    auVar6 = _objc_alloc_init(&objc::class_t::DIHolidayPeriod);
    uVar1 = auVar6._0_8_;
    objcMsg_setName_(uVar1,auVar6._8_8_,(&PTR_cf_CQe_0005a3a8)[uVar3]);
    objcMsg_setStart_(uVar1,extraout_x1_00,lVar4);
    objcMsg_setEnd_(uVar1,extraout_x1_01,lVar5);
    objcMsg_addObject_(*(undefined8 *)(param_1 + 0x20),extraout_x1_02,uVar1);
    _objc_release(uVar1);
  }
  _objc_release(lVar5);
  _objc_release(lVar4);
  return;
}

/* ---- 0x2a958  FUN_0002a958 ---- */
bool FUN_0002a958(int param_1,int param_2,int param_3)

{
  int iVar1;
  
  if (DAT_00066410 == -1) {
    iVar1 = DAT_00066400 - param_1;
    if (DAT_00066400 <= param_1) {
LAB_0002a9cc:
      if (iVar1 < 0 != SBORROW4(DAT_00066400,param_1)) {
        return false;
      }
      if (param_2 < DAT_00066404) {
        return true;
      }
      if (DAT_00066404 < param_2) {
        return false;
      }
      return param_3 <= DAT_00066408;
    }
  }
  else {
    _dispatch_once_f(&DAT_00066410,(void *)0x0,FUN_0002aa40);
    iVar1 = DAT_00066400 - param_1;
    if (DAT_00066400 <= param_1) goto LAB_0002a9cc;
  }
  return true;
}

/* ---- 0x2aa40  FUN_0002aa40 ---- */
void FUN_0002aa40(void)

{
  FUN_0002abd8(1);
  return;
}

/* ---- 0x2aa48  FUN_0002aa48 ---- */
void FUN_0002aa48(undefined4 param_1,int param_2,uint param_3,uint param_4)

{
  int iVar1;
  ulong uVar2;
  long lVar3;
  undefined4 local_40;
  uint uStack_3c;
  long local_38;
  
  local_38 = *(long *)PTR____stack_chk_guard_00050260;
  if (DAT_00066418 == -1) {
    if (DAT_00066420 == 0) {
LAB_0002aaf0:
      if (DAT_00066410 == -1) {
        iVar1 = DAT_00066400 - param_2;
      }
      else {
        _dispatch_once_f(&DAT_00066410,(void *)0x0,FUN_0002aa40);
        iVar1 = DAT_00066400 - param_2;
      }
      if (param_2 < DAT_00066400) {
LAB_0002ab24:
        uVar2 = 1;
        if (*(long *)PTR____stack_chk_guard_00050260 == local_38) {
          return;
        }
      }
      else {
        if (iVar1 < 0 == SBORROW4(DAT_00066400,param_2)) {
          if ((int)param_3 < DAT_00066404) goto LAB_0002ab24;
          if (DAT_00066404 < (int)param_3) goto LAB_0002ab48;
          uVar2 = (ulong)((int)param_4 <= DAT_00066408);
          lVar3 = *(long *)PTR____stack_chk_guard_00050260;
        }
        else {
LAB_0002ab48:
          uVar2 = 0;
          lVar3 = *(long *)PTR____stack_chk_guard_00050260;
        }
        if (lVar3 == local_38) {
          return;
        }
      }
      goto LAB_0002aba0;
    }
  }
  else {
    _dispatch_once_f(&DAT_00066418,(void *)0x0,FUN_0002abd0);
    if (DAT_00066420 == 0) goto LAB_0002aaf0;
  }
  uStack_3c = param_2 << 0x10 | (param_3 & 0xff) << 8 | param_4 & 0xff;
  local_40 = param_1;
  uVar2 = __availability_version_check(1,&local_40);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_38) {
    return;
  }
LAB_0002aba0:
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail(uVar2);
}

/* ---- 0x2abd0  FUN_0002abd0 ---- */
void FUN_0002abd0(void)

{
  FUN_0002abd8(0);
  return;
}

/* ---- 0x2abd8  FUN_0002abd8 ---- */
void FUN_0002abd8(FILE *param_1)

{
  int iVar1;
  uint uVar2;
  FILE *pFVar3;
  code *pcVar4;
  FILE *pFVar5;
  FILE *pFVar6;
  FILE *pFVar7;
  FILE *pFVar8;
  FILE *pFVar9;
  FILE *pFVar10;
  FILE *pFVar11;
  size_t sVar12;
  void *pvVar13;
  size_t sVar14;
  long lVar15;
  long lVar16;
  long lVar17;
  long lVar18;
  long lVar19;
  uchar *puVar20;
  char acStack_88 [32];
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  if (DAT_00066420 == (undefined *)0x0 || (int)param_1 != 0) {
    if (PTR___availability_version_check_00050268 != (undefined *)0x0) {
      DAT_00066420 = PTR___availability_version_check_00050268;
    }
    if ((DAT_00066420 == (undefined *)0x0 || (int)param_1 != 0) &&
       (param_1 = (FILE *)_dlsym(0xfffffffffffffffe,"kCFAllocatorNull"), param_1 != (FILE *)0x0)) {
      puVar20 = param_1->_p;
      pFVar3 = (FILE *)_dlsym(0xfffffffffffffffe,"CFDataCreateWithBytesNoCopy");
      param_1 = pFVar3;
      if (pFVar3 != (FILE *)0x0) {
        pcVar4 = (code *)_dlsym(0xfffffffffffffffe,"CFPropertyListCreateWithData");
        pFVar5 = (FILE *)_dlsym(0xfffffffffffffffe,"CFPropertyListCreateFromXMLData");
        param_1 = pFVar5;
        if ((((((ulong)pcVar4 | (ulong)pFVar5) != 0) &&
             (pFVar6 = (FILE *)_dlsym(0xfffffffffffffffe,"CFStringCreateWithCStringNoCopy"),
             param_1 = pFVar6, pFVar6 != (FILE *)0x0)) &&
            (pFVar7 = (FILE *)_dlsym(0xfffffffffffffffe,"CFDictionaryGetValue"), param_1 = pFVar7,
            pFVar7 != (FILE *)0x0)) &&
           (((pFVar8 = (FILE *)_dlsym(0xfffffffffffffffe,"CFGetTypeID"), param_1 = pFVar8,
             pFVar8 != (FILE *)0x0 &&
             (pFVar9 = (FILE *)_dlsym(0xfffffffffffffffe,"CFStringGetTypeID"), param_1 = pFVar9,
             pFVar9 != (FILE *)0x0)) &&
            ((pFVar10 = (FILE *)_dlsym(0xfffffffffffffffe,"CFStringGetCString"), param_1 = pFVar10,
             pFVar10 != (FILE *)0x0 &&
             ((pFVar11 = (FILE *)_dlsym(0xfffffffffffffffe,"CFRelease"), param_1 = pFVar11,
              pFVar11 != (FILE *)0x0 &&
              (param_1 = _fopen("/System/Library/CoreServices/SystemVersion.plist","r"),
              param_1 != (FILE *)0x0)))))))) {
          _fseek(param_1,0,2);
          sVar12 = _ftell(param_1);
          if ((long)sVar12 < 0) {
            pvVar13 = (void *)0x0;
          }
          else {
            _rewind(param_1);
            pvVar13 = _malloc(sVar12);
            if (((pvVar13 != (void *)0x0) &&
                (sVar14 = _fread(pvVar13,1,sVar12,param_1), sVar14 == sVar12)) &&
               (lVar15 = (*(code *)pFVar3)(0,pvVar13,sVar12,puVar20), lVar15 != 0)) {
              if (pcVar4 == (code *)0x0) {
                lVar16 = (*(code *)pFVar5)(0,lVar15,0,0);
              }
              else {
                lVar16 = (*pcVar4)();
              }
              if (lVar16 != 0) {
                lVar17 = (*(code *)pFVar6)(0,"ProductVersion",0x600,puVar20);
                if (lVar17 != 0) {
                  lVar18 = (*(code *)pFVar7)(lVar16,lVar17);
                  (*(code *)pFVar11)(lVar17);
                  if (lVar18 != 0) {
                    lVar17 = (*(code *)pFVar8)(lVar18);
                    lVar19 = (*(code *)pFVar9)();
                    if ((lVar17 == lVar19) &&
                       (iVar1 = (*(code *)pFVar10)(lVar18,acStack_88,0x20,0x8000100), iVar1 != 0)) {
                      _sscanf(acStack_88,"%d.%d.%d");
                    }
                  }
                }
                (*(code *)pFVar11)(lVar16);
              }
              (*(code *)pFVar11)(lVar15);
            }
          }
          _free(pvVar13);
          uVar2 = _fclose(param_1);
          param_1 = (FILE *)(ulong)uVar2;
        }
      }
    }
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail(param_1);
}

/* ---- 0x2af08  _CFAbsoluteTimeGetCurrent ---- */
void _CFAbsoluteTimeGetCurrent(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af10. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFAbsoluteTimeGetCurrent_00050000)();
  return;
}

/* ---- 0x2af14  _CFNotificationCenterAddObserver ---- */
void _CFNotificationCenterAddObserver(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af1c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFNotificationCenterAddObserver_00050008)();
  return;
}

/* ---- 0x2af20  _CFNotificationCenterGetDarwinNotifyCenter ---- */
void _CFNotificationCenterGetDarwinNotifyCenter(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af28. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFNotificationCenterGetDarwinNotifyCenter_00050010)();
  return;
}

/* ---- 0x2af2c  _CFPreferencesAppSynchronize ---- */
void _CFPreferencesAppSynchronize(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af34. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFPreferencesAppSynchronize_00050018)();
  return;
}

/* ---- 0x2af38  _CFPreferencesCopyAppValue ---- */
void _CFPreferencesCopyAppValue(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af40. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFPreferencesCopyAppValue_00050020)();
  return;
}

/* ---- 0x2af44  _CFPreferencesGetAppBooleanValue ---- */
void _CFPreferencesGetAppBooleanValue(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af4c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFPreferencesGetAppBooleanValue_00050028)();
  return;
}

/* ---- 0x2af50  _CFPreferencesSetAppValue ---- */
void _CFPreferencesSetAppValue(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af58. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFPreferencesSetAppValue_00050030)();
  return;
}

/* ---- 0x2af5c  _CFRelease ---- */
void _CFRelease(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af64. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CFRelease_00050038)();
  return;
}

/* ---- 0x2af68  _CGAffineTransformEqualToTransform ---- */
void _CGAffineTransformEqualToTransform(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af70. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGAffineTransformEqualToTransform_00050040)();
  return;
}

/* ---- 0x2af74  _CGAffineTransformMakeRotation ---- */
void _CGAffineTransformMakeRotation(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af7c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGAffineTransformMakeRotation_00050050)();
  return;
}

/* ---- 0x2af80  _CGAffineTransformMakeScale ---- */
void _CGAffineTransformMakeScale(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af88. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGAffineTransformMakeScale_00050058)();
  return;
}

/* ---- 0x2af8c  _CGContextRestoreGState ---- */
void _CGContextRestoreGState(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002af94. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGContextRestoreGState_00050060)();
  return;
}

/* ---- 0x2af98  _CGContextSaveGState ---- */
void _CGContextSaveGState(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afa0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGContextSaveGState_00050068)();
  return;
}

/* ---- 0x2afa4  _CGContextSetBlendMode ---- */
void _CGContextSetBlendMode(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afac. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGContextSetBlendMode_00050070)();
  return;
}

/* ---- 0x2afb0  _CGContextSetShadowWithColor ---- */
void _CGContextSetShadowWithColor(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afb8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGContextSetShadowWithColor_00050078)();
  return;
}

/* ---- 0x2afbc  _CGRectContainsPoint ---- */
void _CGRectContainsPoint(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afc4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectContainsPoint_00050088)();
  return;
}

/* ---- 0x2afc8  _CGRectEqualToRect ---- */
void _CGRectEqualToRect(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afd0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectEqualToRect_00050090)();
  return;
}

/* ---- 0x2afd4  _CGRectGetHeight ---- */
void _CGRectGetHeight(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afdc. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetHeight_00050098)();
  return;
}

/* ---- 0x2afe0  _CGRectGetMaxX ---- */
void _CGRectGetMaxX(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002afe8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetMaxX_000500a0)();
  return;
}

/* ---- 0x2afec  _CGRectGetMaxY ---- */
void _CGRectGetMaxY(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002aff4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetMaxY_000500a8)();
  return;
}

/* ---- 0x2aff8  _CGRectGetMidX ---- */
void _CGRectGetMidX(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b000. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetMidX_000500b0)();
  return;
}

/* ---- 0x2b004  _CGRectGetMidY ---- */
void _CGRectGetMidY(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b00c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetMidY_000500b8)();
  return;
}

/* ---- 0x2b010  _CGRectGetMinX ---- */
void _CGRectGetMinX(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b018. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetMinX_000500c0)();
  return;
}

/* ---- 0x2b01c  _CGRectGetMinY ---- */
void _CGRectGetMinY(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b024. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetMinY_000500c8)();
  return;
}

/* ---- 0x2b028  _CGRectGetWidth ---- */
void _CGRectGetWidth(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b030. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectGetWidth_000500d0)();
  return;
}

/* ---- 0x2b034  _CGRectInset ---- */
void _CGRectInset(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b03c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectInset_000500d8)();
  return;
}

/* ---- 0x2b040  _CGRectIsEmpty ---- */
void _CGRectIsEmpty(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b048. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectIsEmpty_000500e0)();
  return;
}

/* ---- 0x2b04c  _CGRectIsInfinite ---- */
void _CGRectIsInfinite(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b054. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectIsInfinite_000500e8)();
  return;
}

/* ---- 0x2b058  _CGRectIsNull ---- */
void _CGRectIsNull(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b060. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CGRectIsNull_000500f0)();
  return;
}

/* ---- 0x2b064  _CLLocationCoordinate2DIsValid ---- */
void _CLLocationCoordinate2DIsValid(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b06c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__CLLocationCoordinate2DIsValid_00050100)();
  return;
}

/* ---- 0x2b070  _IOIteratorNext ---- */
void _IOIteratorNext(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b078. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IOIteratorNext_00050108)();
  return;
}

/* ---- 0x2b07c  _IOObjectRelease ---- */
void _IOObjectRelease(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b084. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IOObjectRelease_00050110)();
  return;
}

/* ---- 0x2b088  _IORegistryEntryCreateCFProperties ---- */
void _IORegistryEntryCreateCFProperties(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b090. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IORegistryEntryCreateCFProperties_00050118)();
  return;
}

/* ---- 0x2b094  _IORegistryEntryGetName ---- */
void _IORegistryEntryGetName(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b09c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IORegistryEntryGetName_00050120)();
  return;
}

/* ---- 0x2b0a0  _IOServiceGetMatchingService ---- */
void _IOServiceGetMatchingService(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0a8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IOServiceGetMatchingService_00050128)();
  return;
}

/* ---- 0x2b0ac  _IOServiceGetMatchingServices ---- */
void _IOServiceGetMatchingServices(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0b4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IOServiceGetMatchingServices_00050130)();
  return;
}

/* ---- 0x2b0b8  _IOServiceMatching ---- */
void _IOServiceMatching(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0c0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__IOServiceMatching_00050138)();
  return;
}

/* ---- 0x2b0c4  _MSHookMessageEx ---- */
void _MSHookMessageEx(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0cc. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__MSHookMessageEx_00050140)();
  return;
}

/* ---- 0x2b0d0  _NSClassFromString ---- */
void _NSClassFromString(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0d8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__NSClassFromString_00050160)();
  return;
}

/* ---- 0x2b0dc  _NSSelectorFromString ---- */
void _NSSelectorFromString(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0e4. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__NSSelectorFromString_000501a0)();
  return;
}

/* ---- 0x2b0e8  _NSStringFromClass ---- */
void _NSStringFromClass(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0f0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__NSStringFromClass_000501a8)();
  return;
}

/* ---- 0x2b0f4  _SCNetworkReachabilityCreateWithAddress ---- */
void _SCNetworkReachabilityCreateWithAddress(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b0fc. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__SCNetworkReachabilityCreateWithAddress_000501d0)();
  return;
}

/* ---- 0x2b100  _SCNetworkReachabilityGetFlags ---- */
void _SCNetworkReachabilityGetFlags(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b108. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__SCNetworkReachabilityGetFlags_000501d8)();
  return;
}

/* ---- 0x2b10c  _SCNetworkReachabilitySetCallback ---- */
void _SCNetworkReachabilitySetCallback(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b114. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__SCNetworkReachabilitySetCallback_000501e0)();
  return;
}

/* ---- 0x2b118  _SCNetworkReachabilitySetDispatchQueue ---- */
void _SCNetworkReachabilitySetDispatchQueue(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b120. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__SCNetworkReachabilitySetDispatchQueue_000501e8)();
  return;
}

/* ---- 0x2b124  _UIAccessibilityIsReduceMotionEnabled ---- */
void _UIAccessibilityIsReduceMotionEnabled(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b12c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__UIAccessibilityIsReduceMotionEnabled_000501f0)();
  return;
}

/* ---- 0x2b130  __Block_object_assign ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void __Block_object_assign(void *param_1,void *param_2,int param_3)

{
                    /* WARNING: Could not recover jumptable at 0x0002b138. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR___Block_object_assign_00050228)(param_1,param_2,param_3);
  return;
}

/* ---- 0x2b13c  __Block_object_dispose ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void __Block_object_dispose(void *param_1,int param_2)

{
                    /* WARNING: Could not recover jumptable at 0x0002b144. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR___Block_object_dispose_00050230)(param_1,param_2);
  return;
}

/* ---- 0x2b148  __Unwind_Resume ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void __Unwind_Resume(_Unwind_Exception *exception_object)

{
                    /* WARNING: Could not recover jumptable at 0x0002b150. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR___Unwind_Resume_00050240)();
  return;
}

/* ---- 0x2b154  ___stack_chk_fail ---- */
void ___stack_chk_fail(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b15c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR____stack_chk_fail_00050258)();
  return;
}

/* ---- 0x2b160  __availability_version_check ---- */
void __availability_version_check(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b168. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR___availability_version_check_00050268)();
  return;
}

/* ---- 0x2b16c  _access ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _access(char *param_1,int param_2)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b174. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__access_00050280)((int)param_1,param_2);
  return iVar1;
}

/* ---- 0x2b190  _close ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _close(int param_1)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b198. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__close_00050298)(param_1);
  return iVar1;
}

/* ---- 0x2b22c  _dladdr ---- */
void _dladdr(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b234. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dladdr_00050300)();
  return;
}

/* ---- 0x2b238  _dlopen ---- */
void _dlopen(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b240. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dlopen_00050308)();
  return;
}

/* ---- 0x2b244  _dlsym ---- */
void _dlsym(void)

{
                    /* WARNING: Could not recover jumptable at 0x0002b24c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__dlsym_00050310)();
  return;
}

/* ---- 0x2b250  _fclose ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _fclose(FILE *param_1)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b258. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__fclose_00050320)((int)param_1);
  return iVar1;
}

/* ---- 0x2b25c  _fopen ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

FILE * _fopen(char *param_1,char *param_2)

{
  FILE *pFVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b264. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pFVar1 = (FILE *)(*(code *)PTR__fopen_00050328)();
  return pFVar1;
}

/* ---- 0x2b268  _fread ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

size_t _fread(void *param_1,size_t param_2,size_t param_3,FILE *param_4)

{
  size_t sVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b270. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  sVar1 = (*(code *)PTR__fread_00050330)();
  return sVar1;
}

/* ---- 0x2b274  _free ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _free(void *param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002b27c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__free_00050338)();
  return;
}

/* ---- 0x2b280  _freeifaddrs ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _freeifaddrs(ifaddrs *param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002b288. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__freeifaddrs_00050340)();
  return;
}

/* ---- 0x2b28c  _fseek ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _fseek(FILE *param_1,long param_2,int param_3)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b294. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__fseek_00050348)((int)param_1,param_2,param_3);
  return iVar1;
}

/* ---- 0x2b298  _ftell ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

long _ftell(FILE *param_1)

{
  long lVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2a0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  lVar1 = (*(code *)PTR__ftell_00050350)();
  return lVar1;
}

/* ---- 0x2b2a4  _getifaddrs ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _getifaddrs(ifaddrs **param_1)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2ac. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__getifaddrs_00050358)((int)param_1);
  return iVar1;
}

/* ---- 0x2b2b0  _getpid ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

pid_t _getpid(void)

{
  pid_t pVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b2b8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pVar1 = (*(code *)PTR__getpid_00050360)();
  return pVar1;
}

/* ---- 0x2b2f8  _kill ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _kill(pid_t param_1,int param_2)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b300. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__kill_000503a8)(param_1,param_2);
  return iVar1;
}

/* ---- 0x2b31c  _malloc ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void * _malloc(size_t param_1)

{
  void *pvVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b324. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pvVar1 = (void *)(*(code *)PTR__malloc_000503c8)();
  return pvVar1;
}

/* ---- 0x2b4e4  _pipe ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _pipe(int param_1)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b4ec. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__pipe_00050500)(param_1);
  return iVar1;
}

/* ---- 0x2b52c  _read ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

ssize_t _read(int param_1,void *param_2,size_t param_3)

{
  ssize_t sVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b534. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  sVar1 = (*(code *)PTR__read_00050530)(param_1);
  return sVar1;
}

/* ---- 0x2b538  _rewind ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

void _rewind(FILE *param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002b540. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__rewind_00050538)();
  return;
}

/* ---- 0x2b544  _sscanf ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _sscanf(char *param_1,char *param_2,...)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b54c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__sscanf_00050540)((int)param_1);
  return iVar1;
}

/* ---- 0x2b550  _strchr ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

char * _strchr(char *param_1,int param_2)

{
  char *pcVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b558. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pcVar1 = (char *)(*(code *)PTR__strchr_00050548)(param_1,param_2);
  return pcVar1;
}

/* ---- 0x2b55c  _strcmp ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _strcmp(char *param_1,char *param_2)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b564. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__strcmp_00050550)((int)param_1);
  return iVar1;
}

/* ---- 0x2b568  _strftime ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

size_t _strftime(char *param_1,size_t param_2,char *param_3,tm *param_4)

{
  size_t sVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b570. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  sVar1 = (*(code *)PTR__strftime_00050558)();
  return sVar1;
}

/* ---- 0x2b574  _strlen ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

size_t _strlen(char *param_1)

{
  size_t sVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b57c. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  sVar1 = (*(code *)PTR__strlen_00050560)();
  return sVar1;
}

/* ---- 0x2b580  _strncmp ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _strncmp(char *param_1,char *param_2,size_t param_3)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b588. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__strncmp_00050568)((int)param_1);
  return iVar1;
}

/* ---- 0x2b58c  _sysctlbyname ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

int _sysctlbyname(char *param_1,void *param_2,size_t *param_3,void *param_4,size_t param_5)

{
  int iVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b594. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  iVar1 = (*(code *)PTR__sysctlbyname_00050570)((int)param_1);
  return iVar1;
}

/* ---- 0x2b598  _time ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

time_t _time(time_t *param_1)

{
  time_t tVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b5a0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  tVar1 = (*(code *)PTR__time_00050578)();
  return tVar1;
}

/* ---- 0x2b5b0  _waitpid ---- */
/* WARNING: Unknown calling convention -- yet parameter storage is locked */

pid_t _waitpid(pid_t param_1,int *param_2,int param_3)

{
  pid_t pVar1;
  
                    /* WARNING: Could not recover jumptable at 0x0002b5b8. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  pVar1 = (*(code *)PTR__waitpid_00050588)(param_1,param_2,param_3);
  return pVar1;
}

/* ---- 0x2b5c0  objcMsg_CGColor ---- */
void objcMsg_CGColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"CGColor");
  return;
}

/* ---- 0x2b5e0  objcMsg_CGContext ---- */
void objcMsg_CGContext(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"CGContext");
  return;
}

/* ---- 0x2b600  objcMsg_CGPath ---- */
void objcMsg_CGPath(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"CGPath");
  return;
}

/* ---- 0x2b620  objcMsg_JSONObjectWithData_options_error_ ---- */
void objcMsg_JSONObjectWithData_options_error_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"JSONObjectWithData:options:error:");
  return;
}

/* ---- 0x2b640  objcMsg_URLPathAllowedCharacterSet ---- */
void objcMsg_URLPathAllowedCharacterSet(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"URLPathAllowedCharacterSet");
  return;
}

/* ---- 0x2b660  objcMsg_URLWithString_ ---- */
void objcMsg_URLWithString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"URLWithString:");
  return;
}

/* ---- 0x2b680  objcMsg_UTF8String ---- */
void objcMsg_UTF8String(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"UTF8String");
  return;
}

/* ---- 0x2b6a0  objcMsg_activationState ---- */
void objcMsg_activationState(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"activationState");
  return;
}

/* ---- 0x2b6c0  objcMsg_activeCaiyunTask ---- */
void objcMsg_activeCaiyunTask(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"activeCaiyunTask");
  return;
}

/* ---- 0x2b6e0  objcMsg_activeCardHeight ---- */
void objcMsg_activeCardHeight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"activeCardHeight");
  return;
}

/* ---- 0x2b700  objcMsg_activeMask ---- */
void objcMsg_activeMask(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"activeMask");
  return;
}

/* ---- 0x2b720  objcMsg_activeSize ---- */
void objcMsg_activeSize(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"activeSize");
  return;
}

/* ---- 0x2b740  objcMsg_addGestureRecognizer_ ---- */
void objcMsg_addGestureRecognizer_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addGestureRecognizer:");
  return;
}

/* ---- 0x2b760  objcMsg_addLineToPoint_ ---- */
void objcMsg_addLineToPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addLineToPoint:");
  return;
}

/* ---- 0x2b780  objcMsg_addObject_ ---- */
void objcMsg_addObject_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addObject:");
  return;
}

/* ---- 0x2b7a0  objcMsg_addObjectsFromArray_ ---- */
void objcMsg_addObjectsFromArray_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addObjectsFromArray:");
  return;
}

/* ---- 0x2b7c0  objcMsg_addObserver_selector_name_object_ ---- */
void objcMsg_addObserver_selector_name_object_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addObserver:selector:name:object:");
  return;
}

/* ---- 0x2b7e0  objcMsg_addObserverForName_object_queue_usingBlock_ ---- */
void objcMsg_addObserverForName_object_queue_usingBlock_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addObserverForName:object:queue:usingBlock:");
  return;
}

/* ---- 0x2b800  objcMsg_addQuadCurveToPoint_controlPoint_ ---- */
void objcMsg_addQuadCurveToPoint_controlPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addQuadCurveToPoint:controlPoint:");
  return;
}

/* ---- 0x2b820  objcMsg_addSublayer_ ---- */
void objcMsg_addSublayer_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addSublayer:");
  return;
}

/* ---- 0x2b840  objcMsg_addSubview_ ---- */
void objcMsg_addSubview_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"addSubview:");
  return;
}

/* ---- 0x2b860  objcMsg_allHeaderFields ---- */
void objcMsg_allHeaderFields(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"allHeaderFields");
  return;
}

/* ---- 0x2b880  objcMsg_allObjects ---- */
void objcMsg_allObjects(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002b890. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"allObjects");
  return;
}

/* ---- 0x2b8a0  objcMsg_allTouches ---- */
void objcMsg_allTouches(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002b8b0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"allTouches");
  return;
}

/* ---- 0x2b8c0  objcMsg_allValues ---- */
void objcMsg_allValues(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"allValues");
  return;
}

/* ---- 0x2b8e0  objcMsg_alpha ---- */
void objcMsg_alpha(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"alpha");
  return;
}

/* ---- 0x2b900  objcMsg_anchorPoint ---- */
void objcMsg_anchorPoint(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"anchorPoint");
  return;
}

/* ---- 0x2b920  objcMsg_animateWithDuration_delay_options_animations_completion_ ---- */
void objcMsg_animateWithDuration_delay_options_animations_completion_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"animateWithDuration:delay:options:animations:completion:");
  return;
}

/* ---- 0x2b940  objcMsg_animateWithDuration_delay_usingSpringWithDamping_initialSpringVelocity_options_animations_completion_ ---- */
void objcMsg_animateWithDuration_delay_usingSpringWithDamping_initialSpringVelocity_options_animations_completion_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,
             "animateWithDuration:delay:usingSpringWithDamping:initialSpringVelocity:options:animations:completion:"
            );
  return;
}

/* ---- 0x2b960  objcMsg_anyObject ---- */
void objcMsg_anyObject(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"anyObject");
  return;
}

/* ---- 0x2b980  objcMsg_appendAttributedString_ ---- */
void objcMsg_appendAttributedString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"appendAttributedString:");
  return;
}

/* ---- 0x2b9a0  objcMsg_appendPath_ ---- */
void objcMsg_appendPath_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"appendPath:");
  return;
}

/* ---- 0x2b9c0  objcMsg_applyLow_high_rangeMin_rangeMax_lowColor_highColor_ ---- */
void objcMsg_applyLow_high_rangeMin_rangeMax_lowColor_highColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"applyLow:high:rangeMin:rangeMax:lowColor:highColor:");
  return;
}

/* ---- 0x2b9e0  objcMsg_applyMask_ ---- */
void objcMsg_applyMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"applyMask:");
  return;
}

/* ---- 0x2ba00  objcMsg_applyStyleForDark_ ---- */
void objcMsg_applyStyleForDark_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"applyStyleForDark:");
  return;
}

/* ---- 0x2ba20  objcMsg_applyStyleForTraitCollection_ ---- */
void objcMsg_applyStyleForTraitCollection_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"applyStyleForTraitCollection:");
  return;
}

/* ---- 0x2ba40  objcMsg_aqiBadgeView ---- */
void objcMsg_aqiBadgeView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"aqiBadgeView");
  return;
}

/* ---- 0x2ba60  objcMsg_aqiColor ---- */
void objcMsg_aqiColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"aqiColor");
  return;
}

/* ---- 0x2ba80  objcMsg_aqiDotView ---- */
void objcMsg_aqiDotView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"aqiDotView");
  return;
}

/* ---- 0x2baa0  objcMsg_aqiText ---- */
void objcMsg_aqiText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"aqiText");
  return;
}

/* ---- 0x2bac0  objcMsg_array ---- */
void objcMsg_array(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"array");
  return;
}

/* ---- 0x2bae0  objcMsg_arrayWithArray_ ---- */
void objcMsg_arrayWithArray_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrayWithArray:");
  return;
}

/* ---- 0x2bb00  objcMsg_arrayWithCapacity_ ---- */
void objcMsg_arrayWithCapacity_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrayWithCapacity:");
  return;
}

/* ---- 0x2bb20  objcMsg_arrayWithObject_ ---- */
void objcMsg_arrayWithObject_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002bb30. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrayWithObject:");
  return;
}

/* ---- 0x2bb40  objcMsg_arrayWithObjects_count_ ---- */
void objcMsg_arrayWithObjects_count_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrayWithObjects:count:");
  return;
}

/* ---- 0x2bb60  objcMsg_arrowMask ---- */
void objcMsg_arrowMask(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrowMask");
  return;
}

/* ---- 0x2bb80  objcMsg_arrowPath ---- */
void objcMsg_arrowPath(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrowPath");
  return;
}

/* ---- 0x2bba0  objcMsg_arrowX ---- */
void objcMsg_arrowX(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"arrowX");
  return;
}

/* ---- 0x2bbc0  objcMsg_ascender ---- */
void objcMsg_ascender(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ascender");
  return;
}

/* ---- 0x2bbe0  objcMsg_attributesOfItemAtPath_error_ ---- */
void objcMsg_attributesOfItemAtPath_error_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002bbf0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"attributesOfItemAtPath:error:");
  return;
}

/* ---- 0x2bc00  objcMsg_baseline ---- */
void objcMsg_baseline(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"baseline");
  return;
}

/* ---- 0x2bc20  objcMsg_batteryCellCurrent ---- */
void objcMsg_batteryCellCurrent(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCellCurrent");
  return;
}

/* ---- 0x2bc40  objcMsg_batteryCellCycle ---- */
void objcMsg_batteryCellCycle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCellCycle");
  return;
}

/* ---- 0x2bc60  objcMsg_batteryCellHealth ---- */
void objcMsg_batteryCellHealth(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCellHealth");
  return;
}

/* ---- 0x2bc80  objcMsg_batteryCellLevel ---- */
void objcMsg_batteryCellLevel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCellLevel");
  return;
}

/* ---- 0x2bca0  objcMsg_batteryCellRemain ---- */
void objcMsg_batteryCellRemain(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCellRemain");
  return;
}

/* ---- 0x2bcc0  objcMsg_batteryCellTemp ---- */
void objcMsg_batteryCellTemp(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCellTemp");
  return;
}

/* ---- 0x2bce0  objcMsg_batteryCurrentText ---- */
void objcMsg_batteryCurrentText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCurrentText");
  return;
}

/* ---- 0x2bd00  objcMsg_batteryCycleText ---- */
void objcMsg_batteryCycleText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryCycleText");
  return;
}

/* ---- 0x2bd20  objcMsg_batteryHeaderTitle ---- */
void objcMsg_batteryHeaderTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryHeaderTitle");
  return;
}

/* ---- 0x2bd40  objcMsg_batteryHealthText ---- */
void objcMsg_batteryHealthText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryHealthText");
  return;
}

/* ---- 0x2bd60  objcMsg_batteryIcon ---- */
void objcMsg_batteryIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryIcon");
  return;
}

/* ---- 0x2bd80  objcMsg_batteryLevelPercent ---- */
void objcMsg_batteryLevelPercent(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryLevelPercent");
  return;
}

/* ---- 0x2bda0  objcMsg_batteryLevelText ---- */
void objcMsg_batteryLevelText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryLevelText");
  return;
}

/* ---- 0x2bdc0  objcMsg_batteryMidDivider ---- */
void objcMsg_batteryMidDivider(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryMidDivider");
  return;
}

/* ---- 0x2bde0  objcMsg_batteryRemainText ---- */
void objcMsg_batteryRemainText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryRemainText");
  return;
}

/* ---- 0x2be00  objcMsg_batteryTempText ---- */
void objcMsg_batteryTempText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"batteryTempText");
  return;
}

/* ---- 0x2be20  objcMsg_beginFallbackJSONFetchForYears_generation_startedAt_ ---- */
void objcMsg_beginFallbackJSONFetchForYears_generation_startedAt_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"beginFallbackJSONFetchForYears:generation:startedAt:");
  return;
}

/* ---- 0x2be40  objcMsg_beginFetchWithReason_ ---- */
void objcMsg_beginFetchWithReason_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"beginFetchWithReason:");
  return;
}

/* ---- 0x2be60  objcMsg_bezierPath ---- */
void objcMsg_bezierPath(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bezierPath");
  return;
}

/* ---- 0x2be80  objcMsg_bezierPathWithOvalInRect_ ---- */
void objcMsg_bezierPathWithOvalInRect_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bezierPathWithOvalInRect:");
  return;
}

/* ---- 0x2bea0  objcMsg_bezierPathWithRoundedRect_cornerRadius_ ---- */
void objcMsg_bezierPathWithRoundedRect_cornerRadius_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bezierPathWithRoundedRect:cornerRadius:");
  return;
}

/* ---- 0x2bec0  objcMsg_blackColor ---- */
void objcMsg_blackColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"blackColor");
  return;
}

/* ---- 0x2bee0  objcMsg_bluetoothDevices ---- */
void objcMsg_bluetoothDevices(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bluetoothDevices");
  return;
}

/* ---- 0x2bf00  objcMsg_blurView ---- */
void objcMsg_blurView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"blurView");
  return;
}

/* ---- 0x2bf20  objcMsg_boolValue ---- */
void objcMsg_boolValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"boolValue");
  return;
}

/* ---- 0x2bf40  objcMsg_bounds ---- */
void objcMsg_bounds(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bounds");
  return;
}

/* ---- 0x2bf60  objcMsg_bringSubviewToFront_ ---- */
void objcMsg_bringSubviewToFront_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002bf70. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bringSubviewToFront:");
  return;
}

/* ---- 0x2bf80  objcMsg_btDeviceCount ---- */
void objcMsg_btDeviceCount(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"btDeviceCount");
  return;
}

/* ---- 0x2bfa0  objcMsg_btDeviceNameLabels ---- */
void objcMsg_btDeviceNameLabels(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"btDeviceNameLabels");
  return;
}

/* ---- 0x2bfc0  objcMsg_btDevicePctLabels ---- */
void objcMsg_btDevicePctLabels(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"btDevicePctLabels");
  return;
}

/* ---- 0x2bfe0  objcMsg_btEmptyLabel ---- */
void objcMsg_btEmptyLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"btEmptyLabel");
  return;
}

/* ---- 0x2c000  objcMsg_btHeaderTitle ---- */
void objcMsg_btHeaderTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"btHeaderTitle");
  return;
}

/* ---- 0x2c020  objcMsg_btIcon ---- */
void objcMsg_btIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"btIcon");
  return;
}

/* ---- 0x2c040  objcMsg_bubbleDidHide ---- */
void objcMsg_bubbleDidHide(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bubbleDidHide");
  return;
}

/* ---- 0x2c060  objcMsg_bubbleDidShow ---- */
void objcMsg_bubbleDidShow(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bubbleDidShow");
  return;
}

/* ---- 0x2c080  objcMsg_bubbleView ---- */
void objcMsg_bubbleView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bubbleView");
  return;
}

/* ---- 0x2c0a0  objcMsg_bubbleVisible ---- */
void objcMsg_bubbleVisible(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bubbleVisible");
  return;
}

/* ---- 0x2c0c0  objcMsg_bundleIdentifier ---- */
void objcMsg_bundleIdentifier(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bundleIdentifier");
  return;
}

/* ---- 0x2c0e0  objcMsg_bytes ---- */
void objcMsg_bytes(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"bytes");
  return;
}

/* ---- 0x2c100  objcMsg_cacheLoaded ---- */
void objcMsg_cacheLoaded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cacheLoaded");
  return;
}

/* ---- 0x2c120  objcMsg_cachedCoordinateForCity_latitude_longitude_ ---- */
void objcMsg_cachedCoordinateForCity_latitude_longitude_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedCoordinateForCity:latitude:longitude:");
  return;
}

/* ---- 0x2c140  objcMsg_cachedDateLine ---- */
void objcMsg_cachedDateLine(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedDateLine");
  return;
}

/* ---- 0x2c160  objcMsg_cachedDateLineDay ---- */
void objcMsg_cachedDateLineDay(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedDateLineDay");
  return;
}

/* ---- 0x2c180  objcMsg_cachedHasValidIP ---- */
void objcMsg_cachedHasValidIP(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedHasValidIP");
  return;
}

/* ---- 0x2c1a0  objcMsg_cachedNetworkIPText ---- */
void objcMsg_cachedNetworkIPText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedNetworkIPText");
  return;
}

/* ---- 0x2c1c0  objcMsg_cachedPeriods ---- */
void objcMsg_cachedPeriods(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedPeriods");
  return;
}

/* ---- 0x2c1e0  objcMsg_cachedStepsDayKey ---- */
void objcMsg_cachedStepsDayKey(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedStepsDayKey");
  return;
}

/* ---- 0x2c200  objcMsg_cachedStepsText ---- */
void objcMsg_cachedStepsText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedStepsText");
  return;
}

/* ---- 0x2c220  objcMsg_cachedStepsUpdatedAt ---- */
void objcMsg_cachedStepsUpdatedAt(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedStepsUpdatedAt");
  return;
}

/* ---- 0x2c240  objcMsg_cachedStorageText ---- */
void objcMsg_cachedStorageText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cachedStorageText");
  return;
}

/* ---- 0x2c260  objcMsg_caiyunSession ---- */
void objcMsg_caiyunSession(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"caiyunSession");
  return;
}

/* ---- 0x2c280  objcMsg_calendarWithIdentifier_ ---- */
void objcMsg_calendarWithIdentifier_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"calendarWithIdentifier:");
  return;
}

/* ---- 0x2c2a0  objcMsg_cancel ---- */
void objcMsg_cancel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cancel");
  return;
}

/* ---- 0x2c2c0  objcMsg_cancelActiveHTTPFetch ---- */
void objcMsg_cancelActiveHTTPFetch(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cancelActiveHTTPFetch");
  return;
}

/* ---- 0x2c2e0  objcMsg_cancelGeocode ---- */
void objcMsg_cancelGeocode(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cancelGeocode");
  return;
}

/* ---- 0x2c300  objcMsg_cancelPendingRefresh ---- */
void objcMsg_cancelPendingRefresh(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cancelPendingRefresh");
  return;
}

/* ---- 0x2c320  objcMsg_cardMask ---- */
void objcMsg_cardMask(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cardMask");
  return;
}

/* ---- 0x2c340  objcMsg_center ---- */
void objcMsg_center(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"center");
  return;
}

/* ---- 0x2c360  objcMsg_centerDivider ---- */
void objcMsg_centerDivider(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"centerDivider");
  return;
}

/* ---- 0x2c380  objcMsg_characterAtIndex_ ---- */
void objcMsg_characterAtIndex_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"characterAtIndex:");
  return;
}

/* ---- 0x2c3a0  objcMsg_chargingActualWattsText ---- */
void objcMsg_chargingActualWattsText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingActualWattsText");
  return;
}

/* ---- 0x2c3c0  objcMsg_chargingCellActual ---- */
void objcMsg_chargingCellActual(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingCellActual");
  return;
}

/* ---- 0x2c3e0  objcMsg_chargingCellMode ---- */
void objcMsg_chargingCellMode(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingCellMode");
  return;
}

/* ---- 0x2c400  objcMsg_chargingCellPower ---- */
void objcMsg_chargingCellPower(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingCellPower");
  return;
}

/* ---- 0x2c420  objcMsg_chargingCellVoltage ---- */
void objcMsg_chargingCellVoltage(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingCellVoltage");
  return;
}

/* ---- 0x2c440  objcMsg_chargingExpanded ---- */
void objcMsg_chargingExpanded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingExpanded");
  return;
}

/* ---- 0x2c460  objcMsg_chargingIcon ---- */
void objcMsg_chargingIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingIcon");
  return;
}

/* ---- 0x2c480  objcMsg_chargingMidDivider ---- */
void objcMsg_chargingMidDivider(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingMidDivider");
  return;
}

/* ---- 0x2c4a0  objcMsg_chargingModeText ---- */
void objcMsg_chargingModeText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingModeText");
  return;
}

/* ---- 0x2c4c0  objcMsg_chargingText ---- */
void objcMsg_chargingText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingText");
  return;
}

/* ---- 0x2c4e0  objcMsg_chargingTitle ---- */
void objcMsg_chargingTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingTitle");
  return;
}

/* ---- 0x2c500  objcMsg_chargingVoltageText ---- */
void objcMsg_chargingVoltageText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"chargingVoltageText");
  return;
}

/* ---- 0x2c520  objcMsg_cityCoordCache ---- */
void objcMsg_cityCoordCache(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cityCoordCache");
  return;
}

/* ---- 0x2c540  objcMsg_cityCoordCacheLoaded ---- */
void objcMsg_cityCoordCacheLoaded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cityCoordCacheLoaded");
  return;
}

/* ---- 0x2c560  objcMsg_cityLabel ---- */
void objcMsg_cityLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cityLabel");
  return;
}

/* ---- 0x2c580  objcMsg_clearColor ---- */
void objcMsg_clearColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"clearColor");
  return;
}

/* ---- 0x2c5a0  objcMsg_closeFile ---- */
void objcMsg_closeFile(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002c5b0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"closeFile");
  return;
}

/* ---- 0x2c5c0  objcMsg_closePath ---- */
void objcMsg_closePath(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"closePath");
  return;
}

/* ---- 0x2c5e0  objcMsg_code ---- */
void objcMsg_code(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"code");
  return;
}

/* ---- 0x2c600  objcMsg_colorWithRed_green_blue_alpha_ ---- */
void objcMsg_colorWithRed_green_blue_alpha_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"colorWithRed:green:blue:alpha:");
  return;
}

/* ---- 0x2c620  objcMsg_colorWithWhite_alpha_ ---- */
void objcMsg_colorWithWhite_alpha_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"colorWithWhite:alpha:");
  return;
}

/* ---- 0x2c640  objcMsg_compare_ ---- */
void objcMsg_compare_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"compare:");
  return;
}

/* ---- 0x2c660  objcMsg_completeFailureWithGeneration_ ---- */
void objcMsg_completeFailureWithGeneration_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002c670. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"completeFailureWithGeneration:");
  return;
}

/* ---- 0x2c680  objcMsg_completeSuccessWithPeriods_sourceName_startedAt_generation_ ---- */
void objcMsg_completeSuccessWithPeriods_sourceName_startedAt_generation_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002c690. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"completeSuccessWithPeriods:sourceName:startedAt:generation:");
  return;
}

/* ---- 0x2c6a0  objcMsg_component_fromDate_ ---- */
void objcMsg_component_fromDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"component:fromDate:");
  return;
}

/* ---- 0x2c6c0  objcMsg_components_fromDate_ ---- */
void objcMsg_components_fromDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"components:fromDate:");
  return;
}

/* ---- 0x2c6e0  objcMsg_components_fromDate_toDate_options_ ---- */
void objcMsg_components_fromDate_toDate_options_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"components:fromDate:toDate:options:");
  return;
}

/* ---- 0x2c700  objcMsg_componentsJoinedByString_ ---- */
void objcMsg_componentsJoinedByString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"componentsJoinedByString:");
  return;
}

/* ---- 0x2c720  objcMsg_componentsSeparatedByCharactersInSet_ ---- */
void objcMsg_componentsSeparatedByCharactersInSet_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"componentsSeparatedByCharactersInSet:");
  return;
}

/* ---- 0x2c740  objcMsg_componentsSeparatedByString_ ---- */
void objcMsg_componentsSeparatedByString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"componentsSeparatedByString:");
  return;
}

/* ---- 0x2c760  objcMsg_conditionIcon ---- */
void objcMsg_conditionIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"conditionIcon");
  return;
}

/* ---- 0x2c780  objcMsg_conditionText ---- */
void objcMsg_conditionText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"conditionText");
  return;
}

/* ---- 0x2c7a0  objcMsg_configurationByApplyingConfiguration_ ---- */
void objcMsg_configurationByApplyingConfiguration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"configurationByApplyingConfiguration:");
  return;
}

/* ---- 0x2c7c0  objcMsg_configurationPreferringMulticolor ---- */
void objcMsg_configurationPreferringMulticolor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"configurationPreferringMulticolor");
  return;
}

/* ---- 0x2c7e0  objcMsg_configurationWithPointSize_weight_scale_ ---- */
void objcMsg_configurationWithPointSize_weight_scale_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"configurationWithPointSize:weight:scale:");
  return;
}

/* ---- 0x2c800  objcMsg_configureForTargetOrientation_orientedFrame_ ---- */
void objcMsg_configureForTargetOrientation_orientedFrame_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"configureForTargetOrientation:orientedFrame:");
  return;
}

/* ---- 0x2c820  objcMsg_configureWithEnabled_mode_refreshInterval_ ---- */
void objcMsg_configureWithEnabled_mode_refreshInterval_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"configureWithEnabled:mode:refreshInterval:");
  return;
}

/* ---- 0x2c840  objcMsg_connectedScenes ---- */
void objcMsg_connectedScenes(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"connectedScenes");
  return;
}

/* ---- 0x2c860  objcMsg_containsObject_ ---- */
void objcMsg_containsObject_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002c870. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"containsObject:");
  return;
}

/* ---- 0x2c880  objcMsg_containsString_ ---- */
void objcMsg_containsString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"containsString:");
  return;
}

/* ---- 0x2c8a0  objcMsg_contentView ---- */
void objcMsg_contentView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"contentView");
  return;
}

/* ---- 0x2c8c0  objcMsg_convertPoint_toCoordinateSpace_ ---- */
void objcMsg_convertPoint_toCoordinateSpace_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"convertPoint:toCoordinateSpace:");
  return;
}

/* ---- 0x2c8e0  objcMsg_convertPoint_toView_ ---- */
void objcMsg_convertPoint_toView_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"convertPoint:toView:");
  return;
}

/* ---- 0x2c900  objcMsg_convertRect_fromView_ ---- */
void objcMsg_convertRect_fromView_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"convertRect:fromView:");
  return;
}

/* ---- 0x2c920  objcMsg_convertRect_toCoordinateSpace_ ---- */
void objcMsg_convertRect_toCoordinateSpace_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"convertRect:toCoordinateSpace:");
  return;
}

/* ---- 0x2c940  objcMsg_convertRect_toView_ ---- */
void objcMsg_convertRect_toView_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002c950. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"convertRect:toView:");
  return;
}

/* ---- 0x2c960  objcMsg_coordinate ---- */
void objcMsg_coordinate(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"coordinate");
  return;
}

/* ---- 0x2c980  objcMsg_coordinateSpace ---- */
void objcMsg_coordinateSpace(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"coordinateSpace");
  return;
}

/* ---- 0x2c9a0  objcMsg_copy ---- */
void objcMsg_copy(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"copy");
  return;
}

/* ---- 0x2c9c0  objcMsg_count ---- */
void objcMsg_count(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"count");
  return;
}

/* ---- 0x2c9e0  objcMsg_countByEnumeratingWithState_objects_count_ ---- */
void objcMsg_countByEnumeratingWithState_objects_count_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"countByEnumeratingWithState:objects:count:");
  return;
}

/* ---- 0x2ca00  objcMsg_cpuIcon ---- */
void objcMsg_cpuIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cpuIcon");
  return;
}

/* ---- 0x2ca20  objcMsg_cpuText ---- */
void objcMsg_cpuText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cpuText");
  return;
}

/* ---- 0x2ca40  objcMsg_cpuTitle ---- */
void objcMsg_cpuTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cpuTitle");
  return;
}

/* ---- 0x2ca60  objcMsg_cpuValue ---- */
void objcMsg_cpuValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"cpuValue");
  return;
}

/* ---- 0x2ca80  objcMsg_createDirectoryAtPath_withIntermediateDirectories_attributes_error_ ---- */
void objcMsg_createDirectoryAtPath_withIntermediateDirectories_attributes_error_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"createDirectoryAtPath:withIntermediateDirectories:attributes:error:");
  return;
}

/* ---- 0x2caa0  objcMsg_currentCalendar ---- */
void objcMsg_currentCalendar(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentCalendar");
  return;
}

/* ---- 0x2cac0  objcMsg_currentCityID ---- */
void objcMsg_currentCityID(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentCityID");
  return;
}

/* ---- 0x2cae0  objcMsg_currentCountdowns ---- */
void objcMsg_currentCountdowns(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentCountdowns");
  return;
}

/* ---- 0x2cb00  objcMsg_currentDevice ---- */
void objcMsg_currentDevice(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentDevice");
  return;
}

/* ---- 0x2cb20  objcMsg_currentIPAddress ---- */
void objcMsg_currentIPAddress(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentIPAddress");
  return;
}

/* ---- 0x2cb40  objcMsg_currentLocale ---- */
void objcMsg_currentLocale(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentLocale");
  return;
}

/* ---- 0x2cb60  objcMsg_currentTempText ---- */
void objcMsg_currentTempText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"currentTempText");
  return;
}

/* ---- 0x2cb80  objcMsg_dailyForecasts ---- */
void objcMsg_dailyForecasts(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dailyForecasts");
  return;
}

/* ---- 0x2cba0  objcMsg_dataTaskWithRequest_completionHandler_ ---- */
void objcMsg_dataTaskWithRequest_completionHandler_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dataTaskWithRequest:completionHandler:");
  return;
}

/* ---- 0x2cbc0  objcMsg_dataUsingEncoding_ ---- */
void objcMsg_dataUsingEncoding_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002cbd0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dataUsingEncoding:");
  return;
}

/* ---- 0x2cbe0  objcMsg_dataWithContentsOfFile_ ---- */
void objcMsg_dataWithContentsOfFile_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dataWithContentsOfFile:");
  return;
}

/* ---- 0x2cc00  objcMsg_dataWithPropertyList_format_options_error_ ---- */
void objcMsg_dataWithPropertyList_format_options_error_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dataWithPropertyList:format:options:error:");
  return;
}

/* ---- 0x2cc20  objcMsg_date ---- */
void objcMsg_date(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"date");
  return;
}

/* ---- 0x2cc40  objcMsg_dateByAddingUnit_value_toDate_options_ ---- */
void objcMsg_dateByAddingUnit_value_toDate_options_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dateByAddingUnit:value:toDate:options:");
  return;
}

/* ---- 0x2cc60  objcMsg_dateFormatFromTemplate_options_locale_ ---- */
void objcMsg_dateFormatFromTemplate_options_locale_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dateFormatFromTemplate:options:locale:");
  return;
}

/* ---- 0x2cc80  objcMsg_dateFormatter ---- */
void objcMsg_dateFormatter(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dateFormatter");
  return;
}

/* ---- 0x2cca0  objcMsg_dateFromString_ ---- */
void objcMsg_dateFromString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dateFromString:");
  return;
}

/* ---- 0x2ccc0  objcMsg_dateLabel ---- */
void objcMsg_dateLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dateLabel");
  return;
}

/* ---- 0x2cce0  objcMsg_dateLineForDate_ ---- */
void objcMsg_dateLineForDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dateLineForDate:");
  return;
}

/* ---- 0x2cd00  objcMsg_day ---- */
void objcMsg_day(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"day");
  return;
}

/* ---- 0x2cd20  objcMsg_defaultCenter ---- */
void objcMsg_defaultCenter(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"defaultCenter");
  return;
}

/* ---- 0x2cd40  objcMsg_defaultManager ---- */
void objcMsg_defaultManager(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"defaultManager");
  return;
}

/* ---- 0x2cd60  objcMsg_deferredGeneration ---- */
void objcMsg_deferredGeneration(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"deferredGeneration");
  return;
}

/* ---- 0x2cd80  objcMsg_detail ---- */
void objcMsg_detail(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"detail");
  return;
}

/* ---- 0x2cda0  objcMsg_di_attributedTextForIndex_ ---- */
void objcMsg_di_attributedTextForIndex_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"di_attributedTextForIndex:");
  return;
}

/* ---- 0x2cdc0  objcMsg_di_commonInit ---- */
void objcMsg_di_commonInit(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"di_commonInit");
  return;
}

/* ---- 0x2cde0  objcMsg_di_layoutRowAtY_width_icon_title_value_ ---- */
void objcMsg_di_layoutRowAtY_width_icon_title_value_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"di_layoutRowAtY:width:icon:title:value:");
  return;
}

/* ---- 0x2ce00  objcMsg_di_makeLabel ---- */
void objcMsg_di_makeLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"di_makeLabel");
  return;
}

/* ---- 0x2ce20  objcMsg_dictionary ---- */
void objcMsg_dictionary(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dictionary");
  return;
}

/* ---- 0x2ce40  objcMsg_dictionaryWithCapacity_ ---- */
void objcMsg_dictionaryWithCapacity_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dictionaryWithCapacity:");
  return;
}

/* ---- 0x2ce60  objcMsg_dictionaryWithObject_forKey_ ---- */
void objcMsg_dictionaryWithObject_forKey_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dictionaryWithObject:forKey:");
  return;
}

/* ---- 0x2ce80  objcMsg_dictionaryWithObjects_forKeys_count_ ---- */
void objcMsg_dictionaryWithObjects_forKeys_count_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dictionaryWithObjects:forKeys:count:");
  return;
}

/* ---- 0x2cea0  objcMsg_dictionaryWithObjectsAndKeys_ ---- */
void objcMsg_dictionaryWithObjectsAndKeys_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dictionaryWithObjectsAndKeys:");
  return;
}

/* ---- 0x2cec0  objcMsg_dismissAnimatedWithCompletion_ ---- */
void objcMsg_dismissAnimatedWithCompletion_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"dismissAnimatedWithCompletion:");
  return;
}

/* ---- 0x2cee0  objcMsg_doubleValue ---- */
void objcMsg_doubleValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"doubleValue");
  return;
}

/* ---- 0x2cf00  objcMsg_drawAtPoint_ ---- */
void objcMsg_drawAtPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"drawAtPoint:");
  return;
}

/* ---- 0x2cf20  objcMsg_drawInRect_ ---- */
void objcMsg_drawInRect_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"drawInRect:");
  return;
}

/* ---- 0x2cf40  objcMsg_effectWithStyle_ ---- */
void objcMsg_effectWithStyle_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"effectWithStyle:");
  return;
}

/* ---- 0x2cf60  objcMsg_emitWithUpload_download_ ---- */
void objcMsg_emitWithUpload_download_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"emitWithUpload:download:");
  return;
}

/* ---- 0x2cf80  objcMsg_enabled ---- */
void objcMsg_enabled(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"enabled");
  return;
}

/* ---- 0x2cfa0  objcMsg_end ---- */
void objcMsg_end(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"end");
  return;
}

/* ---- 0x2cfc0  objcMsg_ensureCaiyunSession ---- */
void objcMsg_ensureCaiyunSession(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ensureCaiyunSession");
  return;
}

/* ---- 0x2cfe0  objcMsg_enumerateKeysAndObjectsUsingBlock_ ---- */
void objcMsg_enumerateKeysAndObjectsUsingBlock_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"enumerateKeysAndObjectsUsingBlock:");
  return;
}

/* ---- 0x2d000  objcMsg_ephemeralSessionConfiguration ---- */
void objcMsg_ephemeralSessionConfiguration(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ephemeralSessionConfiguration");
  return;
}

/* ---- 0x2d020  objcMsg_failureCount ---- */
void objcMsg_failureCount(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"failureCount");
  return;
}

/* ---- 0x2d040  objcMsg_fetchFallbackYear_generation_sourceIndex_completion_ ---- */
void objcMsg_fetchFallbackYear_generation_sourceIndex_completion_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"fetchFallbackYear:generation:sourceIndex:completion:");
  return;
}

/* ---- 0x2d060  objcMsg_fetchGeneration ---- */
void objcMsg_fetchGeneration(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fetchGeneration");
  return;
}

/* ---- 0x2d080  objcMsg_fetchInFlight ---- */
void objcMsg_fetchInFlight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fetchInFlight");
  return;
}

/* ---- 0x2d0a0  objcMsg_fileExistsAtPath_ ---- */
void objcMsg_fileExistsAtPath_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fileExistsAtPath:");
  return;
}

/* ---- 0x2d0c0  objcMsg_fileHandleForWritingAtPath_ ---- */
void objcMsg_fileHandleForWritingAtPath_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002d0d0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fileHandleForWritingAtPath:");
  return;
}

/* ---- 0x2d0e0  objcMsg_fileURLWithPath_ ---- */
void objcMsg_fileURLWithPath_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fileURLWithPath:");
  return;
}

/* ---- 0x2d100  objcMsg_fill ---- */
void objcMsg_fill(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fill");
  return;
}

/* ---- 0x2d120  objcMsg_firstObject ---- */
void objcMsg_firstObject(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"firstObject");
  return;
}

/* ---- 0x2d140  objcMsg_fixedCoordinateSpace ---- */
void objcMsg_fixedCoordinateSpace(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"fixedCoordinateSpace");
  return;
}

/* ---- 0x2d160  objcMsg_font ---- */
void objcMsg_font(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"font");
  return;
}

/* ---- 0x2d180  objcMsg_forecastSeparator ---- */
void objcMsg_forecastSeparator(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"forecastSeparator");
  return;
}

/* ---- 0x2d1a0  objcMsg_frame ---- */
void objcMsg_frame(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"frame");
  return;
}

/* ---- 0x2d1c0  objcMsg_generalPasteboard ---- */
void objcMsg_generalPasteboard(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"generalPasteboard");
  return;
}

/* ---- 0x2d1e0  objcMsg_generation ---- */
void objcMsg_generation(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"generation");
  return;
}

/* ---- 0x2d200  objcMsg_geocodeAddressString_inRegion_preferredLocale_completionHandler_ ---- */
void objcMsg_geocodeAddressString_inRegion_preferredLocale_completionHandler_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"geocodeAddressString:inRegion:preferredLocale:completionHandler:");
  return;
}

/* ---- 0x2d220  objcMsg_geocodeAndRefreshCity_reason_ ---- */
void objcMsg_geocodeAndRefreshCity_reason_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"geocodeAndRefreshCity:reason:");
  return;
}

/* ---- 0x2d240  objcMsg_geocodeInFlight ---- */
void objcMsg_geocodeInFlight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"geocodeInFlight");
  return;
}

/* ---- 0x2d260  objcMsg_geocoder ---- */
void objcMsg_geocoder(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"geocoder");
  return;
}

/* ---- 0x2d280  objcMsg_gestureRecognizers ---- */
void objcMsg_gestureRecognizers(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002d290. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"gestureRecognizers");
  return;
}

/* ---- 0x2d2a0  objcMsg_gradient ---- */
void objcMsg_gradient(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"gradient");
  return;
}

/* ---- 0x2d2c0  objcMsg_handleNetworkReachable_ ---- */
void objcMsg_handleNetworkReachable_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"handleNetworkReachable:");
  return;
}

/* ---- 0x2d2e0  objcMsg_handleRefreshFailure ---- */
void objcMsg_handleRefreshFailure(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"handleRefreshFailure");
  return;
}

/* ---- 0x2d300  objcMsg_handleTapAtLocalPoint_ ---- */
void objcMsg_handleTapAtLocalPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"handleTapAtLocalPoint:");
  return;
}

/* ---- 0x2d320  objcMsg_handleTimeOrLocaleChange ---- */
void objcMsg_handleTimeOrLocaleChange(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"handleTimeOrLocaleChange");
  return;
}

/* ---- 0x2d340  objcMsg_hasData ---- */
void objcMsg_hasData(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"hasData");
  return;
}

/* ---- 0x2d360  objcMsg_hasPrefix_ ---- */
void objcMsg_hasPrefix_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"hasPrefix:");
  return;
}

/* ---- 0x2d380  objcMsg_hasPrevCPUTicks ---- */
void objcMsg_hasPrevCPUTicks(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"hasPrevCPUTicks");
  return;
}

/* ---- 0x2d3a0  objcMsg_hasSuffix_ ---- */
void objcMsg_hasSuffix_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"hasSuffix:");
  return;
}

/* ---- 0x2d3c0  objcMsg_hasValidIP ---- */
void objcMsg_hasValidIP(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"hasValidIP");
  return;
}

/* ---- 0x2d3e0  objcMsg_hasValidNetworkIP ---- */
void objcMsg_hasValidNetworkIP(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"hasValidNetworkIP");
  return;
}

/* ---- 0x2d400  objcMsg_headerStyle ---- */
void objcMsg_headerStyle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"headerStyle");
  return;
}

/* ---- 0x2d420  objcMsg_highLowText ---- */
void objcMsg_highLowText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"highLowText");
  return;
}

/* ---- 0x2d440  objcMsg_highText ---- */
void objcMsg_highText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"highText");
  return;
}

/* ---- 0x2d460  objcMsg_highValue ---- */
void objcMsg_highValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"highValue");
  return;
}

/* ---- 0x2d480  objcMsg_holidayCountdowns ---- */
void objcMsg_holidayCountdowns(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"holidayCountdowns");
  return;
}

/* ---- 0x2d4a0  objcMsg_holidayExtraHeight ---- */
void objcMsg_holidayExtraHeight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"holidayExtraHeight");
  return;
}

/* ---- 0x2d4c0  objcMsg_holidayLoading ---- */
void objcMsg_holidayLoading(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"holidayLoading");
  return;
}

/* ---- 0x2d4e0  objcMsg_holidayPill ---- */
void objcMsg_holidayPill(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"holidayPill");
  return;
}

/* ---- 0x2d500  objcMsg_holidayRowCount ---- */
void objcMsg_holidayRowCount(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"holidayRowCount");
  return;
}

/* ---- 0x2d520  objcMsg_holidayRowsForCountdowns_loading_ ---- */
void objcMsg_holidayRowsForCountdowns_loading_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"holidayRowsForCountdowns:loading:");
  return;
}

/* ---- 0x2d540  objcMsg_icon ---- */
void objcMsg_icon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"icon");
  return;
}

/* ---- 0x2d560  objcMsg_image ---- */
void objcMsg_image(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"image");
  return;
}

/* ---- 0x2d580  objcMsg_imageWithActions_ ---- */
void objcMsg_imageWithActions_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"imageWithActions:");
  return;
}

/* ---- 0x2d5a0  objcMsg_imageWithRenderingMode_ ---- */
void objcMsg_imageWithRenderingMode_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"imageWithRenderingMode:");
  return;
}

/* ---- 0x2d5c0  objcMsg_impactOccurred ---- */
void objcMsg_impactOccurred(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"impactOccurred");
  return;
}

/* ---- 0x2d5e0  objcMsg_initWithBytes_length_encoding_ ---- */
void objcMsg_initWithBytes_length_encoding_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithBytes:length:encoding:");
  return;
}

/* ---- 0x2d600  objcMsg_initWithCalendarIdentifier_ ---- */
void objcMsg_initWithCalendarIdentifier_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithCalendarIdentifier:");
  return;
}

/* ---- 0x2d620  objcMsg_initWithData_encoding_ ---- */
void objcMsg_initWithData_encoding_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithData:encoding:");
  return;
}

/* ---- 0x2d640  objcMsg_initWithEffect_ ---- */
void objcMsg_initWithEffect_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithEffect:");
  return;
}

/* ---- 0x2d660  objcMsg_initWithFrame_ ---- */
void objcMsg_initWithFrame_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithFrame:");
  return;
}

/* ---- 0x2d680  objcMsg_initWithLatitude_longitude_ ---- */
void objcMsg_initWithLatitude_longitude_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithLatitude:longitude:");
  return;
}

/* ---- 0x2d6a0  objcMsg_initWithSize_format_ ---- */
void objcMsg_initWithSize_format_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithSize:format:");
  return;
}

/* ---- 0x2d6c0  objcMsg_initWithString_attributes_ ---- */
void objcMsg_initWithString_attributes_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithString:attributes:");
  return;
}

/* ---- 0x2d6e0  objcMsg_initWithStyle_ ---- */
void objcMsg_initWithStyle_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithStyle:");
  return;
}

/* ---- 0x2d700  objcMsg_initWithTarget_action_ ---- */
void objcMsg_initWithTarget_action_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithTarget:action:");
  return;
}

/* ---- 0x2d720  objcMsg_initWithUpdateBlock_ ---- */
void objcMsg_initWithUpdateBlock_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithUpdateBlock:");
  return;
}

/* ---- 0x2d740  objcMsg_initWithWindowScene_ ---- */
void objcMsg_initWithWindowScene_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"initWithWindowScene:");
  return;
}

/* ---- 0x2d760  objcMsg_instancesRespondToSelector_ ---- */
void objcMsg_instancesRespondToSelector_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"instancesRespondToSelector:");
  return;
}

/* ---- 0x2d780  objcMsg_integerValue ---- */
void objcMsg_integerValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"integerValue");
  return;
}

/* ---- 0x2d7a0  objcMsg_invalidateAndCancel ---- */
void objcMsg_invalidateAndCancel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"invalidateAndCancel");
  return;
}

/* ---- 0x2d7c0  objcMsg_ipCopyGeneration ---- */
void objcMsg_ipCopyGeneration(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ipCopyGeneration");
  return;
}

/* ---- 0x2d7e0  objcMsg_ipIcon ---- */
void objcMsg_ipIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ipIcon");
  return;
}

/* ---- 0x2d800  objcMsg_ipRowRect ---- */
void objcMsg_ipRowRect(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ipRowRect");
  return;
}

/* ---- 0x2d820  objcMsg_ipTitle ---- */
void objcMsg_ipTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ipTitle");
  return;
}

/* ---- 0x2d840  objcMsg_ipValue ---- */
void objcMsg_ipValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"ipValue");
  return;
}

/* ---- 0x2d860  objcMsg_isAtEnd ---- */
void objcMsg_isAtEnd(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isAtEnd");
  return;
}

/* ---- 0x2d880  objcMsg_isDescendantOfView_ ---- */
void objcMsg_isDescendantOfView_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isDescendantOfView:");
  return;
}

/* ---- 0x2d8a0  objcMsg_isEqualToDate_ ---- */
void objcMsg_isEqualToDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isEqualToDate:");
  return;
}

/* ---- 0x2d8c0  objcMsg_isEqualToString_ ---- */
void objcMsg_isEqualToString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isEqualToString:");
  return;
}

/* ---- 0x2d8e0  objcMsg_isExternalConnected ---- */
void objcMsg_isExternalConnected(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isExternalConnected");
  return;
}

/* ---- 0x2d900  objcMsg_isFetching ---- */
void objcMsg_isFetching(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isFetching");
  return;
}

/* ---- 0x2d920  objcMsg_isGeocoding ---- */
void objcMsg_isGeocoding(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isGeocoding");
  return;
}

/* ---- 0x2d940  objcMsg_isHidden ---- */
void objcMsg_isHidden(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isHidden");
  return;
}

/* ---- 0x2d960  objcMsg_isLeapMonth ---- */
void objcMsg_isLeapMonth(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isLeapMonth");
  return;
}

/* ---- 0x2d980  objcMsg_isLowPowerModeEnabled ---- */
void objcMsg_isLowPowerModeEnabled(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isLowPowerModeEnabled");
  return;
}

/* ---- 0x2d9a0  objcMsg_isMainThread ---- */
void objcMsg_isMainThread(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"isMainThread");
  return;
}

/* ---- 0x2d9c0  objcMsg_items ---- */
void objcMsg_items(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"items");
  return;
}

/* ---- 0x2d9e0  objcMsg_labelColor ---- */
void objcMsg_labelColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"labelColor");
  return;
}

/* ---- 0x2da00  objcMsg_lastAttemptDate ---- */
void objcMsg_lastAttemptDate(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastAttemptDate");
  return;
}

/* ---- 0x2da20  objcMsg_lastBatteryLevel ---- */
void objcMsg_lastBatteryLevel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastBatteryLevel");
  return;
}

/* ---- 0x2da40  objcMsg_lastCPUUsagePercent ---- */
void objcMsg_lastCPUUsagePercent(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastCPUUsagePercent");
  return;
}

/* ---- 0x2da60  objcMsg_lastConfiguredCityKey ---- */
void objcMsg_lastConfiguredCityKey(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastConfiguredCityKey");
  return;
}

/* ---- 0x2da80  objcMsg_lastConfiguredToken ---- */
void objcMsg_lastConfiguredToken(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastConfiguredToken");
  return;
}

/* ---- 0x2daa0  objcMsg_lastDateLine ---- */
void objcMsg_lastDateLine(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastDateLine");
  return;
}

/* ---- 0x2dac0  objcMsg_lastLunar ---- */
void objcMsg_lastLunar(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastLunar");
  return;
}

/* ---- 0x2dae0  objcMsg_lastObject ---- */
void objcMsg_lastObject(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastObject");
  return;
}

/* ---- 0x2db00  objcMsg_lastStatusText ---- */
void objcMsg_lastStatusText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastStatusText");
  return;
}

/* ---- 0x2db20  objcMsg_lastSuccessDate ---- */
void objcMsg_lastSuccessDate(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastSuccessDate");
  return;
}

/* ---- 0x2db40  objcMsg_lastTimeLine ---- */
void objcMsg_lastTimeLine(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lastTimeLine");
  return;
}

/* ---- 0x2db60  objcMsg_latestSnapshot ---- */
void objcMsg_latestSnapshot(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"latestSnapshot");
  return;
}

/* ---- 0x2db80  objcMsg_layer ---- */
void objcMsg_layer(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"layer");
  return;
}

/* ---- 0x2dba0  objcMsg_layoutIfNeeded ---- */
void objcMsg_layoutIfNeeded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"layoutIfNeeded");
  return;
}

/* ---- 0x2dbc0  objcMsg_layoutWeatherContentWithTop_contentWidth_ ---- */
void objcMsg_layoutWeatherContentWithTop_contentWidth_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"layoutWeatherContentWithTop:contentWidth:");
  return;
}

/* ---- 0x2dbe0  objcMsg_leftLabels ---- */
void objcMsg_leftLabels(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"leftLabels");
  return;
}

/* ---- 0x2dc00  objcMsg_length ---- */
void objcMsg_length(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"length");
  return;
}

/* ---- 0x2dc20  objcMsg_lineHeight ---- */
void objcMsg_lineHeight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lineHeight");
  return;
}

/* ---- 0x2dc40  objcMsg_loadCityCoordCacheIfNeeded ---- */
void objcMsg_loadCityCoordCacheIfNeeded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"loadCityCoordCacheIfNeeded");
  return;
}

/* ---- 0x2dc60  objcMsg_loadStateIfNeeded ---- */
void objcMsg_loadStateIfNeeded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"loadStateIfNeeded");
  return;
}

/* ---- 0x2dc80  objcMsg_loading ---- */
void objcMsg_loading(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"loading");
  return;
}

/* ---- 0x2dca0  objcMsg_localTimeZone ---- */
void objcMsg_localTimeZone(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"localTimeZone");
  return;
}

/* ---- 0x2dcc0  objcMsg_localeWithLocaleIdentifier_ ---- */
void objcMsg_localeWithLocaleIdentifier_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"localeWithLocaleIdentifier:");
  return;
}

/* ---- 0x2dce0  objcMsg_localizedCompare_ ---- */
void objcMsg_localizedCompare_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"localizedCompare:");
  return;
}

/* ---- 0x2dd00  objcMsg_localizedDescription ---- */
void objcMsg_localizedDescription(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"localizedDescription");
  return;
}

/* ---- 0x2dd20  objcMsg_location ---- */
void objcMsg_location(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"location");
  return;
}

/* ---- 0x2dd40  objcMsg_locationInView_ ---- */
void objcMsg_locationInView_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"locationInView:");
  return;
}

/* ---- 0x2dd60  objcMsg_locationPinView ---- */
void objcMsg_locationPinView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"locationPinView");
  return;
}

/* ---- 0x2dd80  objcMsg_lockedOrBlanked ---- */
void objcMsg_lockedOrBlanked(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lockedOrBlanked");
  return;
}

/* ---- 0x2dda0  objcMsg_loggedBaselineOnce ---- */
void objcMsg_loggedBaselineOnce(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"loggedBaselineOnce");
  return;
}

/* ---- 0x2ddc0  objcMsg_longLongValue ---- */
void objcMsg_longLongValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"longLongValue");
  return;
}

/* ---- 0x2dde0  objcMsg_lowText ---- */
void objcMsg_lowText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lowText");
  return;
}

/* ---- 0x2de00  objcMsg_lowValue ---- */
void objcMsg_lowValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lowValue");
  return;
}

/* ---- 0x2de20  objcMsg_lowercaseString ---- */
void objcMsg_lowercaseString(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"lowercaseString");
  return;
}

/* ---- 0x2de40  objcMsg_mainBundle ---- */
void objcMsg_mainBundle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"mainBundle");
  return;
}

/* ---- 0x2de60  objcMsg_mainQueue ---- */
void objcMsg_mainQueue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"mainQueue");
  return;
}

/* ---- 0x2de80  objcMsg_mainScreen ---- */
void objcMsg_mainScreen(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"mainScreen");
  return;
}

/* ---- 0x2dea0  objcMsg_maxCPUMHz ---- */
void objcMsg_maxCPUMHz(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"maxCPUMHz");
  return;
}

/* ---- 0x2dec0  objcMsg_memIcon ---- */
void objcMsg_memIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"memIcon");
  return;
}

/* ---- 0x2dee0  objcMsg_memTitle ---- */
void objcMsg_memTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"memTitle");
  return;
}

/* ---- 0x2df00  objcMsg_memValue ---- */
void objcMsg_memValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"memValue");
  return;
}

/* ---- 0x2df20  objcMsg_memoryText ---- */
void objcMsg_memoryText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"memoryText");
  return;
}

/* ---- 0x2df40  objcMsg_monospacedDigitSystemFontOfSize_weight_ ---- */
void objcMsg_monospacedDigitSystemFontOfSize_weight_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"monospacedDigitSystemFontOfSize:weight:");
  return;
}

/* ---- 0x2df60  objcMsg_month ---- */
void objcMsg_month(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"month");
  return;
}

/* ---- 0x2df80  objcMsg_moveToPoint_ ---- */
void objcMsg_moveToPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"moveToPoint:");
  return;
}

/* ---- 0x2dfa0  objcMsg_mutableCopy ---- */
void objcMsg_mutableCopy(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"mutableCopy");
  return;
}

/* ---- 0x2dfc0  objcMsg_mutableETags ---- */
void objcMsg_mutableETags(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002dfd0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"mutableETags");
  return;
}

/* ---- 0x2dfe0  objcMsg_name ---- */
void objcMsg_name(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"name");
  return;
}

/* ---- 0x2e000  objcMsg_networkIPText ---- */
void objcMsg_networkIPText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"networkIPText");
  return;
}

/* ---- 0x2e020  objcMsg_networkReachable ---- */
void objcMsg_networkReachable(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"networkReachable");
  return;
}

/* ---- 0x2e040  objcMsg_networkSpeedEnabled ---- */
void objcMsg_networkSpeedEnabled(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"networkSpeedEnabled");
  return;
}

/* ---- 0x2e060  objcMsg_networkSpeedVisible ---- */
void objcMsg_networkSpeedVisible(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"networkSpeedVisible");
  return;
}

/* ---- 0x2e080  objcMsg_networkUsableNow ---- */
void objcMsg_networkUsableNow(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"networkUsableNow");
  return;
}

/* ---- 0x2e0a0  objcMsg_nextRetryAt ---- */
void objcMsg_nextRetryAt(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"nextRetryAt");
  return;
}

/* ---- 0x2e0c0  objcMsg_numberWithDouble_ ---- */
void objcMsg_numberWithDouble_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"numberWithDouble:");
  return;
}

/* ---- 0x2e0e0  objcMsg_numberWithInteger_ ---- */
void objcMsg_numberWithInteger_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"numberWithInteger:");
  return;
}

/* ---- 0x2e100  objcMsg_objectAtIndexedSubscript_ ---- */
void objcMsg_objectAtIndexedSubscript_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"objectAtIndexedSubscript:");
  return;
}

/* ---- 0x2e120  objcMsg_objectForKeyedSubscript_ ---- */
void objcMsg_objectForKeyedSubscript_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"objectForKeyedSubscript:");
  return;
}

/* ---- 0x2e140  objcMsg_onAsyncUpdate ---- */
void objcMsg_onAsyncUpdate(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onAsyncUpdate");
  return;
}

/* ---- 0x2e160  objcMsg_onLayout ---- */
void objcMsg_onLayout(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onLayout");
  return;
}

/* ---- 0x2e180  objcMsg_onLoadingChanged ---- */
void objcMsg_onLoadingChanged(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onLoadingChanged");
  return;
}

/* ---- 0x2e1a0  objcMsg_onPreferredSizeChanged ---- */
void objcMsg_onPreferredSizeChanged(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onPreferredSizeChanged");
  return;
}

/* ---- 0x2e1c0  objcMsg_onSwipeUpDismiss ---- */
void objcMsg_onSwipeUpDismiss(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onSwipeUpDismiss");
  return;
}

/* ---- 0x2e1e0  objcMsg_onTapOutside ---- */
void objcMsg_onTapOutside(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onTapOutside");
  return;
}

/* ---- 0x2e200  objcMsg_onUpdate ---- */
void objcMsg_onUpdate(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"onUpdate");
  return;
}

/* ---- 0x2e220  objcMsg_overlay ---- */
void objcMsg_overlay(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"overlay");
  return;
}

/* ---- 0x2e240  objcMsg_passThroughOutsideBubble ---- */
void objcMsg_passThroughOutsideBubble(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"passThroughOutsideBubble");
  return;
}

/* ---- 0x2e260  objcMsg_percentText ---- */
void objcMsg_percentText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"percentText");
  return;
}

/* ---- 0x2e280  objcMsg_period_isInYear_ ---- */
void objcMsg_period_isInYear_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"period:isInYear:");
  return;
}

/* ---- 0x2e2a0  objcMsg_periods ---- */
void objcMsg_periods(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"periods");
  return;
}

/* ---- 0x2e2c0  objcMsg_periods_containYear_ ---- */
void objcMsg_periods_containYear_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"periods:containYear:");
  return;
}

/* ---- 0x2e2e0  objcMsg_phase ---- */
void objcMsg_phase(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002e2f0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"phase");
  return;
}

/* ---- 0x2e300  objcMsg_placeWithLeft_top_arrowCenterX_ ---- */
void objcMsg_placeWithLeft_top_arrowCenterX_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"placeWithLeft:top:arrowCenterX:");
  return;
}

/* ---- 0x2e320  objcMsg_pointInside_withEvent_ ---- */
void objcMsg_pointInside_withEvent_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"pointInside:withEvent:");
  return;
}

/* ---- 0x2e340  objcMsg_pointSize ---- */
void objcMsg_pointSize(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"pointSize");
  return;
}

/* ---- 0x2e360  objcMsg_populateNetworkIPInto_force_ ---- */
void objcMsg_populateNetworkIPInto_force_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"populateNetworkIPInto:force:");
  return;
}

/* ---- 0x2e380  objcMsg_populatePowerSourceInto_mask_ ---- */
void objcMsg_populatePowerSourceInto_mask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"populatePowerSourceInto:mask:");
  return;
}

/* ---- 0x2e3a0  objcMsg_populateThermalInto_ ---- */
void objcMsg_populateThermalInto_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"populateThermalInto:");
  return;
}

/* ---- 0x2e3c0  objcMsg_preferredFormat ---- */
void objcMsg_preferredFormat(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"preferredFormat");
  return;
}

/* ---- 0x2e3e0  objcMsg_preferredHeight ---- */
void objcMsg_preferredHeight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"preferredHeight");
  return;
}

/* ---- 0x2e400  objcMsg_preferredHeightForMask_chargingExpanded_btDeviceCount_ ---- */
void objcMsg_preferredHeightForMask_chargingExpanded_btDeviceCount_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"preferredHeightForMask:chargingExpanded:btDeviceCount:");
  return;
}

/* ---- 0x2e420  objcMsg_preferredSize ---- */
CGSize objcMsg_preferredSize(ID param_1,SEL param_2)

{
  CGSize CVar1;
  
  CVar1 = (CGSize)(*(code *)PTR__objc_msgSend_00050470)(param_1,"preferredSize");
  return CVar1;
}

/* ---- 0x2e440  objcMsg_presentAnimated ---- */
void objcMsg_presentAnimated(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"presentAnimated");
  return;
}

/* ---- 0x2e460  objcMsg_presentBubble_ ---- */
void objcMsg_presentBubble_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"presentBubble:");
  return;
}

/* ---- 0x2e480  objcMsg_prevCPUActive ---- */
void objcMsg_prevCPUActive(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"prevCPUActive");
  return;
}

/* ---- 0x2e4a0  objcMsg_prevCPUTotal ---- */
void objcMsg_prevCPUTotal(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"prevCPUTotal");
  return;
}

/* ---- 0x2e4c0  objcMsg_processInfo ---- */
void objcMsg_processInfo(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"processInfo");
  return;
}

/* ---- 0x2e4e0  objcMsg_propertyListWithData_options_format_error_ ---- */
void objcMsg_propertyListWithData_options_format_error_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"propertyListWithData:options:format:error:");
  return;
}

/* ---- 0x2e500  objcMsg_publishSnapshot_markSuccess_ ---- */
void objcMsg_publishSnapshot_markSuccess_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"publishSnapshot:markSuccess:");
  return;
}

/* ---- 0x2e520  objcMsg_publishStatusText_ ---- */
void objcMsg_publishStatusText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"publishStatusText:");
  return;
}

/* ---- 0x2e540  objcMsg_rangeOfString_ ---- */
void objcMsg_rangeOfString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"rangeOfString:");
  return;
}

/* ---- 0x2e560  objcMsg_rangeOfString_options_ ---- */
void objcMsg_rangeOfString_options_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"rangeOfString:options:");
  return;
}

/* ---- 0x2e580  objcMsg_rawWeatherIcon ---- */
void objcMsg_rawWeatherIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"rawWeatherIcon");
  return;
}

/* ---- 0x2e5a0  objcMsg_rebuildFormatters ---- */
void objcMsg_rebuildFormatters(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"rebuildFormatters");
  return;
}

/* ---- 0x2e5c0  objcMsg_refreshAQIBadgeVisibility ---- */
void objcMsg_refreshAQIBadgeVisibility(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshAQIBadgeVisibility");
  return;
}

/* ---- 0x2e5e0  objcMsg_refreshAppleWithLocation_locationName_cityID_ ---- */
void objcMsg_refreshAppleWithLocation_locationName_cityID_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshAppleWithLocation:locationName:cityID:");
  return;
}

/* ---- 0x2e600  objcMsg_refreshCaiyunWithLocation_locationName_cityID_ ---- */
void objcMsg_refreshCaiyunWithLocation_locationName_cityID_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshCaiyunWithLocation:locationName:cityID:");
  return;
}

/* ---- 0x2e620  objcMsg_refreshHolidayRows ---- */
void objcMsg_refreshHolidayRows(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshHolidayRows");
  return;
}

/* ---- 0x2e640  objcMsg_refreshIfNeededWithReason_ ---- */
void objcMsg_refreshIfNeededWithReason_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshIfNeededWithReason:");
  return;
}

/* ---- 0x2e660  objcMsg_refreshIfNeededWithReason_force_ ---- */
void objcMsg_refreshIfNeededWithReason_force_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshIfNeededWithReason:force:");
  return;
}

/* ---- 0x2e680  objcMsg_refreshInterval ---- */
void objcMsg_refreshInterval(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshInterval");
  return;
}

/* ---- 0x2e6a0  objcMsg_refreshMode ---- */
void objcMsg_refreshMode(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshMode");
  return;
}

/* ---- 0x2e6c0  objcMsg_refreshTimer ---- */
void objcMsg_refreshTimer(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshTimer");
  return;
}

/* ---- 0x2e6e0  objcMsg_refreshWeatherIconShadowsForDark_ ---- */
void objcMsg_refreshWeatherIconShadowsForDark_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshWeatherIconShadowsForDark:");
  return;
}

/* ---- 0x2e700  objcMsg_refreshWithLocation_locationName_cityID_ ---- */
void objcMsg_refreshWithLocation_locationName_cityID_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"refreshWithLocation:locationName:cityID:");
  return;
}

/* ---- 0x2e720  objcMsg_removeAllObjects ---- */
void objcMsg_removeAllObjects(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"removeAllObjects");
  return;
}

/* ---- 0x2e740  objcMsg_removeCharactersInString_ ---- */
void objcMsg_removeCharactersInString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"removeCharactersInString:");
  return;
}

/* ---- 0x2e760  objcMsg_removeFromSuperview ---- */
void objcMsg_removeFromSuperview(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"removeFromSuperview");
  return;
}

/* ---- 0x2e780  objcMsg_removeLastObject ---- */
void objcMsg_removeLastObject(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002e790. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"removeLastObject");
  return;
}

/* ---- 0x2e7a0  objcMsg_removeObserver_ ---- */
void objcMsg_removeObserver_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"removeObserver:");
  return;
}

/* ---- 0x2e7c0  objcMsg_replaceOccurrencesOfString_withString_options_range_ ---- */
void objcMsg_replaceOccurrencesOfString_withString_options_range_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"replaceOccurrencesOfString:withString:options:range:");
  return;
}

/* ---- 0x2e7e0  objcMsg_requestWithURL_accept_etag_ ---- */
void objcMsg_requestWithURL_accept_etag_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"requestWithURL:accept:etag:");
  return;
}

/* ---- 0x2e800  objcMsg_requestWithURL_cachePolicy_timeoutInterval_ ---- */
void objcMsg_requestWithURL_cachePolicy_timeoutInterval_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"requestWithURL:cachePolicy:timeoutInterval:");
  return;
}

/* ---- 0x2e820  objcMsg_requireGestureRecognizerToFail_ ---- */
void objcMsg_requireGestureRecognizerToFail_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002e830. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"requireGestureRecognizerToFail:");
  return;
}

/* ---- 0x2e840  objcMsg_resetSystemTimeZone ---- */
void objcMsg_resetSystemTimeZone(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"resetSystemTimeZone");
  return;
}

/* ---- 0x2e860  objcMsg_resourceValuesForKeys_error_ ---- */
void objcMsg_resourceValuesForKeys_error_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"resourceValuesForKeys:error:");
  return;
}

/* ---- 0x2e880  objcMsg_restartTimerIfAllowed ---- */
void objcMsg_restartTimerIfAllowed(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"restartTimerIfAllowed");
  return;
}

/* ---- 0x2e8a0  objcMsg_resume ---- */
void objcMsg_resume(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"resume");
  return;
}

/* ---- 0x2e8c0  objcMsg_retryAttempt ---- */
void objcMsg_retryAttempt(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"retryAttempt");
  return;
}

/* ---- 0x2e8e0  objcMsg_rightLabels ---- */
void objcMsg_rightLabels(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"rightLabels");
  return;
}

/* ---- 0x2e900  objcMsg_safeAreaInsets ---- */
void objcMsg_safeAreaInsets(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"safeAreaInsets");
  return;
}

/* ---- 0x2e920  objcMsg_sampleBluetoothDevices ---- */
void objcMsg_sampleBluetoothDevices(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleBluetoothDevices");
  return;
}

/* ---- 0x2e940  objcMsg_sampleCPUText ---- */
void objcMsg_sampleCPUText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleCPUText");
  return;
}

/* ---- 0x2e960  objcMsg_sampleCPUUsagePercent ---- */
void objcMsg_sampleCPUUsagePercent(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleCPUUsagePercent");
  return;
}

/* ---- 0x2e980  objcMsg_sampleMemoryText ---- */
void objcMsg_sampleMemoryText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleMemoryText");
  return;
}

/* ---- 0x2e9a0  objcMsg_sampleStorageTextWithForce_ ---- */
void objcMsg_sampleStorageTextWithForce_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleStorageTextWithForce:");
  return;
}

/* ---- 0x2e9c0  objcMsg_sampleUptimeText ---- */
void objcMsg_sampleUptimeText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleUptimeText");
  return;
}

/* ---- 0x2e9e0  objcMsg_sampleWithMask_forceStatic_ ---- */
void objcMsg_sampleWithMask_forceStatic_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sampleWithMask:forceStatic:");
  return;
}

/* ---- 0x2ea00  objcMsg_scale ---- */
void objcMsg_scale(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"scale");
  return;
}

/* ---- 0x2ea20  objcMsg_scanDouble_ ---- */
void objcMsg_scanDouble_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"scanDouble:");
  return;
}

/* ---- 0x2ea40  objcMsg_scanHexLongLong_ ---- */
void objcMsg_scanHexLongLong_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"scanHexLongLong:");
  return;
}

/* ---- 0x2ea60  objcMsg_scannerWithString_ ---- */
void objcMsg_scannerWithString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"scannerWithString:");
  return;
}

/* ---- 0x2ea80  objcMsg_scheduleRefreshAfter_reason_ ---- */
void objcMsg_scheduleRefreshAfter_reason_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"scheduleRefreshAfter:reason:");
  return;
}

/* ---- 0x2eaa0  objcMsg_screen ---- */
void objcMsg_screen(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"screen");
  return;
}

/* ---- 0x2eac0  objcMsg_screenBounds ---- */
void objcMsg_screenBounds(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"screenBounds");
  return;
}

/* ---- 0x2eae0  objcMsg_secondaryLabelColor ---- */
void objcMsg_secondaryLabelColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"secondaryLabelColor");
  return;
}

/* ---- 0x2eb00  objcMsg_seekToEndOfFile ---- */
void objcMsg_seekToEndOfFile(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002eb10. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"seekToEndOfFile");
  return;
}

/* ---- 0x2eb20  objcMsg_sepAfterBattery ---- */
void objcMsg_sepAfterBattery(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sepAfterBattery");
  return;
}

/* ---- 0x2eb40  objcMsg_sepAfterBluetooth ---- */
void objcMsg_sepAfterBluetooth(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sepAfterBluetooth");
  return;
}

/* ---- 0x2eb60  objcMsg_sepAfterCharging ---- */
void objcMsg_sepAfterCharging(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sepAfterCharging");
  return;
}

/* ---- 0x2eb80  objcMsg_sepTop ---- */
void objcMsg_sepTop(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sepTop");
  return;
}

/* ---- 0x2eba0  objcMsg_session ---- */
void objcMsg_session(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"session");
  return;
}

/* ---- 0x2ebc0  objcMsg_sessionWithConfiguration_ ---- */
void objcMsg_sessionWithConfiguration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sessionWithConfiguration:");
  return;
}

/* ---- 0x2ebe0  objcMsg_set ---- */
void objcMsg_set(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"set");
  return;
}

/* ---- 0x2ec00  objcMsg_setActiveCaiyunTask_ ---- */
void objcMsg_setActiveCaiyunTask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setActiveCaiyunTask:");
  return;
}

/* ---- 0x2ec20  objcMsg_setActiveMask_ ---- */
void objcMsg_setActiveMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setActiveMask:");
  return;
}

/* ---- 0x2ec40  objcMsg_setAdjustsFontSizeToFitWidth_ ---- */
void objcMsg_setAdjustsFontSizeToFitWidth_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAdjustsFontSizeToFitWidth:");
  return;
}

/* ---- 0x2ec60  objcMsg_setAlpha_ ---- */
void objcMsg_setAlpha_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAlpha:");
  return;
}

/* ---- 0x2ec80  objcMsg_setAnchorPoint_ ---- */
void objcMsg_setAnchorPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAnchorPoint:");
  return;
}

/* ---- 0x2eca0  objcMsg_setAqiColor_ ---- */
void objcMsg_setAqiColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAqiColor:");
  return;
}

/* ---- 0x2ecc0  objcMsg_setAqiText_ ---- */
void objcMsg_setAqiText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAqiText:");
  return;
}

/* ---- 0x2ece0  objcMsg_setArray_ ---- */
void objcMsg_setArray_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002ecf0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setArray:");
  return;
}

/* ---- 0x2ed00  objcMsg_setArrowCenterX_ ---- */
void objcMsg_setArrowCenterX_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setArrowCenterX:");
  return;
}

/* ---- 0x2ed20  objcMsg_setArrowX_ ---- */
void objcMsg_setArrowX_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setArrowX:");
  return;
}

/* ---- 0x2ed40  objcMsg_setAttributedText_ ---- */
void objcMsg_setAttributedText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAttributedText:");
  return;
}

/* ---- 0x2ed60  objcMsg_setAutoresizingMask_ ---- */
void objcMsg_setAutoresizingMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setAutoresizingMask:");
  return;
}

/* ---- 0x2ed80  objcMsg_setBackgroundColor_ ---- */
void objcMsg_setBackgroundColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBackgroundColor:");
  return;
}

/* ---- 0x2eda0  objcMsg_setBaseline_ ---- */
void objcMsg_setBaseline_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBaseline:");
  return;
}

/* ---- 0x2edc0  objcMsg_setBatteryCurrentText_ ---- */
void objcMsg_setBatteryCurrentText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryCurrentText:");
  return;
}

/* ---- 0x2ede0  objcMsg_setBatteryCycleText_ ---- */
void objcMsg_setBatteryCycleText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryCycleText:");
  return;
}

/* ---- 0x2ee00  objcMsg_setBatteryHealthText_ ---- */
void objcMsg_setBatteryHealthText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryHealthText:");
  return;
}

/* ---- 0x2ee20  objcMsg_setBatteryLevelPercent_ ---- */
void objcMsg_setBatteryLevelPercent_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryLevelPercent:");
  return;
}

/* ---- 0x2ee40  objcMsg_setBatteryLevelText_ ---- */
void objcMsg_setBatteryLevelText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryLevelText:");
  return;
}

/* ---- 0x2ee60  objcMsg_setBatteryRemainText_ ---- */
void objcMsg_setBatteryRemainText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryRemainText:");
  return;
}

/* ---- 0x2ee80  objcMsg_setBatteryTempText_ ---- */
void objcMsg_setBatteryTempText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBatteryTempText:");
  return;
}

/* ---- 0x2eea0  objcMsg_setBluetoothDevices_ ---- */
void objcMsg_setBluetoothDevices_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBluetoothDevices:");
  return;
}

/* ---- 0x2eec0  objcMsg_setBounds_ ---- */
void objcMsg_setBounds_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBounds:");
  return;
}

/* ---- 0x2eee0  objcMsg_setBtDeviceCount_ ---- */
void objcMsg_setBtDeviceCount_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBtDeviceCount:");
  return;
}

/* ---- 0x2ef00  objcMsg_setBubbleView_ ---- */
void objcMsg_setBubbleView_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBubbleView:");
  return;
}

/* ---- 0x2ef20  objcMsg_setBubbleVisible_ ---- */
void objcMsg_setBubbleVisible_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setBubbleVisible:");
  return;
}

/* ---- 0x2ef40  objcMsg_setCacheLoaded_ ---- */
void objcMsg_setCacheLoaded_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCacheLoaded:");
  return;
}

/* ---- 0x2ef60  objcMsg_setCachedDateLine_ ---- */
void objcMsg_setCachedDateLine_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedDateLine:");
  return;
}

/* ---- 0x2ef80  objcMsg_setCachedDateLineDay_ ---- */
void objcMsg_setCachedDateLineDay_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedDateLineDay:");
  return;
}

/* ---- 0x2efa0  objcMsg_setCachedHasValidIP_ ---- */
void objcMsg_setCachedHasValidIP_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedHasValidIP:");
  return;
}

/* ---- 0x2efc0  objcMsg_setCachedNetworkIPText_ ---- */
void objcMsg_setCachedNetworkIPText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedNetworkIPText:");
  return;
}

/* ---- 0x2efe0  objcMsg_setCachedPeriods_ ---- */
void objcMsg_setCachedPeriods_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedPeriods:");
  return;
}

/* ---- 0x2f000  objcMsg_setCachedStepsDayKey_ ---- */
void objcMsg_setCachedStepsDayKey_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002f010. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedStepsDayKey:");
  return;
}

/* ---- 0x2f020  objcMsg_setCachedStepsText_ ---- */
void objcMsg_setCachedStepsText_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002f030. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedStepsText:");
  return;
}

/* ---- 0x2f040  objcMsg_setCachedStepsUpdatedAt_ ---- */
void objcMsg_setCachedStepsUpdatedAt_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002f050. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedStepsUpdatedAt:");
  return;
}

/* ---- 0x2f060  objcMsg_setCachedStorageText_ ---- */
void objcMsg_setCachedStorageText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCachedStorageText:");
  return;
}

/* ---- 0x2f080  objcMsg_setCaiyunSession_ ---- */
void objcMsg_setCaiyunSession_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCaiyunSession:");
  return;
}

/* ---- 0x2f0a0  objcMsg_setCalendar_ ---- */
void objcMsg_setCalendar_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCalendar:");
  return;
}

/* ---- 0x2f0c0  objcMsg_setCancelsTouchesInView_ ---- */
void objcMsg_setCancelsTouchesInView_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCancelsTouchesInView:");
  return;
}

/* ---- 0x2f0e0  objcMsg_setCenter_ ---- */
void objcMsg_setCenter_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCenter:");
  return;
}

/* ---- 0x2f100  objcMsg_setChargingActualWattsText_ ---- */
void objcMsg_setChargingActualWattsText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setChargingActualWattsText:");
  return;
}

/* ---- 0x2f120  objcMsg_setChargingExpanded_ ---- */
void objcMsg_setChargingExpanded_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setChargingExpanded:");
  return;
}

/* ---- 0x2f140  objcMsg_setChargingModeText_ ---- */
void objcMsg_setChargingModeText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setChargingModeText:");
  return;
}

/* ---- 0x2f160  objcMsg_setChargingText_ ---- */
void objcMsg_setChargingText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setChargingText:");
  return;
}

/* ---- 0x2f180  objcMsg_setChargingVoltageText_ ---- */
void objcMsg_setChargingVoltageText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setChargingVoltageText:");
  return;
}

/* ---- 0x2f1a0  objcMsg_setCityCoordCache_ ---- */
void objcMsg_setCityCoordCache_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCityCoordCache:");
  return;
}

/* ---- 0x2f1c0  objcMsg_setCityCoordCacheLoaded_ ---- */
void objcMsg_setCityCoordCacheLoaded_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCityCoordCacheLoaded:");
  return;
}

/* ---- 0x2f1e0  objcMsg_setCityModel_ ---- */
void objcMsg_setCityModel_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCityModel:");
  return;
}

/* ---- 0x2f200  objcMsg_setClipsToBounds_ ---- */
void objcMsg_setClipsToBounds_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setClipsToBounds:");
  return;
}

/* ---- 0x2f220  objcMsg_setColors_ ---- */
void objcMsg_setColors_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setColors:");
  return;
}

/* ---- 0x2f240  objcMsg_setConditionIcon_ ---- */
void objcMsg_setConditionIcon_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setConditionIcon:");
  return;
}

/* ---- 0x2f260  objcMsg_setConditionText_ ---- */
void objcMsg_setConditionText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setConditionText:");
  return;
}

/* ---- 0x2f280  objcMsg_setContentMode_ ---- */
void objcMsg_setContentMode_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setContentMode:");
  return;
}

/* ---- 0x2f2a0  objcMsg_setContentsScale_ ---- */
void objcMsg_setContentsScale_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setContentsScale:");
  return;
}

/* ---- 0x2f2c0  objcMsg_setCornerCurve_ ---- */
void objcMsg_setCornerCurve_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCornerCurve:");
  return;
}

/* ---- 0x2f2e0  objcMsg_setCornerRadius_ ---- */
void objcMsg_setCornerRadius_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCornerRadius:");
  return;
}

/* ---- 0x2f300  objcMsg_setCountdowns_loading_ ---- */
void objcMsg_setCountdowns_loading_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCountdowns:loading:");
  return;
}

/* ---- 0x2f320  objcMsg_setCpuText_ ---- */
void objcMsg_setCpuText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCpuText:");
  return;
}

/* ---- 0x2f340  objcMsg_setCurrentCityID_ ---- */
void objcMsg_setCurrentCityID_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCurrentCityID:");
  return;
}

/* ---- 0x2f360  objcMsg_setCurrentIPAddress_ ---- */
void objcMsg_setCurrentIPAddress_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCurrentIPAddress:");
  return;
}

/* ---- 0x2f380  objcMsg_setCurrentTempText_ ---- */
void objcMsg_setCurrentTempText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setCurrentTempText:");
  return;
}

/* ---- 0x2f3a0  objcMsg_setDailyForecasts_ ---- */
void objcMsg_setDailyForecasts_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDailyForecasts:");
  return;
}

/* ---- 0x2f3c0  objcMsg_setDateFormat_ ---- */
void objcMsg_setDateFormat_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDateFormat:");
  return;
}

/* ---- 0x2f3e0  objcMsg_setDateFormatter_ ---- */
void objcMsg_setDateFormatter_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDateFormatter:");
  return;
}

/* ---- 0x2f400  objcMsg_setDeferredGeneration_ ---- */
void objcMsg_setDeferredGeneration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDeferredGeneration:");
  return;
}

/* ---- 0x2f420  objcMsg_setDelegate_ ---- */
void objcMsg_setDelegate_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002f430. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDelegate:");
  return;
}

/* ---- 0x2f440  objcMsg_setDetail_ ---- */
void objcMsg_setDetail_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDetail:");
  return;
}

/* ---- 0x2f460  objcMsg_setDirection_ ---- */
void objcMsg_setDirection_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setDirection:");
  return;
}

/* ---- 0x2f480  objcMsg_setEffect_ ---- */
void objcMsg_setEffect_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setEffect:");
  return;
}

/* ---- 0x2f4a0  objcMsg_setEnabled_ ---- */
void objcMsg_setEnabled_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setEnabled:");
  return;
}

/* ---- 0x2f4c0  objcMsg_setEnd_ ---- */
void objcMsg_setEnd_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setEnd:");
  return;
}

/* ---- 0x2f4e0  objcMsg_setEndPoint_ ---- */
void objcMsg_setEndPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setEndPoint:");
  return;
}

/* ---- 0x2f500  objcMsg_setFailureCount_ ---- */
void objcMsg_setFailureCount_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFailureCount:");
  return;
}

/* ---- 0x2f520  objcMsg_setFetchGeneration_ ---- */
void objcMsg_setFetchGeneration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFetchGeneration:");
  return;
}

/* ---- 0x2f540  objcMsg_setFetchInFlight_ ---- */
void objcMsg_setFetchInFlight_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFetchInFlight:");
  return;
}

/* ---- 0x2f560  objcMsg_setFetching_ ---- */
void objcMsg_setFetching_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFetching:");
  return;
}

/* ---- 0x2f580  objcMsg_setFill ---- */
void objcMsg_setFill(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFill");
  return;
}

/* ---- 0x2f5a0  objcMsg_setFillColor_ ---- */
void objcMsg_setFillColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFillColor:");
  return;
}

/* ---- 0x2f5c0  objcMsg_setFont_ ---- */
void objcMsg_setFont_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFont:");
  return;
}

/* ---- 0x2f5e0  objcMsg_setForecastStripVisible_ ---- */
void objcMsg_setForecastStripVisible_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setForecastStripVisible:");
  return;
}

/* ---- 0x2f600  objcMsg_setFrame_ ---- */
void objcMsg_setFrame_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setFrame:");
  return;
}

/* ---- 0x2f620  objcMsg_setGeneration_ ---- */
void objcMsg_setGeneration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setGeneration:");
  return;
}

/* ---- 0x2f640  objcMsg_setGeocodeInFlight_ ---- */
void objcMsg_setGeocodeInFlight_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setGeocodeInFlight:");
  return;
}

/* ---- 0x2f660  objcMsg_setGeocoder_ ---- */
void objcMsg_setGeocoder_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setGeocoder:");
  return;
}

/* ---- 0x2f680  objcMsg_setHTTPCookieStorage_ ---- */
void objcMsg_setHTTPCookieStorage_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHTTPCookieStorage:");
  return;
}

/* ---- 0x2f6a0  objcMsg_setHTTPMaximumConnectionsPerHost_ ---- */
void objcMsg_setHTTPMaximumConnectionsPerHost_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHTTPMaximumConnectionsPerHost:");
  return;
}

/* ---- 0x2f6c0  objcMsg_setHTTPMethod_ ---- */
void objcMsg_setHTTPMethod_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHTTPMethod:");
  return;
}

/* ---- 0x2f6e0  objcMsg_setHasData_ ---- */
void objcMsg_setHasData_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHasData:");
  return;
}

/* ---- 0x2f700  objcMsg_setHasPrevCPUTicks_ ---- */
void objcMsg_setHasPrevCPUTicks_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHasPrevCPUTicks:");
  return;
}

/* ---- 0x2f720  objcMsg_setHasValidIP_ ---- */
void objcMsg_setHasValidIP_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHasValidIP:");
  return;
}

/* ---- 0x2f740  objcMsg_setHasValidNetworkIP_ ---- */
void objcMsg_setHasValidNetworkIP_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHasValidNetworkIP:");
  return;
}

/* ---- 0x2f760  objcMsg_setHeaderStyle_ ---- */
void objcMsg_setHeaderStyle_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHeaderStyle:");
  return;
}

/* ---- 0x2f780  objcMsg_setHidden_ ---- */
void objcMsg_setHidden_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHidden:");
  return;
}

/* ---- 0x2f7a0  objcMsg_setHighLowText_ ---- */
void objcMsg_setHighLowText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHighLowText:");
  return;
}

/* ---- 0x2f7c0  objcMsg_setHighText_ ---- */
void objcMsg_setHighText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHighText:");
  return;
}

/* ---- 0x2f7e0  objcMsg_setHighValue_ ---- */
void objcMsg_setHighValue_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHighValue:");
  return;
}

/* ---- 0x2f800  objcMsg_setHolidayCountdowns_ ---- */
void objcMsg_setHolidayCountdowns_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHolidayCountdowns:");
  return;
}

/* ---- 0x2f820  objcMsg_setHolidayLoading_ ---- */
void objcMsg_setHolidayLoading_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHolidayLoading:");
  return;
}

/* ---- 0x2f840  objcMsg_setHolidayRowCount_ ---- */
void objcMsg_setHolidayRowCount_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setHolidayRowCount:");
  return;
}

/* ---- 0x2f860  objcMsg_setIcon_ ---- */
void objcMsg_setIcon_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setIcon:");
  return;
}

/* ---- 0x2f880  objcMsg_setImage_ ---- */
void objcMsg_setImage_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setImage:");
  return;
}

/* ---- 0x2f8a0  objcMsg_setIpCopyGeneration_ ---- */
void objcMsg_setIpCopyGeneration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setIpCopyGeneration:");
  return;
}

/* ---- 0x2f8c0  objcMsg_setIpRowRect_ ---- */
void objcMsg_setIpRowRect_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setIpRowRect:");
  return;
}

/* ---- 0x2f8e0  objcMsg_setIsCharging_ ---- */
void objcMsg_setIsCharging_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setIsCharging:");
  return;
}

/* ---- 0x2f900  objcMsg_setIsExternalConnected_ ---- */
void objcMsg_setIsExternalConnected_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setIsExternalConnected:");
  return;
}

/* ---- 0x2f920  objcMsg_setItems_ ---- */
void objcMsg_setItems_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setItems:");
  return;
}

/* ---- 0x2f940  objcMsg_setLastAttemptDate_ ---- */
void objcMsg_setLastAttemptDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastAttemptDate:");
  return;
}

/* ---- 0x2f960  objcMsg_setLastBatteryLevel_ ---- */
void objcMsg_setLastBatteryLevel_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastBatteryLevel:");
  return;
}

/* ---- 0x2f980  objcMsg_setLastCPUUsagePercent_ ---- */
void objcMsg_setLastCPUUsagePercent_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastCPUUsagePercent:");
  return;
}

/* ---- 0x2f9a0  objcMsg_setLastConfiguredCityKey_ ---- */
void objcMsg_setLastConfiguredCityKey_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastConfiguredCityKey:");
  return;
}

/* ---- 0x2f9c0  objcMsg_setLastConfiguredToken_ ---- */
void objcMsg_setLastConfiguredToken_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastConfiguredToken:");
  return;
}

/* ---- 0x2f9e0  objcMsg_setLastDateLine_ ---- */
void objcMsg_setLastDateLine_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastDateLine:");
  return;
}

/* ---- 0x2fa00  objcMsg_setLastLunar_ ---- */
void objcMsg_setLastLunar_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastLunar:");
  return;
}

/* ---- 0x2fa20  objcMsg_setLastStatusText_ ---- */
void objcMsg_setLastStatusText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastStatusText:");
  return;
}

/* ---- 0x2fa40  objcMsg_setLastSuccessDate_ ---- */
void objcMsg_setLastSuccessDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastSuccessDate:");
  return;
}

/* ---- 0x2fa60  objcMsg_setLastTimeLine_ ---- */
void objcMsg_setLastTimeLine_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLastTimeLine:");
  return;
}

/* ---- 0x2fa80  objcMsg_setLatestSnapshot_ ---- */
void objcMsg_setLatestSnapshot_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLatestSnapshot:");
  return;
}

/* ---- 0x2faa0  objcMsg_setLineBreakMode_ ---- */
void objcMsg_setLineBreakMode_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLineBreakMode:");
  return;
}

/* ---- 0x2fac0  objcMsg_setLineCapStyle_ ---- */
void objcMsg_setLineCapStyle_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002fad0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLineCapStyle:");
  return;
}

/* ---- 0x2fae0  objcMsg_setLineJoinStyle_ ---- */
void objcMsg_setLineJoinStyle_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002faf0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLineJoinStyle:");
  return;
}

/* ---- 0x2fb00  objcMsg_setLineWidth_ ---- */
void objcMsg_setLineWidth_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002fb10. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLineWidth:");
  return;
}

/* ---- 0x2fb20  objcMsg_setLoading_ ---- */
void objcMsg_setLoading_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLoading:");
  return;
}

/* ---- 0x2fb40  objcMsg_setLocale_ ---- */
void objcMsg_setLocale_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLocale:");
  return;
}

/* ---- 0x2fb60  objcMsg_setLockedOrBlanked_ ---- */
void objcMsg_setLockedOrBlanked_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLockedOrBlanked:");
  return;
}

/* ---- 0x2fb80  objcMsg_setLoggedBaselineOnce_ ---- */
void objcMsg_setLoggedBaselineOnce_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLoggedBaselineOnce:");
  return;
}

/* ---- 0x2fba0  objcMsg_setLowText_ ---- */
void objcMsg_setLowText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLowText:");
  return;
}

/* ---- 0x2fbc0  objcMsg_setLowValue_ ---- */
void objcMsg_setLowValue_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setLowValue:");
  return;
}

/* ---- 0x2fbe0  objcMsg_setMask_ ---- */
void objcMsg_setMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setMask:");
  return;
}

/* ---- 0x2fc00  objcMsg_setMasksToBounds_ ---- */
void objcMsg_setMasksToBounds_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setMasksToBounds:");
  return;
}

/* ---- 0x2fc20  objcMsg_setMemoryText_ ---- */
void objcMsg_setMemoryText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setMemoryText:");
  return;
}

/* ---- 0x2fc40  objcMsg_setMinimumScaleFactor_ ---- */
void objcMsg_setMinimumScaleFactor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setMinimumScaleFactor:");
  return;
}

/* ---- 0x2fc60  objcMsg_setMultipleTouchEnabled_ ---- */
void objcMsg_setMultipleTouchEnabled_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002fc70. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setMultipleTouchEnabled:");
  return;
}

/* ---- 0x2fc80  objcMsg_setName_ ---- */
void objcMsg_setName_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setName:");
  return;
}

/* ---- 0x2fca0  objcMsg_setNeedsLayout ---- */
void objcMsg_setNeedsLayout(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNeedsLayout");
  return;
}

/* ---- 0x2fcc0  objcMsg_setNetworkIPText_ ---- */
void objcMsg_setNetworkIPText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNetworkIPText:");
  return;
}

/* ---- 0x2fce0  objcMsg_setNetworkReachable_ ---- */
void objcMsg_setNetworkReachable_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNetworkReachable:");
  return;
}

/* ---- 0x2fd00  objcMsg_setNetworkSpeedEnabled_ ---- */
void objcMsg_setNetworkSpeedEnabled_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNetworkSpeedEnabled:");
  return;
}

/* ---- 0x2fd20  objcMsg_setNetworkSpeedVisible_ ---- */
void objcMsg_setNetworkSpeedVisible_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNetworkSpeedVisible:");
  return;
}

/* ---- 0x2fd40  objcMsg_setNextRetryAt_ ---- */
void objcMsg_setNextRetryAt_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNextRetryAt:");
  return;
}

/* ---- 0x2fd60  objcMsg_setNumberOfTapsRequired_ ---- */
void objcMsg_setNumberOfTapsRequired_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x0002fd70. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNumberOfTapsRequired:");
  return;
}

/* ---- 0x2fd80  objcMsg_setNumberOfTouchesRequired_ ---- */
void objcMsg_setNumberOfTouchesRequired_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setNumberOfTouchesRequired:");
  return;
}

/* ---- 0x2fda0  objcMsg_setObject_forKeyedSubscript_ ---- */
void objcMsg_setObject_forKeyedSubscript_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setObject:forKeyedSubscript:");
  return;
}

/* ---- 0x2fdc0  objcMsg_setOnAsyncUpdate_ ---- */
void objcMsg_setOnAsyncUpdate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnAsyncUpdate:");
  return;
}

/* ---- 0x2fde0  objcMsg_setOnLayout_ ---- */
void objcMsg_setOnLayout_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnLayout:");
  return;
}

/* ---- 0x2fe00  objcMsg_setOnLoadingChanged_ ---- */
void objcMsg_setOnLoadingChanged_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnLoadingChanged:");
  return;
}

/* ---- 0x2fe20  objcMsg_setOnPreferredSizeChanged_ ---- */
void objcMsg_setOnPreferredSizeChanged_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnPreferredSizeChanged:");
  return;
}

/* ---- 0x2fe40  objcMsg_setOnSwipeUpDismiss_ ---- */
void objcMsg_setOnSwipeUpDismiss_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnSwipeUpDismiss:");
  return;
}

/* ---- 0x2fe60  objcMsg_setOnTapOutside_ ---- */
void objcMsg_setOnTapOutside_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnTapOutside:");
  return;
}

/* ---- 0x2fe80  objcMsg_setOnUpdate_ ---- */
void objcMsg_setOnUpdate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOnUpdate:");
  return;
}

/* ---- 0x2fea0  objcMsg_setOpaque_ ---- */
void objcMsg_setOpaque_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOpaque:");
  return;
}

/* ---- 0x2fec0  objcMsg_setOverlay_ ---- */
void objcMsg_setOverlay_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setOverlay:");
  return;
}

/* ---- 0x2fee0  objcMsg_setPassThroughOutsideBubble_ ---- */
void objcMsg_setPassThroughOutsideBubble_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setPassThroughOutsideBubble:");
  return;
}

/* ---- 0x2ff00  objcMsg_setPath_ ---- */
void objcMsg_setPath_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setPath:");
  return;
}

/* ---- 0x2ff20  objcMsg_setPercentText_ ---- */
void objcMsg_setPercentText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setPercentText:");
  return;
}

/* ---- 0x2ff40  objcMsg_setPosition_ ---- */
void objcMsg_setPosition_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setPosition:");
  return;
}

/* ---- 0x2ff60  objcMsg_setPrevCPUActive_ ---- */
void objcMsg_setPrevCPUActive_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setPrevCPUActive:");
  return;
}

/* ---- 0x2ff80  objcMsg_setPrevCPUTotal_ ---- */
void objcMsg_setPrevCPUTotal_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setPrevCPUTotal:");
  return;
}

/* ---- 0x2ffa0  objcMsg_setRawWeatherIcon_ ---- */
void objcMsg_setRawWeatherIcon_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setRawWeatherIcon:");
  return;
}

/* ---- 0x2ffc0  objcMsg_setRefreshInterval_ ---- */
void objcMsg_setRefreshInterval_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setRefreshInterval:");
  return;
}

/* ---- 0x2ffe0  objcMsg_setRefreshMode_ ---- */
void objcMsg_setRefreshMode_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setRefreshMode:");
  return;
}

/* ---- 0x30000  objcMsg_setRefreshTimer_ ---- */
void objcMsg_setRefreshTimer_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setRefreshTimer:");
  return;
}

/* ---- 0x30020  objcMsg_setRequestCachePolicy_ ---- */
void objcMsg_setRequestCachePolicy_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setRequestCachePolicy:");
  return;
}

/* ---- 0x30040  objcMsg_setRetryAttempt_ ---- */
void objcMsg_setRetryAttempt_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setRetryAttempt:");
  return;
}

/* ---- 0x30060  objcMsg_setScale_ ---- */
void objcMsg_setScale_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setScale:");
  return;
}

/* ---- 0x30080  objcMsg_setShadowColor_ ---- */
void objcMsg_setShadowColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShadowColor:");
  return;
}

/* ---- 0x300a0  objcMsg_setShadowDark_ ---- */
void objcMsg_setShadowDark_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShadowDark:");
  return;
}

/* ---- 0x300c0  objcMsg_setShadowOffset_ ---- */
void objcMsg_setShadowOffset_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShadowOffset:");
  return;
}

/* ---- 0x300e0  objcMsg_setShadowOpacity_ ---- */
void objcMsg_setShadowOpacity_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShadowOpacity:");
  return;
}

/* ---- 0x30100  objcMsg_setShadowPath_ ---- */
void objcMsg_setShadowPath_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShadowPath:");
  return;
}

/* ---- 0x30120  objcMsg_setShadowRadius_ ---- */
void objcMsg_setShadowRadius_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShadowRadius:");
  return;
}

/* ---- 0x30140  objcMsg_setShowingIPCopied_ ---- */
void objcMsg_setShowingIPCopied_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setShowingIPCopied:");
  return;
}

/* ---- 0x30160  objcMsg_setStart_ ---- */
void objcMsg_setStart_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStart:");
  return;
}

/* ---- 0x30180  objcMsg_setStartPoint_ ---- */
void objcMsg_setStartPoint_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStartPoint:");
  return;
}

/* ---- 0x301a0  objcMsg_setStarted_ ---- */
void objcMsg_setStarted_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStarted:");
  return;
}

/* ---- 0x301c0  objcMsg_setState_ ---- */
void objcMsg_setState_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setState:");
  return;
}

/* ---- 0x301e0  objcMsg_setStateLoaded_ ---- */
void objcMsg_setStateLoaded_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStateLoaded:");
  return;
}

/* ---- 0x30200  objcMsg_setStatusText_ ---- */
void objcMsg_setStatusText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStatusText:");
  return;
}

/* ---- 0x30220  objcMsg_setStepsFetching_ ---- */
void objcMsg_setStepsFetching_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStepsFetching:");
  return;
}

/* ---- 0x30240  objcMsg_setStepsText_ ---- */
void objcMsg_setStepsText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStepsText:");
  return;
}

/* ---- 0x30260  objcMsg_setStorageText_ ---- */
void objcMsg_setStorageText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStorageText:");
  return;
}

/* ---- 0x30280  objcMsg_setString_ ---- */
void objcMsg_setString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setString:");
  return;
}

/* ---- 0x302a0  objcMsg_setStroke ---- */
void objcMsg_setStroke(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x000302b0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setStroke");
  return;
}

/* ---- 0x302c0  objcMsg_setSystemToolsMask_ ---- */
void objcMsg_setSystemToolsMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setSystemToolsMask:");
  return;
}

/* ---- 0x302e0  objcMsg_setText_ ---- */
void objcMsg_setText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setText:");
  return;
}

/* ---- 0x30300  objcMsg_setTextAlignment_ ---- */
void objcMsg_setTextAlignment_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTextAlignment:");
  return;
}

/* ---- 0x30320  objcMsg_setTextColor_ ---- */
void objcMsg_setTextColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTextColor:");
  return;
}

/* ---- 0x30340  objcMsg_setThermalLevel_ ---- */
void objcMsg_setThermalLevel_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setThermalLevel:");
  return;
}

/* ---- 0x30360  objcMsg_setThermalText_ ---- */
void objcMsg_setThermalText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setThermalText:");
  return;
}

/* ---- 0x30380  objcMsg_setTimeFormatter_ ---- */
void objcMsg_setTimeFormatter_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTimeFormatter:");
  return;
}

/* ---- 0x303a0  objcMsg_setTimeZone_ ---- */
void objcMsg_setTimeZone_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTimeZone:");
  return;
}

/* ---- 0x303c0  objcMsg_setTimeoutIntervalForRequest_ ---- */
void objcMsg_setTimeoutIntervalForRequest_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTimeoutIntervalForRequest:");
  return;
}

/* ---- 0x303e0  objcMsg_setTimeoutIntervalForResource_ ---- */
void objcMsg_setTimeoutIntervalForResource_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTimeoutIntervalForResource:");
  return;
}

/* ---- 0x30400  objcMsg_setTimer_ ---- */
void objcMsg_setTimer_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTimer:");
  return;
}

/* ---- 0x30420  objcMsg_setTintColor_ ---- */
void objcMsg_setTintColor_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTintColor:");
  return;
}

/* ---- 0x30440  objcMsg_setToolsMask_ ---- */
void objcMsg_setToolsMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setToolsMask:");
  return;
}

/* ---- 0x30460  objcMsg_setTransform_ ---- */
void objcMsg_setTransform_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTransform:");
  return;
}

/* ---- 0x30480  objcMsg_setTrendText_ ---- */
void objcMsg_setTrendText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setTrendText:");
  return;
}

/* ---- 0x304a0  objcMsg_setURLCache_ ---- */
void objcMsg_setURLCache_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setURLCache:");
  return;
}

/* ---- 0x304c0  objcMsg_setUpdatedAt_ ---- */
void objcMsg_setUpdatedAt_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setUpdatedAt:");
  return;
}

/* ---- 0x304e0  objcMsg_setUptimeText_ ---- */
void objcMsg_setUptimeText_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setUptimeText:");
  return;
}

/* ---- 0x30500  objcMsg_setUserInteractionEnabled_ ---- */
void objcMsg_setUserInteractionEnabled_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setUserInteractionEnabled:");
  return;
}

/* ---- 0x30520  objcMsg_setValue_forHTTPHeaderField_ ---- */
void objcMsg_setValue_forHTTPHeaderField_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setValue:forHTTPHeaderField:");
  return;
}

/* ---- 0x30540  objcMsg_setWaitsForConnectivity_ ---- */
void objcMsg_setWaitsForConnectivity_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setWaitsForConnectivity:");
  return;
}

/* ---- 0x30560  objcMsg_setWeatherHasData_ ---- */
void objcMsg_setWeatherHasData_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setWeatherHasData:");
  return;
}

/* ---- 0x30580  objcMsg_setWeatherSource_ ---- */
void objcMsg_setWeatherSource_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setWeatherSource:");
  return;
}

/* ---- 0x305a0  objcMsg_setWeatherVisible_ ---- */
void objcMsg_setWeatherVisible_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setWeatherVisible:");
  return;
}

/* ---- 0x305c0  objcMsg_setWeekday_ ---- */
void objcMsg_setWeekday_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setWeekday:");
  return;
}

/* ---- 0x305e0  objcMsg_setWindowLevel_ ---- */
void objcMsg_setWindowLevel_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"setWindowLevel:");
  return;
}

/* ---- 0x30600  objcMsg_shadowDark ---- */
void objcMsg_shadowDark(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"shadowDark");
  return;
}

/* ---- 0x30620  objcMsg_shadowView ---- */
void objcMsg_shadowView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"shadowView");
  return;
}

/* ---- 0x30640  objcMsg_shapeMask ---- */
void objcMsg_shapeMask(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"shapeMask");
  return;
}

/* ---- 0x30660  objcMsg_sharedApplication ---- */
void objcMsg_sharedApplication(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sharedApplication");
  return;
}

/* ---- 0x30680  objcMsg_sharedProvider ---- */
void objcMsg_sharedProvider(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sharedProvider");
  return;
}

/* ---- 0x306a0  objcMsg_showingIPCopied ---- */
void objcMsg_showingIPCopied(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"showingIPCopied");
  return;
}

/* ---- 0x306c0  objcMsg_silhouettePath ---- */
void objcMsg_silhouettePath(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"silhouettePath");
  return;
}

/* ---- 0x306e0  objcMsg_size ---- */
void objcMsg_size(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"size");
  return;
}

/* ---- 0x30700  objcMsg_sizeThatFits_ ---- */
void objcMsg_sizeThatFits_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sizeThatFits:");
  return;
}

/* ---- 0x30720  objcMsg_sortedArrayUsingComparator_ ---- */
void objcMsg_sortedArrayUsingComparator_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"sortedArrayUsingComparator:");
  return;
}

/* ---- 0x30740  objcMsg_speedBand ---- */
void objcMsg_speedBand(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"speedBand");
  return;
}

/* ---- 0x30760  objcMsg_speedLabel ---- */
void objcMsg_speedLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"speedLabel");
  return;
}

/* ---- 0x30780  objcMsg_start ---- */
void objcMsg_start(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"start");
  return;
}

/* ---- 0x307a0  objcMsg_startNetworkMonitoring ---- */
void objcMsg_startNetworkMonitoring(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"startNetworkMonitoring");
  return;
}

/* ---- 0x307c0  objcMsg_startOfDayForDate_ ---- */
void objcMsg_startOfDayForDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"startOfDayForDate:");
  return;
}

/* ---- 0x307e0  objcMsg_startTimerWithInterval_ ---- */
void objcMsg_startTimerWithInterval_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"startTimerWithInterval:");
  return;
}

/* ---- 0x30800  objcMsg_startWithMask_ ---- */
void objcMsg_startWithMask_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"startWithMask:");
  return;
}

/* ---- 0x30820  objcMsg_started ---- */
void objcMsg_started(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"started");
  return;
}

/* ---- 0x30840  objcMsg_state ---- */
void objcMsg_state(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"state");
  return;
}

/* ---- 0x30860  objcMsg_stateLoaded ---- */
void objcMsg_stateLoaded(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stateLoaded");
  return;
}

/* ---- 0x30880  objcMsg_statusCode ---- */
void objcMsg_statusCode(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"statusCode");
  return;
}

/* ---- 0x308a0  objcMsg_statusText ---- */
void objcMsg_statusText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"statusText");
  return;
}

/* ---- 0x308c0  objcMsg_stepsFetching ---- */
void objcMsg_stepsFetching(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stepsFetching");
  return;
}

/* ---- 0x308e0  objcMsg_stepsIcon ---- */
void objcMsg_stepsIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stepsIcon");
  return;
}

/* ---- 0x30900  objcMsg_stepsText ---- */
void objcMsg_stepsText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stepsText");
  return;
}

/* ---- 0x30920  objcMsg_stepsTitle ---- */
void objcMsg_stepsTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stepsTitle");
  return;
}

/* ---- 0x30940  objcMsg_stepsValue ---- */
void objcMsg_stepsValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stepsValue");
  return;
}

/* ---- 0x30960  objcMsg_stop ---- */
void objcMsg_stop(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stop");
  return;
}

/* ---- 0x30980  objcMsg_stopTimer ---- */
void objcMsg_stopTimer(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stopTimer");
  return;
}

/* ---- 0x309a0  objcMsg_storageIcon ---- */
void objcMsg_storageIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"storageIcon");
  return;
}

/* ---- 0x309c0  objcMsg_storageText ---- */
void objcMsg_storageText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"storageText");
  return;
}

/* ---- 0x309e0  objcMsg_storageTitle ---- */
void objcMsg_storageTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"storageTitle");
  return;
}

/* ---- 0x30a00  objcMsg_storageValue ---- */
void objcMsg_storageValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"storageValue");
  return;
}

/* ---- 0x30a20  objcMsg_storeCachedCoordinateForCity_latitude_longitude_ ---- */
void objcMsg_storeCachedCoordinateForCity_latitude_longitude_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"storeCachedCoordinateForCity:latitude:longitude:");
  return;
}

/* ---- 0x30a40  objcMsg_storePeriods_ ---- */
void objcMsg_storePeriods_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"storePeriods:");
  return;
}

/* ---- 0x30a60  objcMsg_stringByAddingPercentEncodingWithAllowedCharacters_ ---- */
void objcMsg_stringByAddingPercentEncodingWithAllowedCharacters_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)
            (param_1,"stringByAddingPercentEncodingWithAllowedCharacters:");
  return;
}

/* ---- 0x30a80  objcMsg_stringByAppendingFormat_ ---- */
void objcMsg_stringByAppendingFormat_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringByAppendingFormat:");
  return;
}

/* ---- 0x30aa0  objcMsg_stringByAppendingString_ ---- */
void objcMsg_stringByAppendingString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringByAppendingString:");
  return;
}

/* ---- 0x30ac0  objcMsg_stringByDeletingLastPathComponent ---- */
void objcMsg_stringByDeletingLastPathComponent(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringByDeletingLastPathComponent");
  return;
}

/* ---- 0x30ae0  objcMsg_stringByReplacingOccurrencesOfString_withString_ ---- */
void objcMsg_stringByReplacingOccurrencesOfString_withString_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringByReplacingOccurrencesOfString:withString:");
  return;
}

/* ---- 0x30b00  objcMsg_stringByTrimmingCharactersInSet_ ---- */
void objcMsg_stringByTrimmingCharactersInSet_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringByTrimmingCharactersInSet:");
  return;
}

/* ---- 0x30b20  objcMsg_stringFromDate_ ---- */
void objcMsg_stringFromDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringFromDate:");
  return;
}

/* ---- 0x30b40  objcMsg_stringWithFormat_ ---- */
void objcMsg_stringWithFormat_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringWithFormat:");
  return;
}

/* ---- 0x30b60  objcMsg_stringWithUTF8String_ ---- */
void objcMsg_stringWithUTF8String_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stringWithUTF8String:");
  return;
}

/* ---- 0x30b80  objcMsg_stroke ---- */
void objcMsg_stroke(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00030b90. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"stroke");
  return;
}

/* ---- 0x30ba0  objcMsg_subdataWithRange_ ---- */
void objcMsg_subdataWithRange_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00030bb0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"subdataWithRange:");
  return;
}

/* ---- 0x30bc0  objcMsg_substringFromIndex_ ---- */
void objcMsg_substringFromIndex_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"substringFromIndex:");
  return;
}

/* ---- 0x30be0  objcMsg_substringToIndex_ ---- */
void objcMsg_substringToIndex_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"substringToIndex:");
  return;
}

/* ---- 0x30c00  objcMsg_substringWithRange_ ---- */
void objcMsg_substringWithRange_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"substringWithRange:");
  return;
}

/* ---- 0x30c20  objcMsg_subviews ---- */
void objcMsg_subviews(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00030c30. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"subviews");
  return;
}

/* ---- 0x30c40  objcMsg_superview ---- */
void objcMsg_superview(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"superview");
  return;
}

/* ---- 0x30c60  objcMsg_swipeUpGesture ---- */
void objcMsg_swipeUpGesture(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"swipeUpGesture");
  return;
}

/* ---- 0x30c80  objcMsg_systemFontOfSize_weight_ ---- */
void objcMsg_systemFontOfSize_weight_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"systemFontOfSize:weight:");
  return;
}

/* ---- 0x30ca0  objcMsg_systemGreenColor ---- */
void objcMsg_systemGreenColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"systemGreenColor");
  return;
}

/* ---- 0x30cc0  objcMsg_systemImageNamed_withConfiguration_ ---- */
void objcMsg_systemImageNamed_withConfiguration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"systemImageNamed:withConfiguration:");
  return;
}

/* ---- 0x30ce0  objcMsg_systemOrangeColor ---- */
void objcMsg_systemOrangeColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"systemOrangeColor");
  return;
}

/* ---- 0x30d00  objcMsg_systemRedColor ---- */
void objcMsg_systemRedColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"systemRedColor");
  return;
}

/* ---- 0x30d20  objcMsg_systemToolsCard ---- */
void objcMsg_systemToolsCard(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"systemToolsCard");
  return;
}

/* ---- 0x30d40  objcMsg_tasks ---- */
void objcMsg_tasks(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"tasks");
  return;
}

/* ---- 0x30d60  objcMsg_tertiaryLabelColor ---- */
void objcMsg_tertiaryLabelColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"tertiaryLabelColor");
  return;
}

/* ---- 0x30d80  objcMsg_text ---- */
void objcMsg_text(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"text");
  return;
}

/* ---- 0x30da0  objcMsg_thermalIcon ---- */
void objcMsg_thermalIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"thermalIcon");
  return;
}

/* ---- 0x30dc0  objcMsg_thermalLevel ---- */
void objcMsg_thermalLevel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"thermalLevel");
  return;
}

/* ---- 0x30de0  objcMsg_thermalState ---- */
void objcMsg_thermalState(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"thermalState");
  return;
}

/* ---- 0x30e00  objcMsg_thermalText ---- */
void objcMsg_thermalText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"thermalText");
  return;
}

/* ---- 0x30e20  objcMsg_thermalTitle ---- */
void objcMsg_thermalTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"thermalTitle");
  return;
}

/* ---- 0x30e40  objcMsg_thermalValue ---- */
void objcMsg_thermalValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"thermalValue");
  return;
}

/* ---- 0x30e60  objcMsg_timeFormatter ---- */
void objcMsg_timeFormatter(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"timeFormatter");
  return;
}

/* ---- 0x30e80  objcMsg_timeIntervalSince1970 ---- */
void objcMsg_timeIntervalSince1970(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"timeIntervalSince1970");
  return;
}

/* ---- 0x30ea0  objcMsg_timeIntervalSinceDate_ ---- */
void objcMsg_timeIntervalSinceDate_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"timeIntervalSinceDate:");
  return;
}

/* ---- 0x30ec0  objcMsg_timeLabel ---- */
void objcMsg_timeLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"timeLabel");
  return;
}

/* ---- 0x30ee0  objcMsg_timer ---- */
void objcMsg_timer(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"timer");
  return;
}

/* ---- 0x30f00  objcMsg_tintView ---- */
void objcMsg_tintView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"tintView");
  return;
}

/* ---- 0x30f20  objcMsg_toolsMask ---- */
void objcMsg_toolsMask(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"toolsMask");
  return;
}

/* ---- 0x30f40  objcMsg_traitCollection ---- */
void objcMsg_traitCollection(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"traitCollection");
  return;
}

/* ---- 0x30f60  objcMsg_transform ---- */
void objcMsg_transform(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"transform");
  return;
}

/* ---- 0x30f80  objcMsg_trendText ---- */
void objcMsg_trendText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"trendText");
  return;
}

/* ---- 0x30fa0  objcMsg_triggerStepsFetchIfNeededWithGeneration_ ---- */
void objcMsg_triggerStepsFetchIfNeededWithGeneration_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"triggerStepsFetchIfNeededWithGeneration:");
  return;
}

/* ---- 0x30fc0  objcMsg_unsignedLongLongValue ---- */
void objcMsg_unsignedLongLongValue(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00030fd0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"unsignedLongLongValue");
  return;
}

/* ---- 0x30fe0  objcMsg_updateBlock ---- */
void objcMsg_updateBlock(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateBlock");
  return;
}

/* ---- 0x31000  objcMsg_updateDateLine_timeLine_uploadLine_downloadLine_ ---- */
void objcMsg_updateDateLine_timeLine_uploadLine_downloadLine_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateDateLine:timeLine:uploadLine:downloadLine:");
  return;
}

/* ---- 0x31020  objcMsg_updateHolidayCountdowns_ ---- */
void objcMsg_updateHolidayCountdowns_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateHolidayCountdowns:");
  return;
}

/* ---- 0x31040  objcMsg_updateShadowForDark_ ---- */
void objcMsg_updateShadowForDark_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateShadowForDark:");
  return;
}

/* ---- 0x31060  objcMsg_updateSnapshot_ ---- */
void objcMsg_updateSnapshot_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateSnapshot:");
  return;
}

/* ---- 0x31080  objcMsg_updateSystemSnapshot_ ---- */
void objcMsg_updateSystemSnapshot_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateSystemSnapshot:");
  return;
}

/* ---- 0x310a0  objcMsg_updateTimerLifecycle ---- */
void objcMsg_updateTimerLifecycle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateTimerLifecycle");
  return;
}

/* ---- 0x310c0  objcMsg_updateWeatherSnapshot_ ---- */
void objcMsg_updateWeatherSnapshot_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updateWeatherSnapshot:");
  return;
}

/* ---- 0x310e0  objcMsg_updatedAt ---- */
void objcMsg_updatedAt(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"updatedAt");
  return;
}

/* ---- 0x31100  objcMsg_uptimeIcon ---- */
void objcMsg_uptimeIcon(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"uptimeIcon");
  return;
}

/* ---- 0x31120  objcMsg_uptimeText ---- */
void objcMsg_uptimeText(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"uptimeText");
  return;
}

/* ---- 0x31140  objcMsg_uptimeTitle ---- */
void objcMsg_uptimeTitle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"uptimeTitle");
  return;
}

/* ---- 0x31160  objcMsg_uptimeValue ---- */
void objcMsg_uptimeValue(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"uptimeValue");
  return;
}

/* ---- 0x31180  objcMsg_userInterfaceIdiom ---- */
void objcMsg_userInterfaceIdiom(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"userInterfaceIdiom");
  return;
}

/* ---- 0x311a0  objcMsg_userInterfaceStyle ---- */
void objcMsg_userInterfaceStyle(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"userInterfaceStyle");
  return;
}

/* ---- 0x311c0  objcMsg_view ---- */
void objcMsg_view(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"view");
  return;
}

/* ---- 0x311e0  objcMsg_weakObjectsHashTable ---- */
void objcMsg_weakObjectsHashTable(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weakObjectsHashTable");
  return;
}

/* ---- 0x31200  objcMsg_weatherAQILabel ---- */
void objcMsg_weatherAQILabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherAQILabel");
  return;
}

/* ---- 0x31220  objcMsg_weatherDescLabel ---- */
void objcMsg_weatherDescLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherDescLabel");
  return;
}

/* ---- 0x31240  objcMsg_weatherHasData ---- */
void objcMsg_weatherHasData(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherHasData");
  return;
}

/* ---- 0x31260  objcMsg_weatherIconView ---- */
void objcMsg_weatherIconView(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherIconView");
  return;
}

/* ---- 0x31280  objcMsg_weatherMainLabel ---- */
void objcMsg_weatherMainLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherMainLabel");
  return;
}

/* ---- 0x312a0  objcMsg_weatherRangeLabel ---- */
void objcMsg_weatherRangeLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherRangeLabel");
  return;
}

/* ---- 0x312c0  objcMsg_weatherSeparator ---- */
void objcMsg_weatherSeparator(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherSeparator");
  return;
}

/* ---- 0x312e0  objcMsg_weatherSource ---- */
void objcMsg_weatherSource(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherSource");
  return;
}

/* ---- 0x31300  objcMsg_weatherTrendExtraHeight ---- */
void objcMsg_weatherTrendExtraHeight(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherTrendExtraHeight");
  return;
}

/* ---- 0x31320  objcMsg_weatherTrendLabel ---- */
void objcMsg_weatherTrendLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherTrendLabel");
  return;
}

/* ---- 0x31340  objcMsg_weatherUpdateLabel ---- */
void objcMsg_weatherUpdateLabel(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherUpdateLabel");
  return;
}

/* ---- 0x31360  objcMsg_weatherVisible ---- */
void objcMsg_weatherVisible(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weatherVisible");
  return;
}

/* ---- 0x31380  objcMsg_weekday ---- */
void objcMsg_weekday(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"weekday");
  return;
}

/* ---- 0x313a0  objcMsg_whiteColor ---- */
void objcMsg_whiteColor(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"whiteColor");
  return;
}

/* ---- 0x313c0  objcMsg_whitespaceAndNewlineCharacterSet ---- */
void objcMsg_whitespaceAndNewlineCharacterSet(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"whitespaceAndNewlineCharacterSet");
  return;
}

/* ---- 0x313e0  objcMsg_window ---- */
void objcMsg_window(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"window");
  return;
}

/* ---- 0x31400  objcMsg_windowScene ---- */
void objcMsg_windowScene(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"windowScene");
  return;
}

/* ---- 0x31420  objcMsg_windows ---- */
void objcMsg_windows(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"windows");
  return;
}

/* ---- 0x31440  objcMsg_writeData_ ---- */
void objcMsg_writeData_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00031450. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"writeData:");
  return;
}

/* ---- 0x31460  objcMsg_writeState ---- */
void objcMsg_writeState(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"writeState");
  return;
}

/* ---- 0x31480  objcMsg_writeToFile_atomically_ ---- */
void objcMsg_writeToFile_atomically_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x00031490. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"writeToFile:atomically:");
  return;
}

/* ---- 0x314a0  objcMsg_writeToFile_atomically_encoding_error_ ---- */
void objcMsg_writeToFile_atomically_encoding_error_(undefined8 param_1)

{
                    /* WARNING: Could not recover jumptable at 0x000314b0. Too many branches */
                    /* WARNING: Treating indirect jump as call */
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"writeToFile:atomically:encoding:error:");
  return;
}

/* ---- 0x314c0  objcMsg_writeToFile_options_error_ ---- */
void objcMsg_writeToFile_options_error_(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"writeToFile:options:error:");
  return;
}

/* ---- 0x314e0  objcMsg_year ---- */
void objcMsg_year(undefined8 param_1)

{
  (*(code *)PTR__objc_msgSend_00050470)(param_1,"year");
  return;
}
