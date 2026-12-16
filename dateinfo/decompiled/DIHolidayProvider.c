//
//  DIHolidayProvider —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x24e5c  +_DIHolidayProvider_sharedProvider_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_sharedProvider_(ID param_1,SEL param_2)

{
  ID IVar1;
  SEL extraout_x1;
  
  if (DAT_000663c8 != -1) {
    _dispatch_once(&DAT_000663c8,&PTR___NSConcreteGlobalBlock_0005a3e0);
    param_2 = extraout_x1;
  }
  IVar1 = _objc_retainAutoreleaseReturnValue(DAT_000663c0,param_2);
  return IVar1;
}

/* ---- 0x24ec8  -_DIHolidayProvider_init_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_init_(ID param_1,SEL param_2)

{
  ID IVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 uVar4;
  ID local_30;
  class_t *pcStack_28;
  
  pcStack_28 = &objc::class_t::DIHolidayProvider;
  local_30 = param_1;
  IVar1 = _objc_msgSendSuper2(&local_30,"init");
  if (IVar1 != 0) {
    objcMsg_ephemeralSessionConfiguration(&_OBJC_CLASS___NSURLSessionConfiguration);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTimeoutIntervalForRequest_(0x4018000000000000);
    objcMsg_setTimeoutIntervalForResource_(0x402e000000000000,uVar2);
    objcMsg_setRequestCachePolicy_(uVar2,extraout_x1,1);
    objcMsg_setURLCache_(uVar2,extraout_x1_00,0);
    objcMsg_setHTTPCookieStorage_(uVar2,extraout_x1_01,0);
    objcMsg_sessionWithConfiguration_(&_OBJC_CLASS___NSURLSession,extraout_x1_02,uVar2);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    uVar4 = *(undefined8 *)(IVar1 + 0x20);
    *(undefined8 *)(IVar1 + 0x20) = uVar3;
    _objc_release(uVar4);
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_03,3);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    uVar4 = *(undefined8 *)(IVar1 + 0x28);
    *(undefined8 *)(IVar1 + 0x28) = uVar3;
    _objc_release(uVar4);
    _objc_release(uVar2);
  }
  return IVar1;
}

/* ---- 0x24fb8  -_DIHolidayProvider_dealloc_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayProvider::__DIHolidayProvider_dealloc_(ID param_1,SEL param_2)

{
  ID local_30;
  class_t *pcStack_28;
  
  objcMsg_invalidateAndCancel(*(undefined8 *)(param_1 + 0x20));
  pcStack_28 = &objc::class_t::DIHolidayProvider;
  local_30 = param_1;
  _objc_msgSendSuper2(&local_30,"dealloc");
  return;
}

/* ---- 0x25000  -_DIHolidayProvider_start_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayProvider::__DIHolidayProvider_start_(ID param_1,SEL param_2)

{
  dispatch_time_t dVar1;
  undefined *local_50;
  undefined8 local_48;
  code *local_40;
  undefined *puStack_38;
  undefined auStack_30 [8];
  undefined auStack_28 [8];
  
  _objc_initWeak(auStack_28,param_1);
  dVar1 = _dispatch_time(0,8000000000);
  local_50 = PTR___NSConcreteStackBlock_00050238;
  local_48 = 0xc2000000;
  local_40 = FUN_000250a8;
  puStack_38 = &DAT_00050b18;
  _objc_copyWeak(auStack_30,auStack_28);
  _dispatch_after(dVar1,PTR___dispatch_main_q_00050270,&local_50);
  _objc_destroyWeak(auStack_30);
  _objc_destroyWeak(auStack_28);
  return;
}

/* ---- 0x250dc  -_DIHolidayProvider_loadStateIfNeeded_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayProvider::__DIHolidayProvider_loadStateIfNeeded_(ID param_1,SEL param_2)

{
  bool bVar1;
  int iVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  ulong uVar6;
  long lVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  undefined8 uVar13;
  undefined8 uVar14;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined auVar15 [16];
  
  auVar15 = objcMsg_stateLoaded();
  if ((auVar15 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    objcMsg_setStateLoaded_(param_1,auVar15._8_8_,1);
    objcMsg_dataWithContentsOfFile_(&_OBJC_CLASS___NSData,extraout_x1,
                 &cf__var_mobile_Library_ApplicationSupport_DateInfo_holidays_plist);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    auVar15 = objcMsg_length();
    if (auVar15._0_8_ != 0) {
      objcMsg_propertyListWithData_options_format_error_(&_OBJC_CLASS___NSPropertyListSerialization,auVar15._8_8_,uVar3,0,0,0);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      uVar5 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
      uVar6 = _objc_opt_isKindOfClass(uVar4,uVar5);
      if ((uVar6 & 1) != 0) {
        auVar15 = objcMsg_mutableCopy(uVar4);
        objcMsg_setState_(param_1,auVar15._8_8_,auVar15._0_8_);
        _objc_release(auVar15._0_8_);
      }
      _objc_release(uVar4);
    }
    objcMsg_state(param_1);
    lVar7 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar7 == 0) {
      objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      FUN_0002564c(&cf_HolidayCache);
      uVar5 = _objc_retainAutoreleasedReturnValue();
      uVar8 = _objc_opt_class(&_OBJC_CLASS___NSData);
      auVar15 = _objc_opt_isKindOfClass(uVar5,uVar8);
      if ((auVar15 & (undefined  [16])0x1) != (undefined  [16])0x0) {
        objcMsg_propertyListWithData_options_format_error_(&_OBJC_CLASS___NSPropertyListSerialization,auVar15._8_8_,uVar5,0,0,0);
        uVar8 = _objc_retainAutoreleasedReturnValue();
        uVar9 = _objc_opt_class(&_OBJC_CLASS___NSArray);
        auVar15 = _objc_opt_isKindOfClass(uVar8,uVar9);
        if ((auVar15 & (undefined  [16])0x1) != (undefined  [16])0x0) {
          objcMsg_setObject_forKeyedSubscript_(uVar4,auVar15._8_8_,uVar8,&cf_periods);
        }
        _objc_release(uVar8);
      }
      FUN_0002564c(&cf_HolidayLastSuccess);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      auVar15 = _objc_opt_respondsToSelector(uVar8,"doubleValue");
      if ((auVar15 & (undefined  [16])0x1) != (undefined  [16])0x0) {
        objcMsg_setObject_forKeyedSubscript_(uVar4,auVar15._8_8_,uVar8,&cf_fetchedAt);
      }
      FUN_0002564c(&cf_HolidayLastAttempt);
      uVar9 = _objc_retainAutoreleasedReturnValue();
      auVar15 = _objc_opt_respondsToSelector(uVar9,"doubleValue");
      if ((auVar15 & (undefined  [16])0x1) != (undefined  [16])0x0) {
        objcMsg_setObject_forKeyedSubscript_(uVar4,auVar15._8_8_,uVar9,&cf_lastAttemptAt);
      }
      FUN_000256b0();
      uVar10 = _objc_retainAutoreleasedReturnValue();
      objcMsg_date(&_OBJC_CLASS___NSDate);
      auVar15 = _objc_retainAutoreleasedReturnValue();
      objcMsg_components_fromDate_(uVar10,auVar15._8_8_,4,auVar15._0_8_);
      uVar11 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar15._0_8_);
      _objc_release(uVar10);
      objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
      uVar10 = _objc_retainAutoreleasedReturnValue();
      lVar7 = objcMsg_year(uVar11);
      auVar15 = objcMsg_year(uVar11);
      uVar12 = auVar15._8_8_;
      if (lVar7 <= auVar15._0_8_ + 1) {
        do {
          objcMsg_stringByAppendingFormat_(&cf_HolidayETag,uVar12,&cf__ld);
          uVar12 = _objc_retainAutoreleasedReturnValue();
          FUN_0002564c();
          uVar13 = _objc_retainAutoreleasedReturnValue();
          uVar14 = _objc_opt_class(&_OBJC_CLASS___NSString);
          uVar6 = _objc_opt_isKindOfClass(uVar13,uVar14);
          if ((uVar6 & 1) != 0) {
            auVar15 = objcMsg_length(uVar13);
            if (auVar15._0_8_ != 0) {
              objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar15._8_8_,&cf__ld);
              auVar15 = _objc_retainAutoreleasedReturnValue();
              objcMsg_setObject_forKeyedSubscript_(uVar10,auVar15._8_8_,uVar13,auVar15._0_8_);
              _objc_release(auVar15._0_8_);
            }
          }
          _objc_release(uVar13);
          _objc_release(uVar12);
          auVar15 = objcMsg_year(uVar11);
          uVar12 = auVar15._8_8_;
          bVar1 = lVar7 <= auVar15._0_8_;
          lVar7 = lVar7 + 1;
        } while (bVar1);
      }
      auVar15 = objcMsg_count(uVar10);
      if (auVar15._0_8_ != 0) {
        objcMsg_setObject_forKeyedSubscript_(uVar4,auVar15._8_8_,uVar10,&cf_etags);
      }
      auVar15 = objcMsg_count(uVar4);
      if (auVar15._0_8_ != 0) {
        objcMsg_setObject_forKeyedSubscript_(uVar4,auVar15._8_8_,&PTR__OBJC_CLASS___NSConstantIntegerNumber_0005f8e8,
                     &cf_version);
        objcMsg_setState_(param_1,extraout_x1_00,uVar4);
        iVar2 = objcMsg_writeState(param_1);
        if (iVar2 != 0) {
          _CFPreferencesSetAppValue(&cf_HolidayCache,0,&cf_com_zhuifeng_dateinfo);
          _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
          _CFPreferencesSetAppValue(&cf_HolidayLastSuccess,0,&cf_com_zhuifeng_dateinfo);
          _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
          _CFPreferencesSetAppValue(&cf_HolidayLastAttempt,0,&cf_com_zhuifeng_dateinfo);
          _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
          lVar7 = objcMsg_year(uVar11);
          auVar15 = objcMsg_year(uVar11);
          uVar12 = auVar15._8_8_;
          if (lVar7 <= auVar15._0_8_ + 1) {
            do {
              objcMsg_stringByAppendingFormat_(&cf_HolidayETag,uVar12,&cf__ld);
              uVar12 = _objc_retainAutoreleasedReturnValue();
              _CFPreferencesSetAppValue(uVar12,0,&cf_com_zhuifeng_dateinfo);
              _CFPreferencesAppSynchronize(&cf_com_zhuifeng_dateinfo);
              _objc_release(uVar12);
              auVar15 = objcMsg_year(uVar11);
              uVar12 = auVar15._8_8_;
              bVar1 = lVar7 <= auVar15._0_8_;
              lVar7 = lVar7 + 1;
            } while (bVar1);
          }
        }
      }
      _objc_release(uVar10);
      _objc_release(uVar11);
      _objc_release(uVar9);
      _objc_release(uVar8);
      _objc_release(uVar5);
      _objc_release(uVar4);
    }
    objcMsg_state(param_1);
    lVar7 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar7 == 0) {
      objcMsg_dictionaryWithObject_forKey_(&_OBJC_CLASS___NSMutableDictionary,extraout_x1_01,
                   &PTR__OBJC_CLASS___NSConstantIntegerNumber_0005f8e8,&cf_version);
      auVar15 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setState_(param_1,auVar15._8_8_,auVar15._0_8_);
      _objc_release(auVar15._0_8_);
    }
    _objc_release(uVar3);
    return;
  }
  return;
}

/* ---- 0x25724  -_DIHolidayProvider_mutableETags_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_mutableETags_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  ulong uVar3;
  ID IVar4;
  undefined auVar5 [16];
  
  objcMsg_loadStateIfNeeded();
  objcMsg_state(param_1);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_objectForKeyedSubscript_(auVar5._0_8_,auVar5._8_8_,&cf_etags);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar5._0_8_);
  uVar2 = _objc_opt_class(&_OBJC_CLASS___NSMutableDictionary);
  uVar3 = _objc_opt_isKindOfClass(uVar1,uVar2);
  if ((uVar3 & 1) == 0) {
    uVar2 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
    uVar3 = _objc_opt_isKindOfClass(uVar1,uVar2);
    if ((uVar3 & 1) == 0) {
      objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
      uVar2 = _objc_retainAutoreleasedReturnValue();
    }
    else {
      uVar2 = objcMsg_mutableCopy(uVar1);
    }
    objcMsg_state(param_1);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setObject_forKeyedSubscript_(auVar5._0_8_,auVar5._8_8_,uVar2,&cf_etags);
    _objc_release(auVar5._0_8_);
  }
  else {
    uVar2 = _objc_retain(uVar1);
  }
  _objc_release(uVar1);
  IVar4 = _objc_autoreleaseReturnValue(uVar2);
  return IVar4;
}

/* ---- 0x25820  -_DIHolidayProvider_writeState_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayProvider::__DIHolidayProvider_writeState_(ID param_1,SEL param_2)

{
  long lVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 extraout_x1;
  bool bVar4;
  undefined auVar5 [16];
  undefined auVar6 [16];
  undefined8 local_48;
  undefined8 local_40;
  long local_38;
  
  local_38 = *(long *)PTR____stack_chk_guard_00050260;
  objcMsg_loadStateIfNeeded();
  objcMsg_state(param_1);
  lVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar1 == 0) {
    bVar4 = 0;
    goto LAB_000259a0;
  }
  objcMsg_defaultManager(&_OBJC_CLASS___NSFileManager);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringByDeletingLastPathComponent(&cf__var_mobile_Library_ApplicationSupport_DateInfo_holidays_plist);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  local_48 = *(undefined8 *)PTR__NSFileProtectionKey_00050180;
  local_40 = *(undefined8 *)PTR__NSFileProtectionCompleteUntilFirstUserAuthentication_00050178;
  objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar5._8_8_,&local_40,&local_48,1);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_createDirectoryAtPath_withIntermediateDirectories_attributes_error_(uVar2,auVar6._8_8_,auVar5._0_8_,1,auVar6._0_8_,0);
  _objc_release(auVar6._0_8_);
  _objc_release(auVar5._0_8_);
  objcMsg_state(param_1);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_dataWithPropertyList_format_options_error_(&_OBJC_CLASS___NSPropertyListSerialization,auVar5._8_8_,auVar5._0_8_,200,0,0);
  lVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar5._0_8_);
  if (lVar1 == 0) {
LAB_0002598c:
    bVar4 = 0;
  }
  else {
    uVar3 = objcMsg_writeToFile_options_error_(lVar1,extraout_x1,
                         &cf__var_mobile_Library_ApplicationSupport_DateInfo_holidays_plist,
                         0x40000001,0);
    if ((uVar3 & 1) == 0) {
      _DIWeatherLog(&cf_GPe_X_eNQeQ1Y_);
      goto LAB_0002598c;
    }
    bVar4 = 1;
  }
  _objc_release(lVar1);
  _objc_release(uVar2);
LAB_000259a0:
  if (*(long *)PTR____stack_chk_guard_00050260 == local_38) {
    return bVar4;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x259d4  -_DIHolidayProvider_periods_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_periods_(ID param_1,SEL param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  ID IVar10;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 uVar11;
  long lVar12;
  long lVar13;
  undefined auVar14 [16];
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
  iVar1 = objcMsg_cacheLoaded();
  if (iVar1 == 0) {
    objcMsg_setCacheLoaded_(param_1,extraout_x1,1);
    objcMsg_loadStateIfNeeded(param_1);
    objcMsg_state(param_1);
    auVar14 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectForKeyedSubscript_(auVar14._0_8_,auVar14._8_8_,&cf_periods);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar14._0_8_);
    uVar2 = _objc_opt_class(&_OBJC_CLASS___NSArray);
    uVar4 = _objc_opt_isKindOfClass(uVar3,uVar2);
    if ((uVar4 & 1) == 0) {
      uVar2 = 0;
    }
    else {
      objcMsg_array(&_OBJC_CLASS___NSMutableArray);
      uVar5 = _objc_retainAutoreleasedReturnValue();
      lStack_128 = 0;
      local_130 = 0;
      uStack_118 = 0;
      local_120 = (long *)0x0;
      uStack_108 = 0;
      local_110 = 0;
      uStack_f8 = 0;
      uStack_100 = 0;
      auVar14 = _objc_retain(uVar3);
      uVar2 = auVar14._0_8_;
      lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar2,auVar14._8_8_,&local_130,auStack_f0,0x10);
      if (lVar6 != 0) {
        lVar12 = *local_120;
        do {
          lVar13 = 0;
          do {
            if (*local_120 != lVar12) {
              _objc_enumerationMutation(uVar2);
            }
            uVar11 = *(undefined8 *)(lStack_128 + lVar13 * 8);
            uVar7 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
            auVar14 = _objc_opt_isKindOfClass(uVar11,uVar7);
            uVar7 = auVar14._8_8_;
            if ((auVar14 & (undefined  [16])0x1) != (undefined  [16])0x0) {
              objcMsg_objectForKeyedSubscript_(uVar11,uVar7,&cf_name);
              auVar14 = _objc_retainAutoreleasedReturnValue();
              uVar7 = auVar14._0_8_;
              objcMsg_objectForKeyedSubscript_(uVar11,auVar14._8_8_,&cf_start);
              auVar14 = _objc_retainAutoreleasedReturnValue();
              uVar8 = auVar14._0_8_;
              objcMsg_objectForKeyedSubscript_(uVar11,auVar14._8_8_,&cf_end);
              uVar11 = _objc_retainAutoreleasedReturnValue();
              uVar9 = _objc_opt_class(&_OBJC_CLASS___NSString);
              uVar4 = _objc_opt_isKindOfClass(uVar7,uVar9);
              if ((uVar4 & 1) != 0) {
                uVar9 = _objc_opt_class(&_OBJC_CLASS___NSDate);
                uVar4 = _objc_opt_isKindOfClass(uVar8,uVar9);
                if ((uVar4 & 1) != 0) {
                  uVar9 = _objc_opt_class(&_OBJC_CLASS___NSDate);
                  uVar4 = _objc_opt_isKindOfClass(uVar11,uVar9);
                  if ((uVar4 & 1) != 0) {
                    auVar14 = _objc_alloc_init(&objc::class_t::DIHolidayPeriod);
                    uVar9 = auVar14._0_8_;
                    objcMsg_setName_(uVar9,auVar14._8_8_,uVar7);
                    objcMsg_setStart_(uVar9,extraout_x1_00,uVar8);
                    objcMsg_setEnd_(uVar9,extraout_x1_01,uVar11);
                    objcMsg_addObject_(uVar5,extraout_x1_02,uVar9);
                    _objc_release(uVar9);
                  }
                }
              }
              _objc_release(uVar11);
              _objc_release(uVar8);
              _objc_release(uVar7);
              uVar7 = extraout_x1_03;
            }
            lVar13 = lVar13 + 1;
          } while (lVar6 != lVar13);
          lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar2,uVar7,&local_130,auStack_f0,0x10);
        } while (lVar6 != 0);
      }
      _objc_release(uVar2);
      FUN_00025d1c(uVar5);
      auVar14 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setCachedPeriods_(param_1,auVar14._8_8_,auVar14._0_8_);
      _objc_release(auVar14._0_8_);
      objcMsg_cachedPeriods(param_1);
      uVar2 = _objc_retainAutoreleasedReturnValue();
      _objc_release(uVar5);
    }
    _objc_release(uVar3);
  }
  else {
    objcMsg_cachedPeriods(param_1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    IVar10 = _objc_autoreleaseReturnValue(uVar2);
    return IVar10;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x25f30  -_DIHolidayProvider_storePeriods:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_storePeriods__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  long lVar6;
  undefined8 uVar7;
  long lVar8;
  undefined auVar9 [16];
  undefined auVar10 [16];
  undefined8 local_160;
  long lStack_158;
  long *local_150;
  undefined8 uStack_148;
  undefined8 local_140;
  undefined8 uStack_138;
  undefined8 uStack_130;
  undefined8 uStack_128;
  cfstringStruct *local_120;
  cfstringStruct *local_118;
  cfstringStruct *local_110;
  undefined8 local_108;
  undefined8 local_100;
  undefined8 local_f8;
  undefined auStack_f0 [128];
  long local_70;
  
  local_70 = *(long *)PTR____stack_chk_guard_00050260;
  auVar9 = _objc_retain(param_3);
  uVar1 = auVar9._0_8_;
  objcMsg_setCachedPeriods_(param_1,auVar9._8_8_,uVar1);
  objcMsg_setCacheLoaded_(param_1,extraout_x1,1);
  objcMsg_loadStateIfNeeded(param_1);
  auVar9 = objcMsg_count(uVar1);
  objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar9._8_8_,auVar9._0_8_);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  lStack_158 = 0;
  local_160 = 0;
  uStack_148 = 0;
  local_150 = (long *)0x0;
  uStack_138 = 0;
  local_140 = 0;
  uStack_128 = 0;
  uStack_130 = 0;
  auVar9 = _objc_retain(uVar1);
  uVar1 = auVar9._0_8_;
  lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar9._8_8_,&local_160,auStack_f0,0x10);
  if (lVar3 != 0) {
    lVar8 = *local_150;
    do {
      lVar6 = 0;
      do {
        if (*local_150 != lVar8) {
          _objc_enumerationMutation(uVar1);
        }
        uVar7 = *(undefined8 *)(lStack_158 + lVar6 * 8);
        local_120 = &cf_name;
        objcMsg_name(uVar7);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        local_118 = &cf_start;
        local_108 = uVar4;
        objcMsg_start(uVar7);
        uVar5 = _objc_retainAutoreleasedReturnValue();
        local_110 = &cf_end;
        local_100 = uVar5;
        objcMsg_end(uVar7);
        auVar9 = _objc_retainAutoreleasedReturnValue();
        local_f8 = auVar9._0_8_;
        objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar9._8_8_,&local_108,&local_120,3);
        auVar10 = _objc_retainAutoreleasedReturnValue();
        objcMsg_addObject_(uVar2,auVar10._8_8_,auVar10._0_8_);
        _objc_release(auVar10._0_8_);
        _objc_release(auVar9._0_8_);
        _objc_release(uVar5);
        _objc_release(uVar4);
        lVar6 = lVar6 + 1;
      } while (lVar3 != lVar6);
      lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_00,&local_160,auStack_f0,0x10);
    } while (lVar3 != 0);
  }
  _objc_release(uVar1);
  objcMsg_state(param_1);
  auVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setObject_forKeyedSubscript_(auVar9._0_8_,auVar9._8_8_,uVar2,&cf_periods);
  _objc_release(auVar9._0_8_);
  objcMsg_date(&_OBJC_CLASS___NSDate);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_timeIntervalSince1970();
  objcMsg_numberWithDouble_(&_OBJC_CLASS___NSNumber);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_state(param_1);
  auVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setObject_forKeyedSubscript_(auVar9._0_8_,auVar9._8_8_,uVar5,&cf_fetchedAt);
  _objc_release(auVar9._0_8_);
  _objc_release(uVar5);
  _objc_release(uVar4);
  objcMsg_writeState(param_1);
  _objc_release(uVar2);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_70) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x26200  -_DIHolidayProvider_periods:containYear:_ ---- */
