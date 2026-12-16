//
//  DIInfoProvider —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x165d8  -_DIInfoProvider_initWithUpdateBlock:_ ---- */
/* Function Stack Size: 0x18 bytes */

ID DIInfoProvider::__DIInfoProvider_initWithUpdateBlock__
             (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  undefined8 uVar1;
  ID IVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar4;
  undefined auVar5 [16];
  ID local_40;
  class_t *pcStack_38;
  
  uVar1 = _objc_retain(param_3,param_2,param_3,param_4);
  pcStack_38 = &objc::class_t::DIInfoProvider;
  local_40 = param_1;
  IVar2 = _objc_msgSendSuper2(&local_40,"init");
  if (IVar2 != 0) {
    uVar3 = objcMsg_copy(uVar1);
    uVar4 = *(undefined8 *)(IVar2 + 0x10);
    *(undefined8 *)(IVar2 + 0x10) = uVar3;
    _objc_release(uVar4);
    *(undefined *)(IVar2 + 8) = 1;
    objcMsg_rebuildFormatters(IVar2);
    objcMsg_defaultCenter(&_OBJC_CLASS___NSNotificationCenter);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    uVar3 = auVar5._0_8_;
    objcMsg_addObserver_selector_name_object_(uVar3,auVar5._8_8_,IVar2,"handleTimeOrLocaleChange",
                 *(undefined8 *)PTR__NSCurrentLocaleDidChangeNotification_00050168,0);
    objcMsg_addObserver_selector_name_object_(uVar3,extraout_x1,IVar2,"handleTimeOrLocaleChange",
                 *(undefined8 *)PTR__NSSystemTimeZoneDidChangeNotification_000501b0,0);
    objcMsg_addObserver_selector_name_object_(uVar3,extraout_x1_00,IVar2,"handleTimeOrLocaleChange",
                 *(undefined8 *)PTR__UIApplicationSignificantTimeChangeNotification_00050200,0);
    _objc_release(uVar3);
  }
  _objc_release(uVar1);
  return IVar2;
}

