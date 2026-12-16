//
//  DIWeatherProvider —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x1a93c  +_DIWeatherProvider_sharedProvider_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_sharedProvider_(ID param_1,SEL param_2)

{
  ID IVar1;
  SEL extraout_x1;
  undefined *local_38;
  undefined8 local_30;
  code *local_28;
  undefined *puStack_20;
  ID local_18;
  
  local_38 = PTR___NSConcreteStackBlock_00050238;
  local_30 = 0xc0000000;
  local_28 = FUN_0001a9b0;
  puStack_20 = &DAT_00050d00;
  local_18 = param_1;
  if (DAT_00066300 != -1) {
    _dispatch_once(&DAT_00066300,&local_38);
    param_2 = extraout_x1;
  }
  IVar1 = _objc_retainAutoreleaseReturnValue(DAT_000662f8,param_2);
  return IVar1;
}

/* ---- 0x1a9d8  -_DIWeatherProvider_init_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_init_(ID param_1,SEL param_2)

{
  ID IVar1;
  ID local_20;
  class_t *pcStack_18;
  
  pcStack_18 = &objc::class_t::DIWeatherProvider;
  local_20 = param_1;
  IVar1 = _objc_msgSendSuper2(&local_20,"init");
  if (IVar1 != 0) {
    *(undefined8 *)(IVar1 + 0x30) = 0x408c200000000000;
    *(undefined *)(IVar1 + 0xb) = 0;
    *(undefined8 *)(IVar1 + 0x60) = 0;
    *(undefined8 *)(IVar1 + 0x90) = 0;
  }
  return IVar1;
}

/* ---- 0x1aa28  -_DIWeatherProvider_dealloc_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_dealloc_(ID param_1,SEL param_2)

{
  ID local_30;
  class_t *pcStack_28;
  
  objcMsg_stopTimer();
  objcMsg_cancelActiveHTTPFetch(param_1);
  objcMsg_invalidateAndCancel(*(undefined8 *)(param_1 + 0xa0));
  pcStack_28 = &objc::class_t::DIWeatherProvider;
  local_30 = param_1;
  _objc_msgSendSuper2(&local_30,"dealloc");
  return;
}

/* ---- 0x1aa7c  -_DIWeatherProvider_ensureCaiyunSession_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_ensureCaiyunSession_(ID param_1,SEL param_2)

{
  long lVar1;
  undefined8 uVar2;
  ID IVar3;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined auVar4 [16];
  
  objcMsg_caiyunSession();
  lVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar1 == 0) {
    objcMsg_ephemeralSessionConfiguration(&_OBJC_CLASS___NSURLSessionConfiguration);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTimeoutIntervalForRequest_(0x4028000000000000);
    objcMsg_setTimeoutIntervalForResource_(0x402e000000000000,uVar2);
    objcMsg_setWaitsForConnectivity_(uVar2,extraout_x1,0);
    objcMsg_setHTTPMaximumConnectionsPerHost_(uVar2,extraout_x1_00,1);
    objcMsg_setRequestCachePolicy_(uVar2,extraout_x1_01,1);
    objcMsg_setURLCache_(uVar2,extraout_x1_02,0);
    objcMsg_sessionWithConfiguration_(&_OBJC_CLASS___NSURLSession,extraout_x1_03,uVar2);
    auVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCaiyunSession_(param_1,auVar4._8_8_,auVar4._0_8_);
    _objc_release(auVar4._0_8_);
    _objc_release(uVar2);
  }
  IVar3 = objcMsg_caiyunSession(param_1);
  return IVar3;
}

/* ---- 0x1ab50  -_DIWeatherProvider_cancelActiveHTTPFetch_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_cancelActiveHTTPFetch_(ID param_1,SEL param_2)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  
  objcMsg_activeCaiyunTask();
  lVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar1 != 0) {
    objcMsg_activeCaiyunTask(param_1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_cancel();
    _objc_release(uVar2);
    objcMsg_setActiveCaiyunTask_(param_1,extraout_x1,0);
    return;
  }
  return;
}

/* ---- 0x1abb8  -_DIWeatherProvider_networkUsableNow_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_networkUsableNow_(ID param_1,SEL param_2)

{
  int iVar1;
  uint uVar2;
  uint local_14;
  
  if (DAT_00066308 == 0) {
    uVar2 = 1;
  }
  else {
    local_14 = 0;
    iVar1 = _SCNetworkReachabilityGetFlags(DAT_00066308,&local_14);
    uVar2 = (uint)(iVar1 != 0 && (local_14 & 6) == 2);
  }
  return uVar2;
}

/* ---- 0x1ac04  -_DIWeatherProvider_handleNetworkReachable:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_handleNetworkReachable__
               (ID param_1,SEL param_2,bool param_3)

{
  cfstringStruct *pcVar1;
  bool bVar2;
  ulong uVar3;
  long lVar4;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined auVar5 [16];
  undefined *local_50;
  undefined8 local_48;
  code *local_40;
  undefined *puStack_38;
  ID local_30;
  undefined local_28;
  
  uVar3 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((uVar3 & 1) == 0) {
    local_50 = PTR___NSConcreteStackBlock_00050238;
    local_48 = 0xc2000000;
    local_40 = FUN_0001adcc;
    puStack_38 = &DAT_00050d20;
    local_28 = (undefined)param_3;
    local_30 = param_1;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_50);
  }
  else {
    bVar2 = objcMsg_networkReachable(param_1);
    if (bVar2 != param_3) {
      objcMsg_setNetworkReachable_(param_1,extraout_x1,param_3);
      objcMsg_cancelPendingRefresh(param_1);
      objcMsg_setRetryAttempt_(param_1,extraout_x1_00,0);
      if ((param_3 & 1) == 0) {
        objcMsg_activeCaiyunTask(param_1);
        lVar4 = _objc_retainAutoreleasedReturnValue();
        _objc_release();
        if (lVar4 != 0) {
          auVar5 = objcMsg_fetchGeneration(param_1);
          objcMsg_setFetchGeneration_(param_1,auVar5._8_8_,auVar5._0_8_ + 1);
          objcMsg_setFetchInFlight_(param_1,extraout_x1_01,0);
          objcMsg_cancelActiveHTTPFetch(param_1);
        }
        objcMsg_stopTimer(param_1);
        _DIWeatherLog(&cf_Q__NS_u);
        uVar3 = objcMsg_lockedOrBlanked(param_1);
        if ((uVar3 & 1) == 0) {
          objcMsg_latestSnapshot(param_1);
          lVar4 = _objc_retainAutoreleasedReturnValue();
          _objc_release();
          if (lVar4 == 0) {
            auVar5 = objcMsg_refreshMode(param_1);
            pcVar1 = &cf_S_MReQ__TQ_TeSb;
            if (auVar5._0_8_ != 1) {
              pcVar1 = &cf_I__Q__TQ_TR7Re;
            }
            objcMsg_publishStatusText_(param_1,auVar5._8_8_,pcVar1);
            return;
          }
        }
      }
      else {
        objcMsg_updateTimerLifecycle();
        lVar4 = objcMsg_refreshMode(param_1);
        if (lVar4 == 1) {
          _DIWeatherLog(&cf_Q___b_Y);
          return;
        }
        uVar3 = objcMsg_lockedOrBlanked(param_1);
        if ((uVar3 & 1) == 0) {
          _DIWeatherLog(&cf_Q___b_Y);
          objcMsg_scheduleRefreshAfter_reason_(0x4008000000000000,param_1,extraout_x1_02,&cf_Q__b_Y);
          return;
        }
      }
    }
  }
  return;
}

/* ---- 0x1addc  -_DIWeatherProvider_startNetworkMonitoring_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_startNetworkMonitoring_(ID param_1,SEL param_2)

{
  undefined *local_38;
  undefined8 local_30;
  code *local_28;
  undefined *puStack_20;
  ID local_18;
  
  local_38 = PTR___NSConcreteStackBlock_00050238;
  local_30 = 0xc2000000;
  local_28 = FUN_0001ae48;
  puStack_20 = &DAT_000509a0;
  if (DAT_00066310 != -1) {
    local_18 = param_1;
    _dispatch_once(&DAT_00066310,&local_38);
  }
  return;
}

/* ---- 0x1af94  -_DIWeatherProvider_publishStatusText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_publishStatusText__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  ulong uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar5 [16];
  
  uVar1 = _objc_retain(param_3);
  objcMsg_lastStatusText(param_1);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  uVar2 = objcMsg_isEqualToString_(auVar5._0_8_,auVar5._8_8_,uVar1);
  _objc_release(auVar5._0_8_);
  if ((uVar2 & 1) == 0) {
    objcMsg_setLastStatusText_(param_1,extraout_x1,uVar1);
    auVar5 = _objc_alloc_init(&objc::class_t::DIWeatherSnapshot);
    uVar3 = auVar5._0_8_;
    objcMsg_setHasData_(uVar3,auVar5._8_8_,0);
    objcMsg_setStatusText_(uVar3,extraout_x1_00,uVar1);
    objcMsg_onUpdate(param_1);
    lVar4 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar4 != 0) {
      objcMsg_onUpdate(param_1);
      lVar4 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar4 + 0x10))(lVar4,uVar3);
      _objc_release(lVar4);
    }
    _objc_release(uVar3);
  }
  _objc_release(uVar1);
  return;
}

/* ---- 0x1b070  -_DIWeatherProvider_publishSnapshot:markSuccess:_ ---- */
/* Function Stack Size: 0x1c bytes */