/* Function Stack Size: 0x20 bytes */

bool DIHolidayProvider::__DIHolidayProvider_periods_containYear__
               (ID param_1,SEL param_2,ID param_3,long_long param_4)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  bool bVar3;
  long lVar4;
  long lVar5;
  undefined auVar6 [16];
  undefined auVar7 [16];
  undefined8 local_120;
  long lStack_118;
  long *local_110;
  undefined8 uStack_108;
  undefined8 local_100;
  undefined8 uStack_f8;
  undefined8 uStack_f0;
  undefined8 uStack_e8;
  undefined auStack_d8 [128];
  long local_58;
  
  local_58 = *(long *)PTR____stack_chk_guard_00050260;
  _objc_retain(param_3);
  lStack_118 = 0;
  local_120 = 0;
  uStack_108 = 0;
  local_110 = (long *)0x0;
  uStack_f8 = 0;
  local_100 = 0;
  uStack_e8 = 0;
  uStack_f0 = 0;
  auVar6 = _objc_retain();
  uVar1 = auVar6._0_8_;
  auVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar6._8_8_,&local_120,auStack_d8,0x10);
  if (auVar6._0_8_ != 0) {
    lVar4 = *local_110;
    do {
      uVar2 = auVar6._8_8_;
      lVar5 = 0;
      do {
        if (*local_110 != lVar4) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1;
        }
        auVar7 = objcMsg_period_isInYear_(param_1,uVar2,*(undefined8 *)(lStack_118 + lVar5 * 8),param_4);
        uVar2 = auVar7._8_8_;
        if ((auVar7 & (undefined  [16])0x1) != (undefined  [16])0x0) {
          bVar3 = 1;
          goto LAB_000262d8;
        }
        lVar5 = lVar5 + 1;
      } while (auVar6._0_8_ != lVar5);
      auVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,uVar2,&local_120,auStack_d8,0x10);
    } while (auVar6._0_8_ != 0);
  }
  bVar3 = 0;