/* ---- 0x166ec  -_DIInfoProvider_dealloc_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIInfoProvider::__DIInfoProvider_dealloc_(ID param_1,SEL param_2)

{
  undefined auVar1 [16];
  ID local_30;
  class_t *pcStack_28;
  
  objcMsg_stop();
  objcMsg_defaultCenter(&_OBJC_CLASS___NSNotificationCenter);
  auVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_removeObserver_(auVar1._0_8_,auVar1._8_8_,param_1);
  _objc_release(auVar1._0_8_);
  pcStack_28 = &objc::class_t::DIInfoProvider;
  local_30 = param_1;
  _objc_msgSendSuper2(&local_30,"dealloc");
  return;
}

/* ---- 0x16758  -_DIInfoProvider_handleTimeOrLocaleChange_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIInfoProvider::__DIInfoProvider_handleTimeOrLocaleChange_(ID param_1,SEL param_2)

{
  ulong uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  undefined *local_60;
  undefined8 local_58;
  code *local_50;
  undefined *puStack_48;
  undefined auStack_40 [8];
  undefined auStack_38 [8];
  
  uVar1 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((uVar1 & 1) != 0) {
    objcMsg_resetSystemTimeZone(&_OBJC_CLASS___NSTimeZone);
    objcMsg_rebuildFormatters(param_1);
    objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_name();
    auVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar4._8_8_,&cf_e_);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar3);
    _objc_release(auVar4._0_8_);
    _objc_release(uVar2);
    return;
  }
  _objc_initWeak(auStack_38,param_1);
  local_60 = PTR___NSConcreteStackBlock_00050238;
  local_58 = 0xc2000000;
  local_50 = FUN_0001689c;
  puStack_48 = &DAT_00050b18;
  _objc_copyWeak(auStack_40,auStack_38);
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_60);
  _objc_destroyWeak(auStack_40);
  _objc_destroyWeak(auStack_38);
  return;
}

/* ---- 0x168c8  -_DIInfoProvider_rebuildFormatters_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIInfoProvider::__DIInfoProvider_rebuildFormatters_(ID param_1,SEL param_2)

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
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  undefined8 extraout_x1_07;
  undefined auVar6 [16];
  undefined auVar7 [16];
  
  objcMsg_currentLocale(&_OBJC_CLASS___NSLocale);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  uVar2 = auVar6._0_8_;
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,auVar6._8_8_,&cf_zh_CN);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_calendarWithIdentifier_(&_OBJC_CLASS___NSCalendar,auVar6._8_8_,
               *(undefined8 *)PTR__NSCalendarIdentifierGregorian_00050158);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  uVar3 = auVar7._0_8_;
  objcMsg_setTimeZone_(uVar3,auVar7._8_8_,uVar2);
  auVar7 = _objc_opt_new(&_OBJC_CLASS___NSDateFormatter);
  uVar4 = auVar7._0_8_;
  objcMsg_setLocale_(uVar4,auVar7._8_8_,auVar6._0_8_);
  objcMsg_setCalendar_(uVar4,extraout_x1,uVar3);
  objcMsg_setTimeZone_(uVar4,extraout_x1_00,uVar2);
  objcMsg_setDateFormat_(uVar4,extraout_x1_01,&cf_M);
  auVar7 = _objc_opt_new(&_OBJC_CLASS___NSDateFormatter);
  uVar5 = auVar7._0_8_;
  objcMsg_setLocale_(uVar5,auVar7._8_8_,uVar1);
  objcMsg_currentCalendar(&_OBJC_CLASS___NSCalendar);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setCalendar_(uVar5,auVar7._8_8_,auVar7._0_8_);
  _objc_release(auVar7._0_8_);
  objcMsg_setTimeZone_(uVar5,extraout_x1_02,uVar2);
  objcMsg_dateFormatFromTemplate_options_locale_(&_OBJC_CLASS___NSDateFormatter,extraout_x1_03,&cf_jms,0,uVar1);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setDateFormat_(uVar5,auVar7._8_8_,auVar7._0_8_);
  _objc_release(auVar7._0_8_);
  objcMsg_setDateFormatter_(param_1,extraout_x1_04,uVar4);
  objcMsg_setTimeFormatter_(param_1,extraout_x1_05,uVar5);
  objcMsg_setCachedDateLine_(param_1,extraout_x1_06,0);
  objcMsg_setCachedDateLineDay_(param_1,extraout_x1_07,0x8000000000000000);
  _objc_release(uVar5);
  _objc_release(uVar4);
  _objc_release(uVar3);
  _objc_release(auVar6._0_8_);
  _objc_release(uVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0x16a98  -_DIInfoProvider_dateLineForDate:_ ---- */
/* Function Stack Size: 0x18 bytes */

ID DIInfoProvider::__DIInfoProvider_dateLineForDate__(ID param_1,SEL param_2,ID param_3)