void DIWeatherProvider::__DIWeatherProvider_publishSnapshot_markSuccess__
               (ID param_1,SEL param_2,ID param_3,bool param_4)

{
  long lVar1;
  long lVar2;
  undefined8 extraout_x1;
  undefined auVar3 [16];
  
  auVar3 = _objc_retain(param_3);
  lVar1 = auVar3._0_8_;
  if (lVar1 != 0) {
    objcMsg_setLatestSnapshot_(param_1,auVar3._8_8_,lVar1);
    objcMsg_setLastStatusText_(param_1,extraout_x1,0);
    if (param_4 != 0) {
      objcMsg_date(&_OBJC_CLASS___NSDate);
      auVar3 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setLastSuccessDate_(param_1,auVar3._8_8_,auVar3._0_8_);
      _objc_release(auVar3._0_8_);
    }
    objcMsg_onUpdate(param_1);
    lVar2 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar2 != 0) {
      objcMsg_onUpdate(param_1);
      lVar2 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar2 + 0x10))(lVar2,lVar1);
      _objc_release(lVar2);
    }
  }
  _objc_release(lVar1);
  return;
}

/* ---- 0x1b138  -_DIWeatherProvider_cancelPendingRefresh_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_cancelPendingRefresh_(ID param_1,SEL param_2)

{
  undefined auVar1 [16];
  
  auVar1 = objcMsg_deferredGeneration();
  objcMsg_setDeferredGeneration_(param_1,auVar1._8_8_,auVar1._0_8_ + 1);
  return;
}

/* ---- 0x1b160  -_DIWeatherProvider_scheduleRefreshAfter:reason:_ ---- */
/* Function Stack Size: 0x20 bytes */

void DIWeatherProvider::__DIWeatherProvider_scheduleRefreshAfter_reason__
               (ID param_1,SEL param_2,double param_3,ID param_4)

{
  undefined8 uVar1;
  undefined8 uVar2;
  dispatch_time_t dVar3;
  double dVar4;
  undefined *local_80;
  undefined8 local_78;
  code *local_70;
  undefined *puStack_68;
  undefined8 local_60;
  undefined auStack_58 [8];
  undefined8 local_50;
  undefined auStack_48 [8];
  
  uVar1 = _objc_retain(param_4);
  objcMsg_cancelPendingRefresh(param_1);
  uVar2 = objcMsg_deferredGeneration(param_1);
  _objc_initWeak(auStack_48,param_1);
  dVar4 = param_3 * 1000000000.0;
  if (param_3 <= 0.0) {
    dVar4 = 0.0;
  }
  dVar3 = _dispatch_time(0,(long)dVar4);
  local_80 = PTR___NSConcreteStackBlock_00050238;
  local_78 = 0xc2000000;
  local_70 = FUN_0001b274;
  puStack_68 = &DAT_00050d50;
  _objc_copyWeak(auStack_58,auStack_48);
  local_60 = uVar1;
  local_50 = uVar2;
  uVar1 = _objc_retain(uVar1);
  _dispatch_after(dVar3,PTR___dispatch_main_q_00050270,&local_80);
  _objc_release(local_60);
  _objc_release(uVar1);
  _objc_destroyWeak(auStack_58);
  _objc_destroyWeak(auStack_48);
  return;
}

/* ---- 0x1b2d0  -_DIWeatherProvider_handleRefreshFailure_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_handleRefreshFailure_(ID param_1,SEL param_2)

{
  int iVar1;
  ulong uVar2;
  long lVar3;
  undefined8 uVar4;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  cfstringStruct *pcVar5;
  cfstringStruct *pcVar6;
  undefined8 uVar7;
  undefined auVar8 [16];
  undefined *local_58;
  undefined8 local_50;
  code *local_48;
  undefined *puStack_40;
  ID local_38;
  
  uVar2 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((uVar2 & 1) == 0) {
    local_58 = PTR___NSConcreteStackBlock_00050238;
    local_50 = 0xc2000000;
    local_48 = FUN_0001b540;
    puStack_40 = &DAT_000509a0;
    local_38 = param_1;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_58);
  }
  else {
    auVar8 = objcMsg_networkUsableNow(param_1);
    objcMsg_setNetworkReachable_(param_1,auVar8._8_8_,auVar8._0_8_);
    if ((auVar8 & (undefined  [16])0x1) == (undefined  [16])0x0) {
      objcMsg_setRetryAttempt_(param_1,extraout_x1,0);
      objcMsg_cancelPendingRefresh(param_1);
      objcMsg_stopTimer(param_1);
      _DIWeatherLog(&cf_Sm);
      uVar2 = objcMsg_lockedOrBlanked(param_1);
      if ((uVar2 & 1) == 0) {
        objcMsg_latestSnapshot(param_1);
        lVar3 = _objc_retainAutoreleasedReturnValue();
        _objc_release();
        if (lVar3 == 0) {
          auVar8 = objcMsg_refreshMode(param_1);
          pcVar5 = &cf_I__Q__TQ_TR7Re;
          pcVar6 = &cf_S_MReQ__TQ_TeSb;
          goto LAB_0001b400;
        }
      }
    }
    else {
      iVar1 = objcMsg_enabled();
      uVar4 = extraout_x1_00;
      if ((iVar1 == 0) || (iVar1 = objcMsg_lockedOrBlanked(param_1), uVar4 = extraout_x1_01, iVar1 != 0)) {
        objcMsg_setRetryAttempt_(param_1,uVar4,0);
        return;
      }
      lVar3 = objcMsg_refreshMode(param_1);
      if ((lVar3 == 1) &&
         (auVar8 = objcMsg_bubbleVisible(param_1), (auVar8 & (undefined  [16])0x1) == (undefined  [16])0x0))
      {
        objcMsg_setRetryAttempt_(param_1,auVar8._8_8_,0);
        objcMsg_cancelPendingRefresh(param_1);
        return;
      }
      uVar2 = objcMsg_retryAttempt(param_1);
      if (uVar2 < 3) {
        lVar3 = objcMsg_retryAttempt(param_1);
        uVar7 = *(undefined8 *)(&DAT_000336c0 + lVar3 * 8);
        auVar8 = objcMsg_retryAttempt(param_1);
        objcMsg_setRetryAttempt_(param_1,auVar8._8_8_,auVar8._0_8_ + 1);
        objcMsg_retryAttempt(param_1);
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_02,&cf_R);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        _DIWeatherLog();
        _objc_release(uVar4);
        objcMsg_scheduleRefreshAfter_reason_(uVar7,param_1,extraout_x1_03,&cf_1Y_);
        return;
      }
      _DIWeatherLog(&cf___g);
      objcMsg_latestSnapshot(param_1);
      lVar3 = _objc_retainAutoreleasedReturnValue();
      _objc_release();
      if (lVar3 == 0) {
        auVar8 = objcMsg_refreshMode(param_1);
        pcVar5 = &cf__Ylfe1Y_N_k7Re_;
        pcVar6 = &cf__Ylfe1Y_N_kSb;
LAB_0001b400:
        if (auVar8._0_8_ != 1) {
          pcVar6 = pcVar5;
        }
        objcMsg_publishStatusText_(param_1,auVar8._8_8_,pcVar6);
        return;
      }
    }
  }
  return;
}

/* ---- 0x1b548  -_DIWeatherProvider_updateTimerLifecycle_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_updateTimerLifecycle_(ID param_1,SEL param_2)

{
  int iVar1;
  long lVar2;
  ulong uVar3;
  
  iVar1 = objcMsg_enabled();
  if ((((iVar1 != 0) && (lVar2 = objcMsg_refreshMode(param_1), lVar2 == 0)) &&
      (uVar3 = objcMsg_lockedOrBlanked(param_1), (uVar3 & 1) == 0)) &&
     (uVar3 = objcMsg_networkUsableNow(param_1), (uVar3 & 1) != 0)) {
    objcMsg_refreshTimer(param_1);
    lVar2 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar2 != 0) {
      return;
    }
    objcMsg_refreshInterval(param_1);
    objcMsg_startTimerWithInterval_(param_1);
    return;
  }
  objcMsg_stopTimer(param_1);
  return;
}

/* ---- 0x1b5d4  -_DIWeatherProvider_restartTimerIfAllowed_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_restartTimerIfAllowed_(ID param_1,SEL param_2)

{
  int iVar1;
  long lVar2;
  ulong uVar3;
  
  iVar1 = objcMsg_enabled();
  if ((((iVar1 != 0) && (lVar2 = objcMsg_refreshMode(param_1), lVar2 == 0)) &&
      (uVar3 = objcMsg_lockedOrBlanked(param_1), (uVar3 & 1) == 0)) &&
     (iVar1 = objcMsg_networkUsableNow(param_1), iVar1 != 0)) {
    objcMsg_refreshInterval(param_1);
    objcMsg_startTimerWithInterval_(param_1);
    return;
  }
  objcMsg_stopTimer(param_1);
  return;
}

/* ---- 0x1b638  -_DIWeatherProvider_refreshWithLocation:locationName:cityID:_ ---- */
/* Function Stack Size: 0x28 bytes */