LAB_000262d8:
  _objc_release(uVar1);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_58) {
    return bVar3;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x26324  -_DIHolidayProvider_period:isInYear:_ ---- */
/* Function Stack Size: 0x20 bytes */

bool DIHolidayProvider::__DIHolidayProvider_period_isInYear__
               (ID param_1,SEL param_2,ID param_3,long_long param_4)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long_long lVar4;
  undefined8 extraout_x1;
  
  uVar1 = _objc_retain(param_3);
  FUN_000256b0();
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_start(uVar1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar1);
  objcMsg_components_fromDate_(uVar2,extraout_x1,4,uVar3);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  _objc_release(uVar2);
  lVar4 = objcMsg_year(uVar1);
  _objc_release(uVar1);
  return (bool)(lVar4 == param_4);
}

/* ---- 0x263c8  -_DIHolidayProvider_currentCountdowns_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_currentCountdowns_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  long lVar2;
  long lVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  ID IVar7;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined auVar8 [16];
  undefined auVar9 [16];
  
  objcMsg_periods();
  uVar1 = _objc_retainAutoreleasedReturnValue();
  lVar2 = objcMsg_count();
  if (lVar2 == 0) {
    auVar8 = objcMsg_loggedBaselineOnce(param_1);
    if ((auVar8 & (undefined  [16])0x1) == (undefined  [16])0x0) {
      objcMsg_setLoggedBaselineOnce_(param_1,auVar8._8_8_,1);
      _DIWeatherLog(&cf_GPe_e_g0W_X_HQ_O_uQn_W_>f_y);
    }
    FUN_0002a218();
    auVar8 = _objc_retainAutoreleasedReturnValue();
    uVar6 = auVar8._0_8_;
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar8._8_8_,0xe);
    auVar8 = _objc_retainAutoreleasedReturnValue();
    uVar5 = auVar8._8_8_;
    lVar2 = 0;
    do {
      objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString,uVar5,
                   *(undefined8 *)((long)&PTR_s_2026_01_01_0005a5e8 + lVar2));
      auVar9 = _objc_retainAutoreleasedReturnValue();
      objcMsg_dateFromString_(uVar6,auVar9._8_8_,auVar9._0_8_);
      lVar3 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar9._0_8_);
      objcMsg_stringWithUTF8String_(&_OBJC_CLASS___NSString,extraout_x1,
                   *(undefined8 *)((long)&PTR_s_2026_01_03_0005a5f0 + lVar2));
      auVar9 = _objc_retainAutoreleasedReturnValue();
      objcMsg_dateFromString_(uVar6,auVar9._8_8_,auVar9._0_8_);
      lVar4 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar9._0_8_);
      if (lVar3 != 0 && lVar4 != 0) {
        auVar9 = _objc_alloc_init(&objc::class_t::DIHolidayPeriod);
        uVar5 = auVar9._0_8_;
        objcMsg_setName_(uVar5,auVar9._8_8_,
                     (&PTR_cf_CQe_0005a3a8)[*(long *)((long)&DAT_0005a5e0 + lVar2)]);
        objcMsg_setStart_(uVar5,extraout_x1_00,lVar3);
        objcMsg_setEnd_(uVar5,extraout_x1_01,lVar4);
        objcMsg_addObject_(auVar8._0_8_,extraout_x1_02,uVar5);
        _objc_release(uVar5);
      }
      _objc_release(lVar4);
      _objc_release(lVar3);
      lVar2 = lVar2 + 0x18;
      uVar5 = extraout_x1_03;
    } while (lVar2 != 0x150);
    _objc_release(uVar6);
    _objc_release(uVar1);
    uVar1 = auVar8._0_8_;
  }
  objcMsg_date(&_OBJC_CLASS___NSDate);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  FUN_000265d0(uVar1,uVar5);
  uVar6 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar5);
  _objc_release(uVar1);
  IVar7 = _objc_autoreleaseReturnValue(uVar6);
  return IVar7;
}

/* ---- 0x26904  -_DIHolidayProvider_setLockedOrBlanked:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayProvider::__DIHolidayProvider_setLockedOrBlanked__
               (ID param_1,SEL param_2,bool param_3)

{
  int iVar1;
  ulong uVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  long lVar5;
  long lVar6;
  undefined auVar7 [16];
  undefined8 local_140;
  long lStack_138;
  long *local_130;
  undefined8 uStack_128;
  undefined8 local_120;
  undefined8 uStack_118;
  undefined8 uStack_110;
  undefined8 uStack_108;
  undefined *local_100;
  undefined8 local_f8;
  code *local_f0;
  undefined *puStack_e8;
  undefined auStack_e0 [8];
  undefined local_d8;
  undefined auStack_d0 [8];
  undefined auStack_c8 [128];
  long local_48;
  
  local_48 = *(long *)PTR____stack_chk_guard_00050260;
  uVar2 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((uVar2 & 1) == 0) {
    _objc_initWeak(auStack_d0,param_1);
    local_100 = PTR___NSConcreteStackBlock_00050238;
    local_f8 = 0xc2000000;
    local_f0 = FUN_00026b28;
    puStack_e8 = &DAT_0005a400;
    _objc_copyWeak(auStack_e0,auStack_d0);
    local_d8 = (char)param_3;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_100);
    _objc_destroyWeak(auStack_e0);
    _objc_destroyWeak(auStack_d0);
  }
  else {
    *(char *)(param_1 + 9) = (char)param_3;
    if ((param_3 != 0) && (iVar1 = objcMsg_isFetching(param_1), iVar1 != 0)) {
      auVar7 = objcMsg_generation(param_1);
      objcMsg_setGeneration_(param_1,auVar7._8_8_,auVar7._0_8_ + 1);
      objcMsg_setFetching_(param_1,extraout_x1,0);
      uStack_118 = 0;
      local_120 = 0;
      uStack_108 = 0;
      uStack_110 = 0;
      lStack_138 = 0;
      local_140 = 0;
      uStack_128 = 0;
      local_130 = (long *)0x0;
      objcMsg_tasks(param_1);
      auVar7 = _objc_retainAutoreleasedReturnValue();
      uVar4 = auVar7._0_8_;
      lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar7._8_8_,&local_140,auStack_c8,0x10);
      if (lVar3 != 0) {
        lVar5 = *local_130;
        do {
          lVar6 = 0;
          do {
            if (*local_130 != lVar5) {
              _objc_enumerationMutation(uVar4);
            }
            objcMsg_cancel(*(undefined8 *)(lStack_138 + lVar6 * 8));
            lVar6 = lVar6 + 1;
          } while (lVar3 != lVar6);
          lVar3 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,extraout_x1_00,&local_140,auStack_c8,0x10);
        } while (lVar3 != 0);
      }
      _objc_release(uVar4);
      objcMsg_tasks(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_removeAllObjects();
      _objc_release(uVar4);
      objcMsg_onLoadingChanged(param_1);
      lVar3 = _objc_retainAutoreleasedReturnValue();
      _objc_release();
      if (lVar3 != 0) {
        objcMsg_onLoadingChanged(param_1);
        lVar3 = _objc_retainAutoreleasedReturnValue();
        (**(code **)(lVar3 + 0x10))(lVar3,0);
        _objc_release(lVar3);
      }
      _DIWeatherLog(&cf_GPeO_Sm_g_kTek);
    }
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_48) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x26b5c  -_DIHolidayProvider_refreshIfNeededWithReason:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_refreshIfNeededWithReason__
               (ID param_1,SEL param_2,ID param_3)

{
  uint uVar1;
  uint uVar2;
  int iVar3;
  uint uVar4;
  uint uVar5;
  undefined8 uVar6;
  ulong uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  long lVar10;
  long lVar11;
  long lVar12;
  undefined8 uVar13;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  cfstringStruct *pcVar14;
  uint uVar15;
  double dVar16;
  double dVar17;
  double dVar18;
  undefined auVar19 [16];
  undefined *local_b8;
  undefined8 local_b0;
  code *local_a8;
  undefined *puStack_a0;
  undefined8 local_98;
  undefined auStack_90 [8];
  undefined auStack_88 [8];
  
  uVar6 = _objc_retain(param_3);
  uVar7 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((uVar7 & 1) == 0) {
    _objc_initWeak(auStack_88,param_1);
    local_b8 = PTR___NSConcreteStackBlock_00050238;
    local_b0 = 0xc2000000;
    local_a8 = FUN_00026ed4;
    puStack_a0 = &DAT_0005a430;
    _objc_copyWeak(auStack_90,auStack_88);
    local_98 = _objc_retain(uVar6);
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_b8);
    _objc_release(local_98);
    _objc_destroyWeak(auStack_90);
    _objc_destroyWeak(auStack_88);
    goto LAB_00026e48;
  }
  iVar3 = _DIEnabled();
  if ((((iVar3 == 0) || (iVar3 = _DIHolidayCountdownEnabled(), iVar3 == 0)) ||
      (uVar7 = objcMsg_lockedOrBlanked(param_1), (uVar7 & 1) != 0)) ||
     (uVar7 = objcMsg_isFetching(param_1), (uVar7 & 1) != 0)) goto LAB_00026e48;
  objcMsg_date(&_OBJC_CLASS___NSDate);
  uVar8 = _objc_retainAutoreleasedReturnValue();
  dVar16 = (double)objcMsg_timeIntervalSince1970();
  uVar4 = objcMsg_isEqualToString_(uVar6,extraout_x1,&cf_Sb);
  dVar17 = (double)objcMsg_nextRetryAt(param_1);
  if ((dVar17 <= dVar16) || (uVar4 != 0)) {
    FUN_000256b0();
    auVar19 = _objc_retainAutoreleasedReturnValue();
    objcMsg_components_fromDate_(auVar19._0_8_,auVar19._8_8_,0xc,uVar8);
    uVar9 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar19._0_8_);
    lVar10 = objcMsg_year(uVar9);
    lVar11 = objcMsg_month(uVar9);
    objcMsg_periods(param_1);
    lVar12 = _objc_retainAutoreleasedReturnValue();
    objcMsg_loadStateIfNeeded(param_1);
    objcMsg_state(param_1);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectForKeyedSubscript_(auVar19._0_8_,auVar19._8_8_,&cf_fetchedAt);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    dVar17 = (double)objcMsg_doubleValue();
    _objc_release(uVar13);
    _objc_release(auVar19._0_8_);
    objcMsg_state(param_1);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectForKeyedSubscript_(auVar19._0_8_,auVar19._8_8_,&cf_lastAttemptAt);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    dVar18 = (double)objcMsg_doubleValue();
    _objc_release(uVar13);
    _objc_release(auVar19._0_8_);
    uVar5 = objcMsg_periods_containYear_(param_1,extraout_x1_00,lVar12,lVar10 + 1);
    uVar15 = (uint)(0.0 < dVar17 && lVar12 != 0);
    uVar1 = 0;
    if (2592000.0 <= dVar16 - dVar17) {
      uVar1 = uVar15;
    }
    uVar2 = 0;
    if (10 < lVar11) {
      uVar2 = uVar5 ^ 1;
    }
    uVar15 = uVar15 ^ 1;
    if ((((uVar15 != 0) || (uVar1 != 0)) || (uVar2 != 0)) &&
       ((((uVar2 & ((uVar4 | uVar15 | uVar1) ^ 0xffffffff)) != 1 || (dVar18 <= 0.0)) ||
        (86400.0 <= dVar16 - dVar18)))) {
      auVar19 = FUN_00026f08();
      uVar13 = auVar19._8_8_;
      if ((auVar19 & (undefined  [16])0x1) == (undefined  [16])0x0) {
        pcVar14 = &cf_GPeeQ___;
      }
      else {
        objcMsg_processInfo(&_OBJC_CLASS___NSProcessInfo);
        uVar13 = _objc_retainAutoreleasedReturnValue();
        iVar3 = objcMsg_isLowPowerModeEnabled();
        _objc_release(uVar13);
        if (iVar3 == 0) {
          objcMsg_beginFetchWithReason_(param_1,extraout_x1_01,uVar6);
          goto LAB_00026eb8;
        }
        pcVar14 = &cf_GPeNO5u_j__;
        uVar13 = extraout_x1_01;
      }
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar13,pcVar14);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar13);
    }
LAB_00026eb8:
    _objc_release(lVar12);
    _objc_release(uVar9);
  }
  _objc_release(uVar8);
LAB_00026e48:
  _objc_release(uVar6);
  return;
}

/* ---- 0x26fc0  -_DIHolidayProvider_requestWithURL:accept:etag:_ ---- */
/* Function Stack Size: 0x28 bytes */