{
  cfstringStruct *pcVar1;
  int iVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  long lVar7;
  long lVar8;
  long lVar9;
  undefined8 uVar10;
  ulong uVar11;
  undefined8 uVar12;
  ID IVar13;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  cfstringStruct *pcVar14;
  undefined auVar15 [16];
  
  auVar15 = _objc_retain(param_3);
  uVar3 = auVar15._0_8_;
  objcMsg_calendarWithIdentifier_(&_OBJC_CLASS___NSCalendar,auVar15._8_8_,
               *(undefined8 *)PTR__NSCalendarIdentifierGregorian_00050158);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
  auVar15 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTimeZone_(uVar4,auVar15._8_8_,auVar15._0_8_);
  _objc_release(auVar15._0_8_);
  objcMsg_components_fromDate_(uVar4,extraout_x1,0x1c,uVar3);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  lVar6 = objcMsg_year();
  lVar7 = objcMsg_month(uVar5);
  lVar8 = objcMsg_day(uVar5);
  lVar8 = lVar6 * 10000 + lVar7 * 100 + lVar8;
  _objc_release(uVar5);
  _objc_release(uVar4);
  lVar6 = objcMsg_cachedDateLineDay(param_1);
  if (lVar6 == lVar8) {
    objcMsg_cachedDateLine(param_1);
    lVar6 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar6 != 0) {
      objcMsg_cachedDateLine(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      goto LAB_00016e44;
    }
  }
  lVar6 = objcMsg_cachedDateLineDay(param_1);
  objcMsg_dateFormatter(param_1);
  auVar15 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringFromDate_(auVar15._0_8_,auVar15._8_8_,uVar3);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar15._0_8_);
  lVar7 = objcMsg_length(uVar5);
  if (lVar7 == 0) {
    uVar4 = 0;
  }
  else {
    lVar7 = _objc_retain(uVar3);
    if (lVar7 == 0) {
      uVar10 = 0;
    }
    else {
      if (DAT_000662a8 != -1) {
        _dispatch_once(&DAT_000662a8,&PTR___NSConcreteGlobalBlock_00050b48);
      }
      objcMsg_localTimeZone(&_OBJC_CLASS___NSTimeZone);
      auVar15 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setTimeZone_(DAT_000662a0,auVar15._8_8_,auVar15._0_8_);
      _objc_release(auVar15._0_8_);
      objcMsg_components_fromDate_(DAT_000662a0,extraout_x1_00,0x18,lVar7);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      lVar9 = objcMsg_month();
      if ((lVar9 < 1) || (lVar9 = objcMsg_month(uVar4), 0xc < lVar9)) {
        uVar10 = 0;
      }
      else {
        lVar9 = objcMsg_month(uVar4);
        uVar10 = *(undefined8 *)(&DAT_00050ab0 + lVar9 * 8);
      }
      lVar9 = _objc_retain(uVar10);
      auVar15 = objcMsg_day(uVar4);
      uVar11 = auVar15._0_8_;
      if (uVar11 - 0x1f < 0xffffffffffffffe2) {
        pcVar14 = (cfstringStruct *)0x0;
        uVar10 = 0;
      }
      else {
        if (uVar11 < 0xb) {
          pcVar14 = (cfstringStruct *)_objc_retain(*(undefined8 *)(&DAT_00050bb8 + uVar11 * 8));
        }
        else if (uVar11 < 0x14) {
          pcVar14 = &cf_AS_;
LAB_00016d18:
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,pcVar14);
          pcVar14 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
        }
        else if (uVar11 == 0x14) {
          pcVar14 = &cf_NAS;
        }
        else {
          if (uVar11 < 0x1e) {
            pcVar14 = &cf___;
            goto LAB_00016d18;
          }
          pcVar14 = &cf_NAS;
        }
        uVar10 = 0;
        if ((lVar9 != 0) && (pcVar14 != (cfstringStruct *)0x0)) {
          iVar2 = objcMsg_isLeapMonth(uVar4);
          pcVar1 = &cf__;
          if (iVar2 == 0) {
            pcVar1 = &cf_____;
          }
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_01,pcVar1);
          uVar10 = _objc_retainAutoreleasedReturnValue();
        }
      }
      _objc_release(pcVar14);
      _objc_release(lVar9);
      _objc_release(uVar4);
    }
    _objc_release(lVar7);
    auVar15 = objcMsg_length(uVar10);
    if (auVar15._0_8_ == 0) {
      auVar15 = _objc_retain(uVar5);
    }
    else {
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,&cf__);
      auVar15 = _objc_retainAutoreleasedReturnValue();
    }
    uVar4 = auVar15._0_8_;
    objcMsg_setCachedDateLineDay_(param_1,auVar15._8_8_,lVar8);
    objcMsg_setCachedDateLine_(param_1,extraout_x1_02,uVar4);
    if ((lVar6 != -0x8000000000000000) && (lVar6 != lVar8)) {
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_03,&cf_e7Re);
      uVar12 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar12);
    }
    _objc_release(uVar10);
  }
  _objc_release(uVar5);
LAB_00016e44:
  _objc_release(uVar3);
  IVar13 = _objc_autoreleaseReturnValue(uVar4);
  return IVar13;
}