void DIWeatherProvider::__DIWeatherProvider_refreshWithLocation_locationName_cityID__
               (ID param_1,SEL param_2,ID param_3,ID param_4,ID param_5)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  
  uVar1 = _objc_retain(param_5);
  uVar2 = _objc_retain(param_4);
  uVar3 = _objc_retain(param_3);
  auVar4 = objcMsg_weatherSource(param_1);
  if (auVar4._0_8_ == 1) {
    objcMsg_refreshCaiyunWithLocation_locationName_cityID_(param_1,auVar4._8_8_,uVar3,uVar2,uVar1);
  }
  else {
    objcMsg_refreshAppleWithLocation_locationName_cityID_(param_1,auVar4._8_8_,uVar3,uVar2,uVar1);
  }
  _objc_release(uVar1);
  _objc_release(uVar2);
  _objc_release(uVar3);
  return;
}

/* ---- 0x1b6d8  -_DIWeatherProvider_refreshCaiyunWithLocation:locationName:cityID:_ ---- */
/* Function Stack Size: 0x28 bytes */

void DIWeatherProvider::__DIWeatherProvider_refreshCaiyunWithLocation_locationName_cityID__
               (ID param_1,SEL param_2,ID param_3,ID param_4,ID param_5)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  long lVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined auVar12 [16];
  undefined auVar13 [16];
  undefined auVar14 [16];
  undefined *local_b0;
  undefined8 local_a8;
  code *local_a0;
  undefined *puStack_98;
  undefined8 local_90;
  undefined auStack_88 [8];
  undefined8 local_80;
  undefined auStack_78 [8];
  
  lVar1 = _objc_retain(param_3);
  uVar2 = _objc_retain(param_4);
  uVar3 = _objc_retain(param_5);
  objcMsg_date(&_OBJC_CLASS___NSDate);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLastAttemptDate_(param_1,auVar12._8_8_,auVar12._0_8_);
  _objc_release(auVar12._0_8_);
  if (lVar1 != 0) {
    objcMsg_coordinate(lVar1);
    uVar4 = _CLLocationCoordinate2DIsValid();
    if ((uVar4 & 1) != 0) {
      _DICaiyunToken();
      uVar5 = _objc_retainAutoreleasedReturnValue();
      objcMsg_URLPathAllowedCharacterSet(&_OBJC_CLASS___NSCharacterSet);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      uVar7 = objcMsg_mutableCopy();
      _objc_release(uVar6);
      objcMsg_removeCharactersInString_(uVar7,extraout_x1,&cf____);
      objcMsg_stringByAddingPercentEncodingWithAllowedCharacters_(uVar5,extraout_x1_00,uVar7);
      uVar6 = _objc_retainAutoreleasedReturnValue();
      lVar8 = objcMsg_length();
      if (lVar8 == 0) {
        _DIWeatherLog(&cf__);
        objcMsg_setRetryAttempt_(param_1,extraout_x1_04,0);
        objcMsg_cancelPendingRefresh(param_1);
        objcMsg_publishStatusText_(param_1,extraout_x1_05,&cf__Wn__NkXQi_N_Yl);
      }
      else {
        objcMsg_coordinate(lVar1);
        objcMsg_coordinate(lVar1);
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_01,
                     &
                     cf_https___api_caiyunapp_com_v2_6______6f___6f_weather_dailysteps_4_hourlysteps_24_unit_metric_v2
                    );
        auVar12 = _objc_retainAutoreleasedReturnValue();
        objcMsg_URLWithString_(&_OBJC_CLASS___NSURL,auVar12._8_8_,auVar12._0_8_);
        lVar8 = _objc_retainAutoreleasedReturnValue();
        if (lVar8 == 0) {
          _DIWeatherLog(&cf__);
          objcMsg_handleRefreshFailure(param_1);
        }
        else {
          objcMsg_cancelActiveHTTPFetch(param_1);
          auVar13 = objcMsg_fetchGeneration(param_1);
          objcMsg_setFetchGeneration_(param_1,auVar13._8_8_,auVar13._0_8_ + 1);
          auVar13 = objcMsg_fetchGeneration(param_1);
          objcMsg_setFetchInFlight_(param_1,auVar13._8_8_,1);
          objcMsg_requestWithURL_cachePolicy_timeoutInterval_(0x4028000000000000,&_OBJC_CLASS___NSMutableURLRequest,extraout_x1_02,lVar8,1)
          ;
          auVar14 = _objc_retainAutoreleasedReturnValue();
          uVar9 = auVar14._0_8_;
          objcMsg_setHTTPMethod_(uVar9,auVar14._8_8_,&cf_GET);
          objcMsg_setValue_forHTTPHeaderField_(uVar9,extraout_x1_03,&cf_application_json,&cf_Accept);
          _objc_initWeak(auStack_78,param_1);
          objcMsg_ensureCaiyunSession(param_1);
          uVar10 = _objc_retainAutoreleasedReturnValue();
          local_b0 = PTR___NSConcreteStackBlock_00050238;
          local_a8 = 0xc2000000;
          local_a0 = FUN_0001ba80;
          puStack_98 = &DAT_00050db0;
          _objc_copyWeak(auStack_88,auStack_78);
          local_80 = auVar13._0_8_;
          auVar13 = _objc_retain(uVar3);
          local_90 = auVar13._0_8_;
          objcMsg_dataTaskWithRequest_completionHandler_(uVar10,auVar13._8_8_,uVar9,&local_b0);
          auVar13 = _objc_retainAutoreleasedReturnValue();
          uVar11 = auVar13._0_8_;
          objcMsg_setActiveCaiyunTask_(param_1,auVar13._8_8_,uVar11);
          objcMsg_resume(uVar11);
          _objc_release(uVar11);
          _objc_release(local_90);
          _objc_destroyWeak(auStack_88);
          _objc_release(uVar10);
          _objc_destroyWeak(auStack_78);
          _objc_release(uVar9);
        }
        _objc_release(lVar8);
        _objc_release(auVar12._0_8_);
      }
      _objc_release(uVar6);
      _objc_release(uVar7);
      _objc_release(uVar5);
      goto LAB_0001ba1c;
    }
  }
  _DIWeatherLog(&cf__);
  objcMsg_handleRefreshFailure(param_1);
LAB_0001ba1c:
  _objc_release(uVar3);
  _objc_release(uVar2);
  _objc_release(lVar1);
  return;
}

/* ---- 0x1d854  -_DIWeatherProvider_refreshAppleWithLocation:locationName:cityID:_ ---- */
/* Function Stack Size: 0x28 bytes */