ID DIHolidayProvider::__DIHolidayProvider_requestWithURL_accept_etag__
             (ID param_1,SEL param_2,ID param_3,ID param_4,ID param_5)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  ID IVar4;
  undefined8 extraout_x1;
  undefined8 uVar5;
  undefined auVar6 [16];
  
  uVar1 = _objc_retain(param_4);
  auVar6 = _objc_retain(param_5);
  uVar2 = auVar6._0_8_;
  objcMsg_requestWithURL_cachePolicy_timeoutInterval_(0x4018000000000000,&_OBJC_CLASS___NSMutableURLRequest,auVar6._8_8_,param_3,1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  auVar6 = objcMsg_length(uVar1);
  uVar5 = auVar6._8_8_;
  if (auVar6._0_8_ != 0) {
    objcMsg_setValue_forHTTPHeaderField_(uVar3,uVar5,uVar1,&cf_Accept);
    uVar5 = extraout_x1;
  }
  objcMsg_setValue_forHTTPHeaderField_(uVar3,uVar5,
               &
               cf_Mozilla_5_0_iPhone_CPUiPhoneOS16_5likeMacOSX_AppleWebKit_605_1_15_KHTML_likeGecko_Mobile_15E148
               ,&cf_User_Agent);
  auVar6 = objcMsg_length(uVar2);
  if (auVar6._0_8_ != 0) {
    objcMsg_setValue_forHTTPHeaderField_(uVar3,auVar6._8_8_,uVar2,&cf_If_None_Match);
  }
  _objc_release(uVar2);
  _objc_release(uVar1);
  IVar4 = _objc_autoreleaseReturnValue(uVar3);
  return IVar4;
}