/* ---- 0x16ed8  -_DIInfoProvider_emitWithUpload:download:_ ---- */
/* Function Stack Size: 0x20 bytes */

void DIInfoProvider::__DIInfoProvider_emitWithUpload_download__
               (ID param_1,SEL param_2,unsigned_long_long param_3,unsigned_long_long param_4)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined auVar7 [16];
  
  objcMsg_date(&_OBJC_CLASS___NSDate);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  uVar1 = auVar7._0_8_;
  objcMsg_dateLineForDate_(param_1,auVar7._8_8_,uVar1);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_timeFormatter(param_1);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringFromDate_(auVar7._0_8_,auVar7._8_8_,uVar1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar7._0_8_);
  FUN_0001707c(param_3);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar7._8_8_,&cf__);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar7._0_8_);
  FUN_0001707c(param_4);
  auVar7 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar7._8_8_,&cf__);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar7._0_8_);
  objcMsg_updateBlock(param_1);
  lVar6 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar6 != 0) {
    objcMsg_updateBlock(param_1);
    lVar6 = _objc_retainAutoreleasedReturnValue();
    (**(code **)(lVar6 + 0x10))(lVar6,uVar2,uVar3,uVar4,uVar5);
    _objc_release(lVar6);
  }
  _objc_release(uVar5);
  _objc_release(uVar4);
  _objc_release(uVar3);
  _objc_release(uVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0x1710c  -_DIInfoProvider_start_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIInfoProvider::__DIInfoProvider_start_(ID param_1,SEL param_2)

{
  long lVar1;
  int iVar2;
  dispatch_object_t object;
  dispatch_time_t start;
  ulong extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar3;
  undefined auVar4 [16];
  undefined *local_68;
  undefined8 local_60;
  code *local_58;
  undefined *puStack_50;
  undefined auStack_48 [8];
  long local_40;
  undefined auStack_38 [8];
  
  objcMsg_stop();
  iVar2 = objcMsg_networkSpeedEnabled(param_1);
  if (iVar2 == 0) {
    auVar4._8_8_ = 0;
    auVar4._0_8_ = extraout_x1;
    auVar4 = auVar4 << 0x40;
    uVar3 = 0;
  }
  else {
    auVar4 = FUN_00017280();
    uVar3 = auVar4._8_8_;
  }
  objcMsg_setBaseline_(param_1,auVar4._8_8_,auVar4._0_8_,uVar3);
  objcMsg_emitWithUpload_download_(param_1,extraout_x1_00,0,0);
  auVar4 = objcMsg_generation(param_1);
  lVar1 = auVar4._0_8_ + 1;
  objcMsg_setGeneration_(param_1,auVar4._8_8_,lVar1);
  _objc_initWeak(auStack_38,param_1);
  object._os_obj =
       (_os_object_s *)
       _dispatch_source_create
                 ((dispatch_source_type_t)PTR___dispatch_source_type_timer_00050278,0,0,
                  (dispatch_queue_t)PTR___dispatch_main_q_00050270);
  local_68 = PTR___NSConcreteStackBlock_00050238;
  local_60 = 0xc2000000;
  local_58 = FUN_000173c4;
  puStack_50 = &DAT_00050950;
  _objc_copyWeak(auStack_48,auStack_38);
  local_40 = lVar1;
  _dispatch_source_set_event_handler(object._os_obj,&local_68);
  start = _dispatch_time(0,1000000000);
  _dispatch_source_set_timer((dispatch_source_t)object._os_obj,start,1000000000,150000000);
  objcMsg_setTimer_(param_1);
  _dispatch_resume(object);
  _objc_destroyWeak(auStack_48);
  _objc_release(object._os_obj);
  _objc_destroyWeak(auStack_38);
  return;
}

/* ---- 0x174ac  -_DIInfoProvider_stop_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIInfoProvider::__DIInfoProvider_stop_(ID param_1,SEL param_2)

{
  long lVar1;
  dispatch_source_t source;
  undefined8 extraout_x1;
  undefined auVar2 [16];
  
  auVar2 = objcMsg_generation();
  objcMsg_setGeneration_(param_1,auVar2._8_8_,auVar2._0_8_ + 1);
  objcMsg_timer(param_1);
  lVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar1 != 0) {
    objcMsg_timer(param_1);
    source = (dispatch_source_t)_objc_retainAutoreleasedReturnValue();
    _dispatch_source_cancel(source);
    _objc_release(source);
    objcMsg_setTimer_(param_1,extraout_x1,0);
    return;
  }
  return;
}

/* ---- 0x17528  -_DIInfoProvider_networkSpeedEnabled_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIInfoProvider::__DIInfoProvider_networkSpeedEnabled_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 8);
}

/* ---- 0x17530  -_DIInfoProvider_setNetworkSpeedEnabled:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIInfoProvider::__DIInfoProvider_setNetworkSpeedEnabled__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 8) = (char)param_3;
  return;
}

/* ---- 0x17538  -_DIInfoProvider_updateBlock_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIInfoProvider::__DIInfoProvider_updateBlock_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x17540  -_DIInfoProvider_setUpdateBlock:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setUpdateBlock__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17548  -_DIInfoProvider_timer_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIInfoProvider::__DIInfoProvider_timer_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x17550  -_DIInfoProvider_setTimer:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setTimer__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x18,param_3);
  return;
}

/* ---- 0x1755c  -_DIInfoProvider_dateFormatter_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIInfoProvider::__DIInfoProvider_dateFormatter_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x20);
}

/* ---- 0x17564  -_DIInfoProvider_setDateFormatter:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setDateFormatter__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x20,param_3);
  return;
}

/* ---- 0x17570  -_DIInfoProvider_timeFormatter_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIInfoProvider::__DIInfoProvider_timeFormatter_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x28);
}

/* ---- 0x17578  -_DIInfoProvider_setTimeFormatter:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setTimeFormatter__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x28,param_3);
  return;
}

/* ---- 0x17584  -_DIInfoProvider_cachedDateLine_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIInfoProvider::__DIInfoProvider_cachedDateLine_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x30);
}

/* ---- 0x1758c  -_DIInfoProvider_setCachedDateLine:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setCachedDateLine__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x17594  -_DIInfoProvider_cachedDateLineDay_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DIInfoProvider::__DIInfoProvider_cachedDateLineDay_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x38);
}

/* ---- 0x1759c  -_DIInfoProvider_setCachedDateLineDay:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setCachedDateLineDay__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x38) = param_3;
  return;
}

/* ---- 0x175a4  -_DIInfoProvider_baseline_ ---- */
/* Function Stack Size: 0x10 bytes */

AnonymousStructure0 DIInfoProvider::__DIInfoProvider_baseline_(ID param_1,SEL param_2)

{
  return *(AnonymousStructure0 *)(param_1 + 0x48);
}

/* ---- 0x175b0  -_DIInfoProvider_setBaseline:_ ---- */
/* Function Stack Size: 0x20 bytes */

void __thiscall
DIInfoProvider::__DIInfoProvider_setBaseline__
          (DIInfoProvider *this,ID param_1,SEL param_2,AnonymousStructure0 param_3)

{
  *(SEL *)(this + 0x48) = param_2;
  *(unsigned_long_long *)(this + 0x50) = param_3.field0_0x0;
  return;
}

/* ---- 0x175b8  -_DIInfoProvider_generation_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DIInfoProvider::__DIInfoProvider_generation_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x40);
}

/* ---- 0x175c0  -_DIInfoProvider_setGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIInfoProvider::__DIInfoProvider_setGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x40) = param_3;
  return;
}

/* ---- 0x175c8  -_DIInfoProvider_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIInfoProvider::__DIInfoProvider__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x30,0);
  _objc_storeStrong(param_1 + 0x28,0);
  _objc_storeStrong(param_1 + 0x20,0);
  _objc_storeStrong(param_1 + 0x18,0);
  _objc_storeStrong(param_1 + 0x10,0);
  return;
}