void DIWeatherProvider::__DIWeatherProvider_refreshAppleWithLocation_locationName_cityID__
               (ID param_1,SEL param_2,ID param_3,ID param_4,ID param_5)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long lVar4;
  long lVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  ulong uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  cfstringStruct *pcVar12;
  undefined auVar13 [16];
  undefined *local_a8;
  undefined8 local_a0;
  code *local_98;
  undefined *puStack_90;
  undefined8 local_88;
  undefined8 local_80;
  undefined auStack_78 [8];
  undefined8 local_70;
  undefined auStack_68 [8];
  
  lVar1 = _objc_retain(param_3);
  uVar2 = _objc_retain(param_4);
  uVar3 = _objc_retain(param_5);
  if (DAT_00066360 != -1) {
    _dispatch_once(&DAT_00066360,&PTR___NSConcreteGlobalBlock_00050f80);
  }
  objcMsg_date(&_OBJC_CLASS___NSDate);
  auVar13 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLastAttemptDate_(param_1,auVar13._8_8_,auVar13._0_8_);
  _objc_release(auVar13._0_8_);
  lVar4 = _objc_getClass("WFLocation");
  lVar5 = _objc_getClass("WATodayModel");
  if (((lVar1 == 0) || (lVar4 == 0)) || (lVar5 == 0)) {
    _DIWeatherLog(&cf_Bl_gSQ);
    objcMsg_handleRefreshFailure(param_1);
    goto LAB_0001db3c;
  }
  uVar6 = _objc_alloc_init(lVar4);
  uVar7 = _NSSelectorFromString(&cf_setGeoLocation_);
  uVar8 = _objc_opt_respondsToSelector(uVar6,uVar7);
  if ((uVar8 & 1) == 0) {
    pcVar12 = &cf_Bl_gSQ;
LAB_0001db28:
    _DIWeatherLog(pcVar12);
    objcMsg_handleRefreshFailure(param_1);
  }
  else {
    _objc_msgSend(uVar6,uVar7,lVar1);
    uVar7 = _NSSelectorFromString(&cf_setWeatherLocationName_);
    uVar9 = _objc_opt_class(&_OBJC_CLASS___NSString);
    uVar8 = _objc_opt_isKindOfClass(uVar2,uVar9);
    if ((((uVar8 & 1) != 0) && (lVar4 = objcMsg_length(uVar2), lVar4 != 0)) &&
       (uVar8 = _objc_opt_respondsToSelector(uVar6,uVar7), (uVar8 & 1) != 0)) {
      _objc_msgSend(uVar6,uVar7,uVar2);
    }
    uVar7 = _NSSelectorFromString(&cf_modelWithLocation_);
    uVar9 = _NSSelectorFromString(&cf_executeModelUpdateWithCompletion_);
    auVar13 = _objc_opt_respondsToSelector(lVar5,uVar7);
    if (((auVar13 & (undefined  [16])0x1) == (undefined  [16])0x0) ||
       (uVar8 = objcMsg_instancesRespondToSelector_(lVar5,auVar13._8_8_,uVar9), (uVar8 & 1) == 0)) {
      pcVar12 = &cf_Bl_gSQ;
      goto LAB_0001db28;
    }
    _objc_msgSend(lVar5,uVar7,uVar6);
    auVar13 = _objc_retainAutoreleasedReturnValue();
    lVar4 = auVar13._0_8_;
    if (lVar4 == 0) {
      _DIWeatherLog(&cf_Bl_gSQ);
      objcMsg_handleRefreshFailure(param_1);
    }
    else {
      objcMsg_setCityModel_(param_1,auVar13._8_8_,lVar4);
      auVar13 = objcMsg_fetchGeneration(param_1);
      objcMsg_setFetchGeneration_(param_1,auVar13._8_8_,auVar13._0_8_ + 1);
      auVar13 = objcMsg_fetchGeneration(param_1);
      objcMsg_setFetchInFlight_(param_1,auVar13._8_8_,1);
      _objc_initWeak(auStack_68,param_1);
      local_a8 = PTR___NSConcreteStackBlock_00050238;
      local_a0 = 0xc2000000;
      local_98 = FUN_0001dbc8;
      puStack_90 = &DAT_00050e10;
      _objc_copyWeak(auStack_78,auStack_68);
      local_70 = auVar13._0_8_;
      uVar7 = _objc_retain(lVar4);
      local_88 = uVar7;
      local_80 = _objc_retain(uVar3);
      uVar10 = _objc_retainBlock(&local_a8);
      uVar11 = objcMsg_copy();
      _objc_msgSend(uVar7,uVar9,uVar11);
      _objc_release(uVar11);
      _objc_release(uVar10);
      _objc_release(local_80);
      _objc_release(local_88);
      _objc_destroyWeak(auStack_78);
      _objc_destroyWeak(auStack_68);
    }
    _objc_release(lVar4);
  }
  _objc_release(uVar6);
LAB_0001db3c:
  _objc_release(uVar3);
  _objc_release(uVar2);
  _objc_release(lVar1);
  return;
}

/* ---- 0x1fcf4  -_DIWeatherProvider_loadCityCoordCacheIfNeeded_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_loadCityCoordCacheIfNeeded_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 extraout_x1;
  undefined auVar5 [16];
  
  auVar5 = objcMsg_cityCoordCacheLoaded();
  if ((auVar5 & (undefined  [16])0x1) != (undefined  [16])0x0) {
    return;
  }
  objcMsg_setCityCoordCacheLoaded_(param_1,auVar5._8_8_,1);
  objcMsg_dataWithContentsOfFile_(&_OBJC_CLASS___NSData,extraout_x1,
               &cf__var_mobile_Library_ApplicationSupport_DateInfo_city_cache_plist);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  auVar5 = objcMsg_length();
  if (auVar5._0_8_ != 0) {
    objcMsg_propertyListWithData_options_format_error_(&_OBJC_CLASS___NSPropertyListSerialization,auVar5._8_8_,uVar1,0,0,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    uVar3 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
    uVar4 = _objc_opt_isKindOfClass(uVar2,uVar3);
    if ((uVar4 & 1) != 0) {
      auVar5 = objcMsg_mutableCopy(uVar2);
      objcMsg_setCityCoordCache_(param_1,auVar5._8_8_,auVar5._0_8_);
      _objc_release(auVar5._0_8_);
      goto LAB_0001fde8;
    }
    _objc_release(uVar2);
  }
  objcMsg_dictionary(&_OBJC_CLASS___NSMutableDictionary);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  uVar2 = auVar5._0_8_;
  objcMsg_setCityCoordCache_(param_1,auVar5._8_8_,uVar2);
LAB_0001fde8:
  _objc_release(uVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0x1fe04  -_DIWeatherProvider_cachedCoordinateForCity:latitude:longitude:_ ---- */
/* Function Stack Size: 0x28 bytes */

bool DIWeatherProvider::__DIWeatherProvider_cachedCoordinateForCity_latitude_longitude__
               (ID param_1,SEL param_2,ID param_3,double *param_4,double *param_5)

{
  undefined8 uVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  ulong uVar6;
  bool bVar7;
  double dVar8;
  double dVar9;
  undefined auVar10 [16];
  
  uVar1 = _objc_retain(param_3);
  lVar2 = objcMsg_length();
  if (lVar2 == 0) {
    bVar7 = 0;
    goto LAB_0001ffb8;
  }
  objcMsg_loadCityCoordCacheIfNeeded(param_1);
  objcMsg_cityCoordCache(param_1);
  auVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_objectForKeyedSubscript_(auVar10._0_8_,auVar10._8_8_,uVar1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar10._0_8_);
  uVar4 = _objc_opt_class(&_OBJC_CLASS___NSDictionary);
  auVar10 = _objc_opt_isKindOfClass(uVar3,uVar4);
  if ((auVar10 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    bVar7 = 0;
  }
  else {
    objcMsg_objectForKeyedSubscript_(uVar3,auVar10._8_8_,&cf_lat);
    auVar10 = _objc_retainAutoreleasedReturnValue();
    uVar4 = auVar10._0_8_;
    objcMsg_objectForKeyedSubscript_(uVar3,auVar10._8_8_,&cf_lon);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    uVar6 = _objc_opt_respondsToSelector(uVar4,"doubleValue");
    if (((uVar6 & 1) == 0) ||
       (uVar6 = _objc_opt_respondsToSelector(uVar5,"doubleValue"), (uVar6 & 1) == 0)) {
LAB_0001ff8c:
      bVar7 = 0;
    }
    else {
      dVar8 = (double)objcMsg_doubleValue(uVar4);
      dVar9 = (double)objcMsg_doubleValue(uVar5);
      bVar7 = 0;
      if (((ABS(dVar8) != INFINITY) &&
          (((ABS(dVar9) != INFINITY && (bVar7 = 0, -90.0 <= dVar8)) && (dVar8 <= 90.0)))) &&
         ((-180.0 <= dVar9 && (dVar9 <= 180.0)))) {
        if ((dVar8 == 0.0) && (dVar9 == 0.0)) goto LAB_0001ff8c;
        if (param_4 != (double *)0x0) {
          *param_4 = dVar8;
        }
        if (param_5 != (double *)0x0) {
          *param_5 = dVar9;
        }
        bVar7 = 1;
      }
    }
    _objc_release(uVar5);
    _objc_release(uVar4);
  }
  _objc_release(uVar3);
LAB_0001ffb8:
  _objc_release(uVar1);
  return bVar7;
}

/* ---- 0x1fff8  -_DIWeatherProvider_storeCachedCoordinateForCity:latitude:longitude:_ ---- */
/* Function Stack Size: 0x28 bytes */

void DIWeatherProvider::__DIWeatherProvider_storeCachedCoordinateForCity_latitude_longitude__
               (ID param_1,SEL param_2,ID param_3,double param_4,double param_5)

{
  undefined8 uVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 extraout_x1;
  undefined auVar5 [16];
  undefined auVar6 [16];
  undefined8 local_98;
  undefined8 local_90;
  cfstringStruct *local_88;
  cfstringStruct *local_80;
  undefined8 uStack_78;
  undefined8 local_70;
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  uVar1 = _objc_retain(param_3);
  lVar2 = objcMsg_length();
  if (lVar2 != 0) {
    objcMsg_loadCityCoordCacheIfNeeded(param_1);
    local_88 = &cf_lat;
    objcMsg_numberWithDouble_(param_4,&_OBJC_CLASS___NSNumber);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    local_80 = &cf_lon;
    uStack_78 = uVar3;
    objcMsg_numberWithDouble_(param_5,&_OBJC_CLASS___NSNumber);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    local_70 = auVar5._0_8_;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar5._8_8_,&uStack_78,&local_88,2);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_cityCoordCache(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setObject_forKeyedSubscript_(auVar6._0_8_,auVar6._8_8_,uVar4,uVar1);
    _objc_release(auVar6._0_8_);
    _objc_release(uVar4);
    _objc_release(auVar5._0_8_);
    _objc_release(uVar3);
    objcMsg_defaultManager(&_OBJC_CLASS___NSFileManager);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stringByDeletingLastPathComponent(&cf__var_mobile_Library_ApplicationSupport_DateInfo_city_cache_plist);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    local_98 = *(undefined8 *)PTR__NSFileProtectionKey_00050180;
    local_90 = *(undefined8 *)PTR__NSFileProtectionCompleteUntilFirstUserAuthentication_00050178;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar5._8_8_,&local_90,&local_98,1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_createDirectoryAtPath_withIntermediateDirectories_attributes_error_(uVar3,auVar6._8_8_,auVar5._0_8_,1,auVar6._0_8_,0);
    _objc_release(auVar6._0_8_);
    _objc_release(auVar5._0_8_);
    _objc_release(uVar3);
    objcMsg_cityCoordCache(param_1);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_dataWithPropertyList_format_options_error_(&_OBJC_CLASS___NSPropertyListSerialization,auVar5._8_8_,auVar5._0_8_,200,0,0);
    lVar2 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar5._0_8_);
    if (lVar2 != 0) {
      objcMsg_writeToFile_options_error_(lVar2,extraout_x1,
                   &cf__var_mobile_Library_ApplicationSupport_DateInfo_city_cache_plist,0x40000001,0
                  );
    }
    _objc_release(lVar2);
  }
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x20258  -_DIWeatherProvider_geocodeAndRefreshCity:reason:_ ---- */
/* Function Stack Size: 0x20 bytes */

void DIWeatherProvider::__DIWeatherProvider_geocodeAndRefreshCity_reason__
               (ID param_1,SEL param_2,ID param_3,ID param_4)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 extraout_x1;
  undefined auVar7 [16];
  undefined auVar8 [16];
  undefined *local_80;
  undefined8 local_78;
  code *local_70;
  undefined *puStack_68;
  undefined8 local_60;
  undefined auStack_58 [8];
  undefined8 local_50;
  undefined auStack_48 [8];
  
  uVar2 = _objc_retain(param_3);
  uVar3 = _objc_retain(param_4);
  objcMsg_geocoder(param_1);
  lVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar4 == 0) {
    auVar7 = _objc_alloc_init(&_OBJC_CLASS___CLGeocoder);
    uVar5 = auVar7._0_8_;
    objcMsg_setGeocoder_(param_1,auVar7._8_8_,uVar5);
  }
  else {
    objcMsg_geocoder(param_1);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    iVar1 = objcMsg_isGeocoding();
    _objc_release(uVar5);
    if (iVar1 == 0) goto LAB_00020314;
    objcMsg_geocoder(param_1);
    uVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_cancelGeocode();
  }
  _objc_release(uVar5);