/* ---- 0x27090  -_DIHolidayProvider_beginFetchWithReason:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_beginFetchWithReason__
               (ID param_1,SEL param_2,ID param_3)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  ulong uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  long lVar11;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 uVar12;
  undefined auVar13 [16];
  undefined auVar14 [16];
  undefined auVar15 [16];
  undefined *local_e8;
  undefined8 local_e0;
  code *local_d8;
  undefined *puStack_d0;
  undefined8 local_c8;
  undefined8 local_c0;
  undefined auStack_b8 [8];
  long local_b0;
  long local_a8;
  undefined8 local_a0;
  undefined auStack_98 [8];
  undefined8 local_90;
  undefined8 local_88;
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  uVar2 = _objc_retain(param_3);
  FUN_000256b0();
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_date(&_OBJC_CLASS___NSDate);
  auVar13 = _objc_retainAutoreleasedReturnValue();
  objcMsg_components_fromDate_(uVar3,auVar13._8_8_,4,auVar13._0_8_);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar13._0_8_);
  _objc_release(uVar3);
  auVar13 = objcMsg_year(uVar4);
  lVar11 = auVar13._0_8_;
  objcMsg_numberWithInteger_(&_OBJC_CLASS___NSNumber,auVar13._8_8_,lVar11);
  auVar13 = _objc_retainAutoreleasedReturnValue();
  local_90 = auVar13._0_8_;
  objcMsg_numberWithInteger_(&_OBJC_CLASS___NSNumber,auVar13._8_8_,lVar11 + 1);
  auVar14 = _objc_retainAutoreleasedReturnValue();
  local_88 = auVar14._0_8_;
  objcMsg_arrayWithObjects_count_(&_OBJC_CLASS___NSArray,auVar14._8_8_,&local_90,2);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar14._0_8_);
  _objc_release(auVar13._0_8_);
  objcMsg_periods(param_1);
  auVar13 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFetching_(param_1,auVar13._8_8_,1);
  auVar14 = objcMsg_generation(param_1);
  lVar1 = auVar14._0_8_ + 1;
  objcMsg_setGeneration_(param_1,auVar14._8_8_,lVar1);
  uVar12 = _CFAbsoluteTimeGetCurrent();
  objcMsg_loadStateIfNeeded(param_1);
  objcMsg_onLoadingChanged(param_1);
  lVar6 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  uVar3 = extraout_x1;
  if (lVar6 != 0) {
    objcMsg_onLoadingChanged(param_1);
    lVar6 = _objc_retainAutoreleasedReturnValue();
    (**(code **)(lVar6 + 0x10))(lVar6,1);
    _objc_release(lVar6);
    uVar3 = extraout_x1_00;
  }
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar3,&cf_GPe);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _DIWeatherLog();
  _objc_release(uVar3);
  auVar14 = objcMsg_count(auVar13._0_8_);
  uVar3 = auVar14._8_8_;
  if (auVar14._0_8_ == 0) {
    uVar7 = 0;
  }
  else {
    objcMsg_state(param_1);
    auVar14 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectForKeyedSubscript_(auVar14._0_8_,auVar14._8_8_,&cf_etags);
    auVar15 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectForKeyedSubscript_(auVar15._0_8_,auVar15._8_8_,&cf_ics);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar15._0_8_);
    _objc_release(auVar14._0_8_);
    uVar7 = _objc_opt_class(&_OBJC_CLASS___NSString);
    uVar8 = _objc_opt_isKindOfClass(uVar3,uVar7);
    if (((uVar8 & 1) == 0) || (lVar6 = objcMsg_length(uVar3), lVar6 == 0)) {
      uVar7 = 0;
    }
    else {
      uVar7 = _objc_retain(uVar3);
    }
    _objc_release(uVar3);
    uVar3 = extraout_x1_01;
  }
  objcMsg_URLWithString_(&_OBJC_CLASS___NSURL,uVar3,&cf_https___calendars_icloud_com_holidays_cn_zh_ics);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _objc_initWeak(auStack_98,param_1);
  objcMsg_session(param_1);
  auVar14 = _objc_retainAutoreleasedReturnValue();
  objcMsg_requestWithURL_accept_etag_(param_1,auVar14._8_8_,uVar3,&cf_text_calendar____,uVar7);
  uVar9 = _objc_retainAutoreleasedReturnValue();
  local_e8 = PTR___NSConcreteStackBlock_00050238;
  local_e0 = 0xc2000000;
  local_d8 = FUN_0002752c;
  puStack_d0 = &DAT_0005a490;
  local_b0 = lVar11;
  _objc_copyWeak(auStack_b8,auStack_98);
  local_a8 = lVar1;
  uVar10 = _objc_retain(auVar13._0_8_);
  local_c8 = uVar10;
  local_a0 = uVar12;
  auVar13 = _objc_retain(uVar5);
  uVar5 = auVar13._0_8_;
  local_c0 = uVar5;
  objcMsg_dataTaskWithRequest_completionHandler_(auVar14._0_8_,auVar13._8_8_,uVar9,&local_e8);
  lVar11 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar9);
  _objc_release(auVar14._0_8_);
  if (lVar11 == 0) {
    objcMsg_beginFallbackJSONFetchForYears_generation_startedAt_(uVar12,param_1,extraout_x1_02,uVar5,lVar1);
  }
  else {
    objcMsg_tasks(param_1);
    auVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addObject_(auVar13._0_8_,auVar13._8_8_,lVar11);
    _objc_release(auVar13._0_8_);
    objcMsg_resume(lVar11);
  }
  _objc_release(lVar11);
  _objc_release(local_c0);
  _objc_release(local_c8);
  _objc_destroyWeak(auStack_b8);
  _objc_destroyWeak(auStack_98);
  _objc_release(uVar3);
  _objc_release(uVar7);
  _objc_release(uVar10);
  _objc_release(uVar5);
  _objc_release(uVar4);
  _objc_release(uVar2);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_80) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x2818c  -_DIHolidayProvider_beginFallbackJSONFetchForYears:generation:startedAt:_ ---- */
/* Function Stack Size: 0x28 bytes */

void DIHolidayProvider::__DIHolidayProvider_beginFallbackJSONFetchForYears_generation_startedAt__
               (ID param_1,SEL param_2,ID param_3,unsigned_long_long param_4,double param_5)

{
  undefined8 uVar1;
  unsigned_long_long uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 extraout_x1;
  long lVar8;
  long lVar9;
  undefined8 uVar10;
  undefined auVar11 [16];
  undefined *local_1f0;
  undefined8 local_1e8;
  code *local_1e0;
  undefined *puStack_1d8;
  undefined8 local_1d0;
  undefined8 local_1c8;
  undefined8 uStack_1c0;
  undefined8 *local_1b8;
  undefined8 *local_1b0;
  undefined auStack_1a8 [8];
  unsigned_long_long local_1a0;
  double local_198;
  undefined8 local_190;
  long lStack_188;
  long *local_180;
  undefined8 uStack_178;
  undefined8 local_170;
  undefined8 uStack_168;
  undefined8 uStack_160;
  undefined8 uStack_158;
  undefined auStack_148 [8];
  undefined8 local_140;
  undefined8 *puStack_138;
  undefined8 local_130;
  undefined local_128;
  undefined8 local_120;
  undefined8 *puStack_118;
  undefined8 local_110;
  undefined8 local_108;
  undefined auStack_100 [128];
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_retain(param_3);
  uVar2 = objcMsg_generation(param_1);
  if (uVar2 == param_4) {
    objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_set(&_OBJC_CLASS___NSMutableSet);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    puStack_118 = &local_120;
    local_120 = 0;
    local_110 = 0x2020000000;
    local_108 = objcMsg_count(uVar1);
    puStack_138 = &local_140;
    local_140 = 0;
    local_130 = 0x2020000000;
    local_128 = 0;
    _objc_initWeak(auStack_148,param_1);
    uStack_168 = 0;
    local_170 = 0;
    uStack_158 = 0;
    uStack_160 = 0;
    lStack_188 = 0;
    local_190 = 0;
    uStack_178 = 0;
    local_180 = (long *)0x0;
    auVar11 = _objc_retain(uVar1);
    uVar5 = auVar11._0_8_;
    lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar5,auVar11._8_8_,&local_190,auStack_100,0x10);
    if (lVar6 != 0) {
      lVar8 = *local_180;
      do {
        lVar9 = 0;
        do {
          if (*local_180 != lVar8) {
            _objc_enumerationMutation(uVar5);
          }
          uVar10 = *(undefined8 *)(lStack_188 + lVar9 * 8);
          uVar7 = objcMsg_integerValue(uVar10);
          local_1f0 = PTR___NSConcreteStackBlock_00050238;
          local_1e8 = 0xc2000000;
          local_1e0 = FUN_00028460;
          puStack_1d8 = &DAT_0005a4f0;
          _objc_copyWeak(auStack_1a8,auStack_148);
          local_1b8 = &local_140;
          local_1a0 = param_4;
          local_1d0 = _objc_retain(uVar4);
          auVar11 = _objc_retain(uVar3);
          local_1c8 = auVar11._0_8_;
          local_1b0 = &local_120;
          uStack_1c0 = uVar10;
          local_198 = param_5;
          objcMsg_fetchFallbackYear_generation_sourceIndex_completion_(param_1,auVar11._8_8_,uVar7,param_4,0,&local_1f0);
          _objc_release(local_1c8);
          _objc_release(local_1d0);
          _objc_destroyWeak(auStack_1a8);
          lVar9 = lVar9 + 1;
        } while (lVar6 != lVar9);
        lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar5,extraout_x1,&local_190,auStack_100,0x10);
      } while (lVar6 != 0);
    }
    _objc_release(uVar5);
    _objc_destroyWeak(auStack_148);
    __Block_object_dispose(&local_140,8);
    __Block_object_dispose(&local_120,8);
    _objc_release(uVar4);
    _objc_release(uVar3);
  }
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_80) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x28b38  -_DIHolidayProvider_fetchFallbackYear:generation:sourceIndex:completion:_ ---- */
/* Function Stack Size: 0x30 bytes */