LAB_00020314:
  auVar7 = objcMsg_fetchGeneration(param_1);
  objcMsg_setFetchGeneration_(param_1,auVar7._8_8_,auVar7._0_8_ + 1);
  auVar7 = objcMsg_fetchGeneration(param_1);
  objcMsg_setGeocodeInFlight_(param_1,auVar7._8_8_,1);
  objcMsg_date(&_OBJC_CLASS___NSDate);
  auVar8 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setLastAttemptDate_(param_1,auVar8._8_8_,auVar8._0_8_);
  _objc_release(auVar8._0_8_);
  auVar8 = objcMsg_length(uVar3);
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar8._8_8_,&cf_0Wt_x);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  _DIWeatherLog();
  _objc_release(uVar5);
  _objc_initWeak(auStack_48,param_1);
  objcMsg_localeWithLocaleIdentifier_(&_OBJC_CLASS___NSLocale,extraout_x1,&cf_zh_CN);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_geocoder(param_1);
  uVar6 = _objc_retainAutoreleasedReturnValue();
  local_80 = PTR___NSConcreteStackBlock_00050238;
  local_78 = 0xc2000000;
  local_70 = FUN_000204d8;
  puStack_68 = &DAT_00050e70;
  _objc_copyWeak(auStack_58,auStack_48);
  local_50 = auVar7._0_8_;
  auVar7 = _objc_retain(uVar2);
  uVar2 = auVar7._0_8_;
  local_60 = uVar2;
  objcMsg_geocodeAddressString_inRegion_preferredLocale_completionHandler_(uVar6,auVar7._8_8_,uVar2,0,uVar5,&local_80);
  _objc_release(uVar6);
  _objc_release(local_60);
  _objc_destroyWeak(auStack_58);
  _objc_release(uVar5);
  _objc_destroyWeak(auStack_48);
  _objc_release(uVar3);
  _objc_release(uVar2);
  return;
}

/* ---- 0x207c0  -_DIWeatherProvider_refreshIfNeededWithReason:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_refreshIfNeededWithReason__
               (ID param_1,SEL param_2,ID param_3)

{
  objcMsg_refreshIfNeededWithReason_force_();
  return;
}

/* ---- 0x207c8  -_DIWeatherProvider_refreshIfNeededWithReason:force:_ ---- */
/* Function Stack Size: 0x1c bytes */

void DIWeatherProvider::__DIWeatherProvider_refreshIfNeededWithReason_force__
               (ID param_1,SEL param_2,ID param_3,bool param_4)

{
  bool bVar1;
  bool bVar2;
  int iVar3;
  uint uVar4;
  uint uVar5;
  undefined8 uVar6;
  ulong uVar7;
  undefined8 uVar8;
  long lVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  long lVar12;
  undefined8 uVar13;
  long lVar14;
  undefined8 uVar15;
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
  cfstringStruct *pcVar16;
  cfstringStruct *pcVar17;
  cfstringStruct *pcVar18;
  double dVar19;
  double dVar20;
  undefined auVar21 [16];
  undefined auVar22 [16];
  undefined8 local_c8;
  undefined8 local_c0;
  undefined8 uStack_b8;
  undefined *local_b0;
  undefined8 local_a8;
  code *local_a0;
  undefined *puStack_98;
  ID local_90;
  undefined8 local_88;
  undefined local_80;
  
  uVar6 = _objc_retain(param_3);
  uVar7 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((uVar7 & 1) == 0) {
    local_b0 = PTR___NSConcreteStackBlock_00050238;
    local_a8 = 0xc2000000;
    local_a0 = FUN_000210c0;
    puStack_98 = &DAT_00050ea0;
    local_90 = param_1;
    local_88 = _objc_retain(uVar6);
    local_80 = (undefined)param_4;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_b0);
    uVar8 = local_88;
  }
  else {
    iVar3 = objcMsg_enabled(param_1);
    if (iVar3 == 0) goto LAB_00020918;
    auVar21 = objcMsg_refreshMode(param_1);
    lVar14 = auVar21._0_8_;
    auVar21 = objcMsg_isEqualToString_(uVar6,auVar21._8_8_,&cf_Sb);
    if (lVar14 == 1) {
      auVar22 = objcMsg_isEqualToString_(uVar6,auVar21._8_8_,&cf__ehV);
      if ((auVar22 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_00020918;
      auVar22 = objcMsg_isEqualToString_(uVar6,auVar22._8_8_,&cf_NO_);
      if ((auVar22 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_00020918;
      auVar22 = objcMsg_isEqualToString_(uVar6,auVar22._8_8_,&cf_Q__b_Y);
      if ((auVar22 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_00020918;
      auVar22 = objcMsg_isEqualToString_(uVar6,auVar22._8_8_,&cf_Mn_Sf);
      if ((auVar22 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_00020918;
      iVar3 = objcMsg_isEqualToString_(uVar6,auVar22._8_8_,&cf_1Y_);
      if ((iVar3 != 0) && (uVar7 = objcMsg_bubbleVisible(param_1), (uVar7 & 1) == 0)) {
        objcMsg_cancelPendingRefresh(param_1);
        goto LAB_00020918;
      }
    }
    else if ((auVar21 & (undefined  [16])0x1) != (undefined  [16])0x0) goto LAB_00020918;
    _DIWeatherCity();
    uVar8 = _objc_retainAutoreleasedReturnValue();
    local_c0 = 0;
    uStack_b8 = 0;
    uVar7 = _DIWeatherCityCoordinate(uVar8,&uStack_b8,&local_c0);
    if ((uVar7 & 1) == 0) {
      local_c8 = 0;
      lVar9 = _DILookupCity(uVar8,&uStack_b8,&local_c0,&local_c8);
      auVar22 = _objc_retain(local_c8);
      pcVar18 = auVar22._0_8_;
      if (lVar9 != 2) {
        if (lVar9 == 0) {
          auVar22 = objcMsg_containsString_(uVar8,auVar22._8_8_,&cf__);
          if ((auVar22 & (undefined  [16])0x1) == (undefined  [16])0x0) {
            objcMsg_containsString_(uVar8,auVar22._8_8_,&cf_format_s_);
          }
          _objc_release(pcVar18);
          goto LAB_00020a8c;
        }
        _objc_release(pcVar18);
        uVar4 = objcMsg_cachedCoordinateForCity_latitude_longitude_(param_1,extraout_x1_00,uVar8,&uStack_b8,&local_c0);
        goto LAB_00020a90;
      }
      pcVar16 = &cf_W_TN_U;
      if (pcVar18 != (cfstringStruct *)0x0) {
        pcVar16 = pcVar18;
      }
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar22._8_8_,&cf_W_g);
      uVar10 = _objc_retainAutoreleasedReturnValue();
      _DIWeatherLog();
      _objc_release(uVar10);
      objcMsg_publishStatusText_(param_1,extraout_x1,pcVar16);
    }
    else {
LAB_00020a8c:
      uVar4 = 1;
LAB_00020a90:
      lVar9 = objcMsg_weatherSource(param_1);
      pcVar18 = &cf_caiyun;
      if (lVar9 != 1) {
        pcVar18 = &cf_apple;
      }
      auVar22 = _objc_retain(pcVar18);
      pcVar18 = auVar22._0_8_;
      if ((uVar4 & 1) == 0) {
        pcVar16 = &cf______;
      }
      else {
        pcVar16 = &cf_________4f___4f;
      }
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar22._8_8_,pcVar16);
      uVar10 = _objc_retainAutoreleasedReturnValue();
      objcMsg_currentCityID(param_1);
      lVar9 = _objc_retainAutoreleasedReturnValue();
      if (lVar9 == 0) {
        uVar5 = 1;
      }
      else {
        objcMsg_currentCityID(param_1);
        auVar22 = _objc_retainAutoreleasedReturnValue();
        uVar5 = objcMsg_isEqualToString_(uVar10,auVar22._8_8_,auVar22._0_8_);
        uVar5 = uVar5 ^ 1;
        _objc_release(auVar22._0_8_);
      }
      _objc_release(lVar9);
      auVar22 = objcMsg_networkUsableNow(param_1);
      objcMsg_setNetworkReachable_(param_1,auVar22._8_8_,auVar22._0_8_);
      if ((auVar22 & (undefined  [16])0x1) == (undefined  [16])0x0) {
        objcMsg_setRetryAttempt_(param_1,extraout_x1_01,0);
        objcMsg_cancelPendingRefresh(param_1);
        objcMsg_stopTimer(param_1);
        uVar7 = objcMsg_lockedOrBlanked(param_1);
        if ((uVar7 & 1) != 0) goto LAB_000210a8;
        if (uVar5 == 0) {
LAB_00020c84:
          objcMsg_latestSnapshot(param_1);
          lVar9 = _objc_retainAutoreleasedReturnValue();
          _objc_release();
          if (lVar9 != 0) goto LAB_000210a8;
          pcVar16 = &cf_I__Q__TQ_TR7Re;
          pcVar17 = &cf_S_MReQ__TQ_TeSb;
          uVar11 = extraout_x1_03;
        }
        else {
          objcMsg_latestSnapshot(param_1);
          lVar9 = _objc_retainAutoreleasedReturnValue();
          _objc_release();
          if (lVar9 == 0) goto LAB_00020c84;
          pcVar16 = &cf__RbcW_TQ_T7Re;
          pcVar17 = &cf__RbcW_TQ_TeSb;
          uVar11 = extraout_x1_02;
        }
        if (lVar14 != 1) {
          pcVar17 = pcVar16;
        }
        objcMsg_publishStatusText_(param_1,uVar11,pcVar17);
      }
      else {
        iVar3 = objcMsg_lockedOrBlanked();
        if (iVar3 == 0) {
          objcMsg_date(&_OBJC_CLASS___NSDate);
          uVar11 = _objc_retainAutoreleasedReturnValue();
          objcMsg_lastAttemptDate(param_1);
          lVar9 = _objc_retainAutoreleasedReturnValue();
          if (lVar9 == 0) {
            bVar1 = false;
          }
          else {
            objcMsg_lastSuccessDate(param_1);
            lVar12 = _objc_retainAutoreleasedReturnValue();
            if (lVar12 == 0) {
              bVar1 = true;
            }
            else {
              objcMsg_lastAttemptDate(param_1);
              uVar13 = _objc_retainAutoreleasedReturnValue();
              objcMsg_lastSuccessDate(param_1);
              auVar22 = _objc_retainAutoreleasedReturnValue();
              dVar19 = (double)objcMsg_timeIntervalSinceDate_(uVar13,auVar22._8_8_,auVar22._0_8_);
              bVar1 = 0.0 < dVar19;
              _objc_release(auVar22._0_8_);
              _objc_release(uVar13);
            }
            _objc_release(lVar12);
          }
          _objc_release(lVar9);
          if (auVar21._0_4_ == 0) {
            if (lVar14 != 1) {
              if ((uVar5 & 1) == 0) {
                objcMsg_lastSuccessDate(param_1);
                lVar14 = _objc_retainAutoreleasedReturnValue();
                if (lVar14 != 0) {
                  objcMsg_lastSuccessDate(param_1);
                  auVar21 = _objc_retainAutoreleasedReturnValue();
                  dVar19 = (double)objcMsg_timeIntervalSinceDate_(uVar11,auVar21._8_8_,auVar21._0_8_);
                  dVar20 = (double)objcMsg_refreshInterval(param_1);
                  _objc_release(auVar21._0_8_);
                  _objc_release(lVar14);
                  if (dVar19 < dVar20) goto LAB_00020e24;
                }
              }
              if ((param_4 & 1) == 0) {
                objcMsg_lastAttemptDate(param_1);
                lVar14 = _objc_retainAutoreleasedReturnValue();
                bVar2 = false;
                if (lVar14 != 0) {
                  bVar2 = bVar1;
                }
                if (bVar2) {
                  objcMsg_lastAttemptDate(param_1);
                  auVar21 = _objc_retainAutoreleasedReturnValue();
                  dVar19 = (double)objcMsg_timeIntervalSinceDate_(uVar11,auVar21._8_8_,auVar21._0_8_);
                  _objc_release(auVar21._0_8_);
                  _objc_release(lVar14);
                  if (dVar19 < 60.0) goto LAB_000210a0;
                }
                else {
                  _objc_release(lVar14);
                }
              }
            }
LAB_00020f20:
            uVar7 = objcMsg_fetchInFlight(param_1);
            if (((uVar7 & 1) != 0) || (iVar3 = objcMsg_geocodeInFlight(param_1), iVar3 != 0)) {
              if (param_4 == 0) goto LAB_000210a0;
              auVar21 = objcMsg_fetchGeneration(param_1);
              objcMsg_setFetchGeneration_(param_1,auVar21._8_8_,auVar21._0_8_ + 1);
              objcMsg_setFetchInFlight_(param_1,extraout_x1_05,0);
              objcMsg_setGeocodeInFlight_(param_1,extraout_x1_06,0);
              objcMsg_cancelActiveHTTPFetch(param_1);
              objcMsg_geocoder(param_1);
              uVar13 = _objc_retainAutoreleasedReturnValue();
              iVar3 = objcMsg_isGeocoding();
              _objc_release(uVar13);
              if (iVar3 != 0) {
                objcMsg_geocoder(param_1);
                uVar13 = _objc_retainAutoreleasedReturnValue();
                objcMsg_cancelGeocode();
                _objc_release(uVar13);
              }
            }
            objcMsg_cancelPendingRefresh(param_1);
            if ((uVar4 & 1) == 0) {
              objcMsg_geocodeAndRefreshCity_reason_(param_1,extraout_x1_07,uVar8,uVar6);
            }
            else {
              _objc_alloc(&_OBJC_CLASS___CLLocation);
              uVar13 = objcMsg_initWithLatitude_longitude_(uStack_b8,local_c0);
              objcMsg_weatherSource(param_1);
              auVar21 = objcMsg_length(uVar6);
              objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar21._8_8_,&cf_Bl);
              uVar15 = _objc_retainAutoreleasedReturnValue();
              _DIWeatherLog();
              _objc_release(uVar15);
              objcMsg_refreshWithLocation_locationName_cityID_(param_1,extraout_x1_08,uVar13,uVar8,uVar10);
              _objc_release(uVar13);
            }
          }
          else {
            if ((uVar5 & 1) != 0) goto LAB_00020f20;
            objcMsg_lastSuccessDate(param_1);
            lVar14 = _objc_retainAutoreleasedReturnValue();
            if (lVar14 == 0) {
LAB_00020ea4:
              if (bVar1) {
                objcMsg_lastAttemptDate(param_1);
                lVar14 = _objc_retainAutoreleasedReturnValue();
                if (lVar14 != 0) {
                  objcMsg_lastAttemptDate(param_1);
                  auVar21 = _objc_retainAutoreleasedReturnValue();
                  dVar19 = (double)objcMsg_timeIntervalSinceDate_(uVar11,auVar21._8_8_,auVar21._0_8_);
                  _objc_release(auVar21._0_8_);
                  _objc_release(lVar14);
                  if (dVar19 < 10.0) {
                    _DIWeatherLog(&cf_Sb);
                    goto LAB_000210a0;
                  }
                }
              }
              goto LAB_00020f20;
            }
            objcMsg_lastSuccessDate(param_1);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            dVar19 = (double)objcMsg_timeIntervalSinceDate_(uVar11,auVar21._8_8_,auVar21._0_8_);
            _objc_release(auVar21._0_8_);
            _objc_release(lVar14);
            if (300.0 <= dVar19) goto LAB_00020ea4;
            objcMsg_lastSuccessDate(param_1);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            objcMsg_timeIntervalSinceDate_(uVar11,auVar21._8_8_,auVar21._0_8_);
            _objc_release(auVar21._0_8_);
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,extraout_x1_04,&cf_Sb);
            uVar13 = _objc_retainAutoreleasedReturnValue();
            _DIWeatherLog();
            _objc_release(uVar13);
LAB_00020e24:
            objcMsg_cancelPendingRefresh(param_1);
          }
LAB_000210a0:
          _objc_release(uVar11);
        }
        else {
          objcMsg_cancelPendingRefresh(param_1);
        }
      }
LAB_000210a8:
      _objc_release(uVar10);
    }
    _objc_release(pcVar18);
  }
  _objc_release(uVar8);
LAB_00020918:
  _objc_release(uVar6);
  return;
}

/* ---- 0x210d0  -_DIWeatherProvider_bubbleDidShow_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_bubbleDidShow_(ID param_1,SEL param_2)

{
  undefined auVar1 [16];
  undefined *local_48;
  undefined8 local_40;
  code *local_38;
  undefined *puStack_30;
  ID local_28;
  
  auVar1 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((auVar1 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    local_48 = PTR___NSConcreteStackBlock_00050238;
    local_40 = 0xc2000000;
    local_38 = FUN_00021180;
    puStack_30 = &DAT_000509a0;
    local_28 = param_1;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_48);
  }
  else {
    objcMsg_setBubbleVisible_(param_1,auVar1._8_8_,1);
    auVar1 = objcMsg_refreshMode(param_1);
    if (auVar1._0_8_ == 1) {
      objcMsg_refreshIfNeededWithReason_force_(param_1,auVar1._8_8_,&cf_Sb,0);
      return;
    }
  }
  return;
}

/* ---- 0x21188  -_DIWeatherProvider_bubbleDidHide_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_bubbleDidHide_(ID param_1,SEL param_2)

{
  long lVar1;
  undefined auVar2 [16];
  undefined *local_48;
  undefined8 local_40;
  code *local_38;
  undefined *puStack_30;
  ID local_28;
  
  auVar2 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  if ((auVar2 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    local_48 = PTR___NSConcreteStackBlock_00050238;
    local_40 = 0xc2000000;
    local_38 = FUN_00021254;
    puStack_30 = &DAT_000509a0;
    local_28 = param_1;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_48);
  }
  else {
    objcMsg_setBubbleVisible_(param_1,auVar2._8_8_,0);
    lVar1 = objcMsg_refreshMode(param_1);
    if (lVar1 == 1) {
      auVar2 = objcMsg_retryAttempt(param_1);
      objcMsg_setRetryAttempt_(param_1,auVar2._8_8_,0);
      objcMsg_cancelPendingRefresh(param_1);
      if (auVar2._0_8_ != 0) {
        _DIWeatherLog(&cf_Sm);
        return;
      }
    }
  }
  return;
}

/* ---- 0x2125c  -_DIWeatherProvider_setLockedOrBlanked:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLockedOrBlanked__
               (ID param_1,SEL param_2,bool param_3)

{
  long lVar1;
  undefined8 extraout_x1;
  undefined auVar2 [16];
  undefined *local_50;
  undefined8 local_48;
  code *local_40;
  undefined *puStack_38;
  ID local_30;
  undefined local_28;
  
  auVar2 = objcMsg_isMainThread(&_OBJC_CLASS___NSThread);
  local_28 = (undefined)param_3;
  if ((auVar2 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    local_50 = PTR___NSConcreteStackBlock_00050238;
    local_48 = 0xc2000000;
    local_40 = FUN_0002136c;
    puStack_38 = &DAT_00050d20;
    local_30 = param_1;
    _dispatch_async(PTR___dispatch_main_q_00050270,&local_50);
  }
  else if (*(byte *)(param_1 + 10) != param_3) {
    *(undefined *)(param_1 + 10) = local_28;
    if (param_3 != 0) {
      objcMsg_setRetryAttempt_(param_1,auVar2._8_8_,0);
      objcMsg_activeCaiyunTask(param_1);
      lVar1 = _objc_retainAutoreleasedReturnValue();
      _objc_release();
      if (lVar1 != 0) {
        auVar2 = objcMsg_fetchGeneration(param_1);
        objcMsg_setFetchGeneration_(param_1,auVar2._8_8_,auVar2._0_8_ + 1);
        objcMsg_setFetchInFlight_(param_1,extraout_x1,0);
        objcMsg_cancelActiveHTTPFetch(param_1);
      }
      objcMsg_cancelPendingRefresh(param_1);
      objcMsg_stopTimer(param_1);
      return;
    }
    objcMsg_updateTimerLifecycle(param_1);
    return;
  }
  return;
}

/* ---- 0x2137c  -_DIWeatherProvider_configureWithEnabled:mode:refreshInterval:_ ---- */
/* Function Stack Size: 0x24 bytes */

void DIWeatherProvider::__DIWeatherProvider_configureWithEnabled_mode_refreshInterval__
               (ID param_1,SEL param_2,bool param_3,long_long param_4,double param_5)

{
  double dVar1;
  undefined *local_50;
  undefined8 local_48;
  code *local_40;
  undefined *puStack_38;
  ID local_30;
  ulong uStack_28;
  double local_20;
  undefined local_18;
  
  dVar1 = 300.0;
  if (300.0 <= param_5) {
    dVar1 = param_5;
  }
  local_48 = 0xc2000000;
  local_50 = PTR___NSConcreteStackBlock_00050238;
  local_20 = 86400.0;
  if (dVar1 <= 86400.0) {
    local_20 = dVar1;
  }
  local_40 = FUN_00021404;
  puStack_38 = &DAT_00050ed0;
  uStack_28 = (ulong)(param_4 == 1);
  local_18 = (undefined)param_3;
  local_30 = param_1;
  _dispatch_async(PTR___dispatch_main_q_00050270,&local_50);
  return;
}

/* ---- 0x21860  -_DIWeatherProvider_stopTimer_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider_stopTimer_(ID param_1,SEL param_2)

{
  long lVar1;
  dispatch_source_t source;
  undefined8 extraout_x1;
  
  objcMsg_refreshTimer();
  lVar1 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  if (lVar1 != 0) {
    objcMsg_refreshTimer(param_1);
    source = (dispatch_source_t)_objc_retainAutoreleasedReturnValue();
    _dispatch_source_cancel(source);
    _objc_release(source);
    objcMsg_setRefreshTimer_(param_1,extraout_x1,0);
    _DIWeatherLog(&cf__ehV__Pbk);
    return;
  }
  return;
}

/* ---- 0x218d4  -_DIWeatherProvider_startTimerWithInterval:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_startTimerWithInterval__
               (ID param_1,SEL param_2,double param_3)

{
  dispatch_object_t object;
  dispatch_time_t start;
  undefined8 uVar1;
  undefined8 extraout_x1;
  double dVar2;
  undefined *local_70;
  undefined8 local_68;
  code *local_60;
  undefined *puStack_58;
  undefined auStack_50 [8];
  undefined auStack_48 [8];
  
  objcMsg_stopTimer();
  object._os_obj =
       (_os_object_s *)
       _dispatch_source_create
                 ((dispatch_source_type_t)PTR___dispatch_source_type_timer_00050278,0,0,
                  (dispatch_queue_t)PTR___dispatch_main_q_00050270);
  dVar2 = 60000000000.0;
  if (param_3 * 0.1 <= 60.0) {
    dVar2 = param_3 * 0.1 * 1000000000.0;
  }
  start = _dispatch_time(0,(long)(param_3 * 1000000000.0));
  _dispatch_source_set_timer
            ((dispatch_source_t)object._os_obj,start,(long)(param_3 * 1000000000.0),(long)dVar2);
  _objc_initWeak(auStack_48,param_1);
  local_70 = PTR___NSConcreteStackBlock_00050238;
  local_68 = 0xc2000000;
  local_60 = FUN_00021a5c;
  puStack_58 = &DAT_00050b18;
  _objc_copyWeak(auStack_50,auStack_48);
  _dispatch_source_set_event_handler(object._os_obj,&local_70);
  objcMsg_setRefreshTimer_(param_1,extraout_x1,object._os_obj);
  _dispatch_resume(object);
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  _DIWeatherLog();
  _objc_release(uVar1);
  _objc_destroyWeak(auStack_50);
  _objc_destroyWeak(auStack_48);
  _objc_release(object._os_obj);
  return;
}

/* ---- 0x21a90  -_DIWeatherProvider_latestSnapshot_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_latestSnapshot_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x10);
}

/* ---- 0x21a98  -_DIWeatherProvider_setLatestSnapshot:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLatestSnapshot__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x10,param_3);
  return;
}

/* ---- 0x21aa4  -_DIWeatherProvider_onUpdate_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_onUpdate_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x18);
}

/* ---- 0x21aac  -_DIWeatherProvider_setOnUpdate:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setOnUpdate__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x21ab4  -_DIWeatherProvider_cityModel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_cityModel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x20);
}

/* ---- 0x21abc  -_DIWeatherProvider_setCityModel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setCityModel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x20,param_3);
  return;
}

/* ---- 0x21ac8  -_DIWeatherProvider_refreshTimer_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_refreshTimer_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x28);
}

/* ---- 0x21ad0  -_DIWeatherProvider_setRefreshTimer:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setRefreshTimer__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x28,param_3);
  return;
}

/* ---- 0x21adc  -_DIWeatherProvider_enabled_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_enabled_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 8);
}

/* ---- 0x21ae4  -_DIWeatherProvider_setEnabled:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setEnabled__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 8) = (char)param_3;
  return;
}

/* ---- 0x21aec  -_DIWeatherProvider_refreshInterval_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIWeatherProvider::__DIWeatherProvider_refreshInterval_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + 0x30);
}

/* ---- 0x21af4  -_DIWeatherProvider_setRefreshInterval:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setRefreshInterval__
               (ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + 0x30) = param_3;
  return;
}

/* ---- 0x21afc  -_DIWeatherProvider_fetchInFlight_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_fetchInFlight_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 9);
}

/* ---- 0x21b04  -_DIWeatherProvider_setFetchInFlight:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setFetchInFlight__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 9) = (char)param_3;
  return;
}

/* ---- 0x21b0c  -_DIWeatherProvider_lastSuccessDate_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_lastSuccessDate_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x38);
}

/* ---- 0x21b14  -_DIWeatherProvider_setLastSuccessDate:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLastSuccessDate__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x38,param_3);
  return;
}

/* ---- 0x21b20  -_DIWeatherProvider_lastAttemptDate_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_lastAttemptDate_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x40);
}

/* ---- 0x21b28  -_DIWeatherProvider_setLastAttemptDate:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLastAttemptDate__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x40,param_3);
  return;
}

/* ---- 0x21b34  -_DIWeatherProvider_currentCityID_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_currentCityID_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x48);
}

/* ---- 0x21b3c  -_DIWeatherProvider_setCurrentCityID:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setCurrentCityID__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x21b44  -_DIWeatherProvider_fetchGeneration_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DIWeatherProvider::__DIWeatherProvider_fetchGeneration_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x50);
}

/* ---- 0x21b4c  -_DIWeatherProvider_setFetchGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setFetchGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x50) = param_3;
  return;
}

/* ---- 0x21b54  -_DIWeatherProvider_lastStatusText_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_lastStatusText_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x58);
}

/* ---- 0x21b5c  -_DIWeatherProvider_setLastStatusText:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLastStatusText__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x21b64  -_DIWeatherProvider_lockedOrBlanked_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_lockedOrBlanked_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 10);
}

/* ---- 0x21b6c  -_DIWeatherProvider_networkReachable_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_networkReachable_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xb);
}

/* ---- 0x21b74  -_DIWeatherProvider_setNetworkReachable:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setNetworkReachable__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xb) = (char)param_3;
  return;
}

/* ---- 0x21b7c  -_DIWeatherProvider_refreshMode_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DIWeatherProvider::__DIWeatherProvider_refreshMode_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x60);
}

/* ---- 0x21b84  -_DIWeatherProvider_setRefreshMode:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setRefreshMode__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x60) = param_3;
  return;
}

/* ---- 0x21b8c  -_DIWeatherProvider_bubbleVisible_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_bubbleVisible_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xc);
}

/* ---- 0x21b94  -_DIWeatherProvider_setBubbleVisible:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setBubbleVisible__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xc) = (char)param_3;
  return;
}

/* ---- 0x21b9c  -_DIWeatherProvider_retryAttempt_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DIWeatherProvider::__DIWeatherProvider_retryAttempt_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x68);
}

/* ---- 0x21ba4  -_DIWeatherProvider_setRetryAttempt:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setRetryAttempt__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x68) = param_3;
  return;
}

/* ---- 0x21bac  -_DIWeatherProvider_deferredGeneration_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long
DIWeatherProvider::__DIWeatherProvider_deferredGeneration_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + 0x70);
}

/* ---- 0x21bb4  -_DIWeatherProvider_setDeferredGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setDeferredGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + 0x70) = param_3;
  return;
}

/* ---- 0x21bbc  -_DIWeatherProvider_geocoder_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_geocoder_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x78);
}

/* ---- 0x21bc4  -_DIWeatherProvider_setGeocoder:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setGeocoder__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x78,param_3);
  return;
}

/* ---- 0x21bd0  -_DIWeatherProvider_geocodeInFlight_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_geocodeInFlight_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xd);
}

/* ---- 0x21bd8  -_DIWeatherProvider_setGeocodeInFlight:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setGeocodeInFlight__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xd) = (char)param_3;
  return;
}

/* ---- 0x21be0  -_DIWeatherProvider_cityCoordCache_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_cityCoordCache_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x80);
}

/* ---- 0x21be8  -_DIWeatherProvider_setCityCoordCache:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setCityCoordCache__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0x80,param_3);
  return;
}

/* ---- 0x21bf4  -_DIWeatherProvider_cityCoordCacheLoaded_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIWeatherProvider::__DIWeatherProvider_cityCoordCacheLoaded_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + 0xe);
}

/* ---- 0x21bfc  -_DIWeatherProvider_setCityCoordCacheLoaded:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIWeatherProvider::__DIWeatherProvider_setCityCoordCacheLoaded__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + 0xe) = (char)param_3;
  return;
}

/* ---- 0x21c04  -_DIWeatherProvider_lastConfiguredCityKey_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_lastConfiguredCityKey_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x88);
}

/* ---- 0x21c0c  -_DIWeatherProvider_setLastConfiguredCityKey:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLastConfiguredCityKey__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x21c14  -_DIWeatherProvider_weatherSource_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DIWeatherProvider::__DIWeatherProvider_weatherSource_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + 0x90);
}

/* ---- 0x21c1c  -_DIWeatherProvider_setWeatherSource:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setWeatherSource__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + 0x90) = param_3;
  return;
}

/* ---- 0x21c24  -_DIWeatherProvider_lastConfiguredToken_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_lastConfiguredToken_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0x98);
}

/* ---- 0x21c2c  -_DIWeatherProvider_setLastConfiguredToken:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setLastConfiguredToken__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x21c34  -_DIWeatherProvider_caiyunSession_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_caiyunSession_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0xa0);
}

/* ---- 0x21c3c  -_DIWeatherProvider_setCaiyunSession:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setCaiyunSession__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0xa0,param_3);
  return;
}

/* ---- 0x21c48  -_DIWeatherProvider_activeCaiyunTask_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIWeatherProvider::__DIWeatherProvider_activeCaiyunTask_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + 0xa8);
}

/* ---- 0x21c50  -_DIWeatherProvider_setActiveCaiyunTask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIWeatherProvider::__DIWeatherProvider_setActiveCaiyunTask__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + 0xa8,param_3);
  return;
}

/* ---- 0x21c5c  -_DIWeatherProvider_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIWeatherProvider::__DIWeatherProvider__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + 0xa8,0);
  _objc_storeStrong(param_1 + 0xa0,0);
  _objc_storeStrong(param_1 + 0x98,0);
  _objc_storeStrong(param_1 + 0x88,0);
  _objc_storeStrong(param_1 + 0x80,0);
  _objc_storeStrong(param_1 + 0x78,0);
  _objc_storeStrong(param_1 + 0x58,0);
  _objc_storeStrong(param_1 + 0x48,0);
  _objc_storeStrong(param_1 + 0x40,0);
  _objc_storeStrong(param_1 + 0x38,0);
  _objc_storeStrong(param_1 + 0x28,0);
  _objc_storeStrong(param_1 + 0x20,0);
  _objc_storeStrong(param_1 + 0x18,0);
  _objc_storeStrong(param_1 + 0x10,0);
  return;
}