void DIHolidayProvider::__DIHolidayProvider_fetchFallbackYear_generation_sourceIndex_completion__
               (ID param_1,SEL param_2,long_long param_3,unsigned_long_long param_4,
               unsigned_long_long param_5,ID param_6,undefined4 param_7)

{
  cfstringStruct *pcVar1;
  cfstringStruct *pcVar2;
  int iVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  ulong uVar8;
  long lVar9;
  undefined8 uVar10;
  long lVar11;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined auVar12 [16];
  undefined auVar13 [16];
  undefined auVar14 [16];
  undefined *local_c8;
  undefined8 local_c0;
  code *local_b8;
  undefined *puStack_b0;
  cfstringStruct *local_a8;
  undefined8 local_a0;
  undefined8 local_98;
  undefined auStack_90 [8];
  unsigned_long_long local_88;
  unsigned_long_long local_80;
  long_long local_78;
  undefined auStack_70 [16];
  
  auVar12 = _objc_retain(param_6);
  lVar4 = auVar12._0_8_;
  if (param_5 < 2) {
    pcVar1 = &cf_https___api_jiejiariapi_com_v1_holidays__ld;
    if (param_5 != 0) {
      pcVar1 = &cf_https___timor_tech_api_holiday_year__ld_;
    }
    pcVar2 = &cf_jiejiariapi;
    if (param_5 != 0) {
      pcVar2 = &cf_timor_tech;
    }
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar12._8_8_,pcVar1);
    auVar12 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar12._8_8_,&cf_____ld);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_periods(param_1);
    auVar13 = _objc_retainAutoreleasedReturnValue();
    iVar3 = objcMsg_periods_containYear_(param_1,auVar13._8_8_,auVar13._0_8_,param_3);
    _objc_release(auVar13._0_8_);
    if (iVar3 == 0) {
      uVar7 = 0;
      uVar6 = extraout_x1;
    }
    else {
      objcMsg_state(param_1);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectForKeyedSubscript_(auVar13._0_8_,auVar13._8_8_,&cf_etags);
      auVar14 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectForKeyedSubscript_(auVar14._0_8_,auVar14._8_8_,uVar5);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar14._0_8_);
      _objc_release(auVar13._0_8_);
      uVar7 = _objc_opt_class(&_OBJC_CLASS___NSString);
      uVar8 = _objc_opt_isKindOfClass(uVar6,uVar7);
      if (((uVar8 & 1) == 0) || (lVar9 = objcMsg_length(uVar6), lVar9 == 0)) {
        uVar7 = 0;
      }
      else {
        uVar7 = _objc_retain(uVar6);
      }
      _objc_release(uVar6);
      uVar6 = extraout_x1_00;
    }
    objcMsg_URLWithString_(&_OBJC_CLASS___NSURL,uVar6,auVar12._0_8_);
    auVar13 = _objc_retainAutoreleasedReturnValue();
    lVar9 = auVar13._0_8_;
    if (lVar9 == 0) {
      objcMsg_fetchFallbackYear_generation_sourceIndex_completion_(param_1,auVar13._8_8_,param_3,param_4,param_5 + 1,lVar4);
    }
    else {
      _objc_initWeak(auStack_70,param_1);
      objcMsg_session(param_1);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_requestWithURL_accept_etag_(param_1,auVar13._8_8_,lVar9,&cf_application_json,uVar7);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      local_c8 = PTR___NSConcreteStackBlock_00050238;
      local_c0 = 0xc2000000;
      local_b8 = FUN_00028ef8;
      puStack_b0 = &DAT_0005a550;
      local_88 = param_5;
      _objc_copyWeak(auStack_90,auStack_70);
      local_80 = param_4;
      uVar10 = _objc_retain(lVar4);
      local_a8 = pcVar2;
      local_98 = uVar10;
      auVar14 = _objc_retain(uVar5);
      local_a0 = auVar14._0_8_;
      local_78 = param_3;
      objcMsg_dataTaskWithRequest_completionHandler_(auVar13._0_8_,auVar14._8_8_,uVar6,&local_c8);
      lVar11 = _objc_retainAutoreleasedReturnValue();
      _objc_release(uVar6);
      _objc_release(auVar13._0_8_);
      if (lVar11 == 0) {
        objcMsg_fetchFallbackYear_generation_sourceIndex_completion_(param_1,extraout_x1_01,param_3,param_4,param_5 + 1,uVar10);
      }
      else {
        objcMsg_tasks(param_1);
        auVar13 = _objc_retainAutoreleasedReturnValue();
        objcMsg_addObject_(auVar13._0_8_,auVar13._8_8_,lVar11);
        _objc_release(auVar13._0_8_);
        objcMsg_resume(lVar11);
      }
      _objc_release(lVar11);
      _objc_release(local_a0);
      _objc_release(local_a8);
      _objc_release(local_98);
      _objc_destroyWeak(auStack_90);
      _objc_destroyWeak(auStack_70);
    }
    _objc_release(lVar9);
    _objc_release(uVar7);
    _objc_release(uVar5);
    _objc_release(auVar12._0_8_);
  }
  else {
    (**(code **)(lVar4 + 0x10))(lVar4,0,0,0,0,0,0);
  }
  _objc_release(lVar4);
  return;
}

/* ---- 0x29918  -_DIHolidayProvider_completeSuccessWithPeriods:sourceName:startedAt:generation:_ ---- */
/* Function Stack Size: 0x30 bytes */

void DIHolidayProvider::
     __DIHolidayProvider_completeSuccessWithPeriods_sourceName_startedAt_generation__
               (ID param_1,SEL param_2,ID param_3,ID param_4,double param_5,
               unsigned_long_long param_6)

{
  undefined8 uVar1;
  undefined8 uVar2;
  unsigned_long_long uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  long lVar8;
  long lVar9;
  undefined8 uVar10;
  undefined auVar11 [16];
  undefined auVar12 [16];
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
  uVar1 = _objc_retain(param_3);
  uVar2 = _objc_retain(param_4);
  uVar3 = objcMsg_generation(param_1);
  if (uVar3 == param_6) {
    objcMsg_tasks(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_removeAllObjects();
    _objc_release(uVar4);
    objcMsg_setFetching_(param_1,extraout_x1,0);
    objcMsg_date(&_OBJC_CLASS___NSDate);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_timeIntervalSince1970();
    objcMsg_numberWithDouble_(&_OBJC_CLASS___NSNumber);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_state(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setObject_forKeyedSubscript_(auVar11._0_8_,auVar11._8_8_,uVar5,&cf_lastAttemptAt);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar5);
    _objc_release(uVar4);
    objcMsg_storePeriods_(param_1,extraout_x1_00,uVar1);
    objcMsg_setFailureCount_(param_1,extraout_x1_01,0);
    objcMsg_setNextRetryAt_(0,param_1);
    objcMsg_date(&_OBJC_CLASS___NSDate);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    FUN_000265d0(uVar1,uVar4);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    _objc_release(uVar4);
    objcMsg_array(&_OBJC_CLASS___NSMutableArray);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    lStack_138 = 0;
    local_140 = 0;
    uStack_128 = 0;
    local_130 = (long *)0x0;
    uStack_118 = 0;
    local_120 = 0;
    uStack_108 = 0;
    uStack_110 = 0;
    auVar11 = _objc_retain(uVar5);
    uVar5 = auVar11._0_8_;
    lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar5,auVar11._8_8_,&local_140,auStack_100,0x10);
    if (lVar6 != 0) {
      lVar8 = *local_130;
      do {
        lVar9 = 0;
        do {
          if (*local_130 != lVar8) {
            _objc_enumerationMutation(uVar5);
          }
          uVar10 = *(undefined8 *)(lStack_138 + lVar9 * 8);
          objcMsg_name(uVar10);
          uVar7 = _objc_retainAutoreleasedReturnValue();
          objcMsg_detail(uVar10);
          auVar11 = _objc_retainAutoreleasedReturnValue();
          objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar11._8_8_,&cf_____);
          auVar12 = _objc_retainAutoreleasedReturnValue();
          objcMsg_addObject_(uVar4,auVar12._8_8_,auVar12._0_8_);
          _objc_release(auVar12._0_8_);
          _objc_release(auVar11._0_8_);
          _objc_release(uVar7);
          lVar9 = lVar9 + 1;
        } while (lVar6 != lVar9);
        lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar5,extraout_x1_02,&local_140,auStack_100,0x10);
      } while (lVar6 != 0);
    }
    _objc_release(uVar5);
    _CFAbsoluteTimeGetCurrent();
    objcMsg_count(uVar1);
    auVar11 = objcMsg_count(uVar4);
    if (auVar11._0_8_ == 0) {
      auVar12._8_8_ = auVar11._8_8_;
      auVar12._0_8_ = &cf_e;
    }
    else {
      objcMsg_componentsJoinedByString_(uVar4,auVar11._8_8_,&cf__);
      auVar12 = _objc_retainAutoreleasedReturnValue();
    }
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar12._8_8_,&cf_GPeTekbR_);
    uVar7 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar7);
    if (auVar11._0_8_ != 0) {
      _objc_release(auVar12._0_8_);
    }
    objcMsg_onUpdate(param_1);
    lVar6 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar6 != 0) {
      objcMsg_onUpdate(param_1);
      lVar6 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar6 + 0x10))(lVar6,uVar5);
      _objc_release(lVar6);
    }
    objcMsg_onLoadingChanged(param_1);
    lVar6 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar6 != 0) {
      objcMsg_onLoadingChanged(param_1);
      lVar6 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar6 + 0x10))(lVar6,0);
      _objc_release(lVar6);
    }
    _objc_release(uVar4);
    _objc_release(uVar5);
  }
  _objc_release(uVar2);
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_80) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x29d34  -_DIHolidayProvider_completeFailureWithGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_completeFailureWithGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  int iVar1;
  unsigned_long_long uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  double dVar6;
  double dVar7;
  undefined auVar8 [16];
  
  uVar2 = objcMsg_generation();
  if (uVar2 == param_3) {
    objcMsg_tasks(param_1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_removeAllObjects();
    _objc_release(uVar3);
    objcMsg_setFetching_(param_1,extraout_x1,0);
    auVar8 = objcMsg_failureCount(param_1);
    objcMsg_setFailureCount_(param_1,auVar8._8_8_,auVar8._0_8_ + 1);
    lVar4 = objcMsg_failureCount(param_1);
    dVar7 = *(double *)(&DAT_00033700 + (ulong)(2 < lVar4) * 8);
    auVar8 = objcMsg_failureCount(param_1);
    if (2 < auVar8._0_8_) {
      objcMsg_setFailureCount_(param_1,auVar8._8_8_,0);
    }
    objcMsg_date(&_OBJC_CLASS___NSDate);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    dVar6 = (double)objcMsg_timeIntervalSince1970();
    objcMsg_setNextRetryAt_(dVar7 + dVar6,param_1);
    _objc_release(uVar3);
    objcMsg_loadStateIfNeeded(param_1);
    objcMsg_date(&_OBJC_CLASS___NSDate);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_timeIntervalSince1970();
    objcMsg_numberWithDouble_(&_OBJC_CLASS___NSNumber);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_state(param_1);
    auVar8 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setObject_forKeyedSubscript_(auVar8._0_8_,auVar8._8_8_,uVar5,&cf_lastAttemptAt);
    _objc_release(auVar8._0_8_);
    _objc_release(uVar5);
    _objc_release(uVar3);
    objcMsg_defaultManager(&_OBJC_CLASS___NSFileManager);
    auVar8 = _objc_retainAutoreleasedReturnValue();
    iVar1 = objcMsg_fileExistsAtPath_(auVar8._0_8_,auVar8._8_8_,
                         &cf__var_mobile_Library_ApplicationSupport_DateInfo_holidays_plist);
    _objc_release(auVar8._0_8_);
    uVar3 = extraout_x1_00;
    if (iVar1 != 0) {
      objcMsg_writeState(param_1);
      uVar3 = extraout_x1_01;
    }
    objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar3,&cf_GPeTek1Y_R);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    _DIWeatherLog();
    _objc_release(uVar3);
    objcMsg_onLoadingChanged(param_1);
    lVar4 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar4 != 0) {
      objcMsg_onLoadingChanged(param_1);
      lVar4 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar4 + 0x10))(lVar4,0);
      _objc_release(lVar4);
      return;
    }
  }
  return;
}

/* ---- 0x29f68  -_DIHolidayProvider_onUpdate_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_onUpdate_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x29f70  -_DIHolidayProvider_setOnUpdate:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setOnUpdate__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x29f78  -_DIHolidayProvider_isFetching_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayProvider::__DIHolidayProvider_isFetching_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 8);
}

/* ---- 0x29f80  -_DIHolidayProvider_setFetching:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayProvider::__DIHolidayProvider_setFetching__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 8) = (char)param_3;
  return;
}

/* ---- 0x29f88  -_DIHolidayProvider_onLoadingChanged_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_onLoadingChanged_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x29f90  -_DIHolidayProvider_setOnLoadingChanged:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setOnLoadingChanged__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x29f98  -_DIHolidayProvider_session_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_session_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x20);
}

/* ---- 0x29fa0  -_DIHolidayProvider_setSession:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setSession__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x20,param_3);
  return;
}

/* ---- 0x29fac  -_DIHolidayProvider_tasks_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_tasks_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x28);
}

/* ---- 0x29fb4  -_DIHolidayProvider_setTasks:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setTasks__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x28,param_3);
  return;
}

/* ---- 0x29fc0  -_DIHolidayProvider_lockedOrBlanked_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayProvider::__DIHolidayProvider_lockedOrBlanked_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 9);
}

/* ---- 0x29fc8  -_DIHolidayProvider_nextRetryAt_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIHolidayProvider::__DIHolidayProvider_nextRetryAt_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + 0x30);
}

/* ---- 0x29fd0  -_DIHolidayProvider_setNextRetryAt:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setNextRetryAt__(ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + 0x30) = param_3;
  return;
}

/* ---- 0x29fd8  -_DIHolidayProvider_failureCount_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DIHolidayProvider::__DIHolidayProvider_failureCount_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x38);
}

/* ---- 0x29fe0  -_DIHolidayProvider_setFailureCount:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setFailureCount__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x38) = param_3;
  return;
}

/* ---- 0x29fe8  -_DIHolidayProvider_generation_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DIHolidayProvider::__DIHolidayProvider_generation_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x40);
}

/* ---- 0x29ff0  -_DIHolidayProvider_setGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x40) = param_3;
  return;
}

/* ---- 0x29ff8  -_DIHolidayProvider_cachedPeriods_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_cachedPeriods_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x48);
}

/* ---- 0x2a000  -_DIHolidayProvider_setCachedPeriods:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setCachedPeriods__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x48,param_3);
  return;
}

/* ---- 0x2a00c  -_DIHolidayProvider_cacheLoaded_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayProvider::__DIHolidayProvider_cacheLoaded_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 10);
}

/* ---- 0x2a014  -_DIHolidayProvider_setCacheLoaded:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayProvider::__DIHolidayProvider_setCacheLoaded__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 10) = (char)param_3;
  return;
}

/* ---- 0x2a01c  -_DIHolidayProvider_state_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayProvider::__DIHolidayProvider_state_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x50);
}

/* ---- 0x2a024  -_DIHolidayProvider_setState:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayProvider::__DIHolidayProvider_setState__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x50,param_3);
  return;
}

/* ---- 0x2a030  -_DIHolidayProvider_stateLoaded_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayProvider::__DIHolidayProvider_stateLoaded_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xb);
}

/* ---- 0x2a038  -_DIHolidayProvider_setStateLoaded:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayProvider::__DIHolidayProvider_setStateLoaded__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xb) = (char)param_3;
  return;
}

/* ---- 0x2a040  -_DIHolidayProvider_loggedBaselineOnce_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayProvider::__DIHolidayProvider_loggedBaselineOnce_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xc);
}

/* ---- 0x2a048  -_DIHolidayProvider_setLoggedBaselineOnce:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayProvider::__DIHolidayProvider_setLoggedBaselineOnce__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xc) = (char)param_3;
  return;
}

/* ---- 0x2a050  -_DIHolidayProvider_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayProvider::__DIHolidayProvider__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0x50,0);
  _objc_storeStrong(param_1 + 0x48,0);
  _objc_storeStrong(param_1 + 0x28,0);
  _objc_storeStrong(param_1 + 0x20,0);
  _objc_storeStrong(param_1 + 0x18,0);
  _objc_storeStrong(param_1 + 0x10,0);
  return;
}
