//
//  DIDailyBarView —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x8f3c  -_DIDailyBarView_initWithFrame:_ ---- */
/* Function Stack Size: 0x30 bytes */

ID DIDailyBarView::__DIDailyBarView_initWithFrame__(ID param_1,SEL param_2,CGRect param_3)

{
  ID IVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 uVar3;
  long lVar4;
  undefined auVar5 [16];
  ID local_40;
  class_t *pcStack_38;
  
  pcStack_38 = &objc::class_t::DIDailyBarView;
  local_40 = param_1;
  auVar5 = _objc_msgSendSuper2(param_3.field0_0x0,param_3.field0_0x0.field1_0x8,param_3.field1_0x10,
                               param_3.field1_0x10.field1_0x8,&local_40,"initWithFrame:");
  IVar1 = auVar5._0_8_;
  if (IVar1 != 0) {
    objcMsg_setUserInteractionEnabled_(IVar1,auVar5._8_8_,0);
    objcMsg_setClipsToBounds_(IVar1,extraout_x1,0);
    objcMsg_layer(IVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCornerRadius_(0x4000000000000000);
    _objc_release(uVar2);
    _objc_alloc(&_OBJC_CLASS___UIImageView);
    uVar2 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
    lVar4 = (long)_shadowView;
    uVar3 = *(undefined8 *)(IVar1 + lVar4);
    *(undefined8 *)(IVar1 + lVar4) = uVar2;
    _objc_release(uVar3);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar4),extraout_x1_00,0);
    objcMsg_addSubview_(IVar1,extraout_x1_01,*(undefined8 *)(IVar1 + lVar4));
    objcMsg_layer(&_OBJC_CLASS___CAGradientLayer);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar4 = (long)_gradient;
    uVar3 = *(undefined8 *)(IVar1 + lVar4);
    *(undefined8 *)(IVar1 + lVar4) = uVar2;
    _objc_release(uVar3);
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_scale();
    objcMsg_setContentsScale_(*(undefined8 *)(IVar1 + lVar4));
    _objc_release(uVar2);
    objcMsg_setCornerRadius_(0x4000000000000000,*(undefined8 *)(IVar1 + lVar4));
    objcMsg_setStartPoint_(0,0x3fe0000000000000,*(undefined8 *)(IVar1 + lVar4));
    objcMsg_setEndPoint_(0x3ff0000000000000,0x3fe0000000000000,*(undefined8 *)(IVar1 + lVar4));
    objcMsg_layer(IVar1);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSublayer_(auVar5._0_8_,auVar5._8_8_,*(undefined8 *)(IVar1 + lVar4));
    _objc_release(auVar5._0_8_);
  }
  return IVar1;
}

/* ---- 0x90c0  -_DIDailyBarView_layoutSubviews_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIDailyBarView::__DIDailyBarView_layoutSubviews_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  double dVar2;
  undefined8 uVar3;
  undefined8 in_d1;
  undefined8 in_d2;
  undefined8 uVar4;
  undefined8 in_d3;
  undefined8 uVar5;
  undefined auVar6 [16];
  ID local_60;
  class_t *pcStack_58;
  
  pcStack_58 = &objc::class_t::DIDailyBarView;
  local_60 = param_1;
  _objc_msgSendSuper2(&local_60,"layoutSubviews");
  uVar1 = objcMsg_bounds(param_1);
  dVar2 = (double)_CGRectGetWidth();
  if ((dVar2 <= 0.0) || (dVar2 = (double)_CGRectGetHeight(uVar1,in_d1,in_d2,in_d3), dVar2 <= 0.0)) {
    objcMsg_shadowView(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    uVar1 = auVar6._0_8_;
    objcMsg_setImage_(uVar1,auVar6._8_8_,0);
  }
  else {
    uVar4 = in_d2;
    uVar5 = in_d3;
    uVar3 = _CGRectInset(uVar1,in_d1,in_d2,in_d3,0xc010000000000000,0xc010000000000000);
    objcMsg_shadowView(param_1);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar3,in_d1,uVar4,uVar5);
    _objc_release(uVar1);
    objcMsg_shadowDark(param_1);
    FUN_00009220(in_d2,in_d3);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    objcMsg_shadowView(param_1);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setImage_(auVar6._0_8_,auVar6._8_8_,uVar1);
    _objc_release(auVar6._0_8_);
  }
  _objc_release(uVar1);
  return;
}

/* ---- 0x94e0  -_DIDailyBarView_updateShadowForDark:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIDailyBarView::__DIDailyBarView_updateShadowForDark__(ID param_1,SEL param_2,bool param_3)

{
  undefined8 uVar1;
  double dVar2;
  undefined8 in_d1;
  undefined8 in_d2;
  undefined8 in_d3;
  undefined auVar3 [16];
  
  objcMsg_setShadowDark_();
  uVar1 = objcMsg_bounds(param_1);
  dVar2 = (double)_CGRectGetWidth();
  if ((0.0 < dVar2) && (dVar2 = (double)_CGRectGetHeight(uVar1,in_d1,in_d2,in_d3), 0.0 < dVar2)) {
    FUN_00009220(in_d2,in_d3,param_3);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    objcMsg_shadowView(param_1);
    auVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setImage_(auVar3._0_8_,auVar3._8_8_,uVar1);
    _objc_release(auVar3._0_8_);
    _objc_release(uVar1);
    return;
  }
  return;
}

/* ---- 0x95ac  -_DIDailyBarView_applyLow:high:rangeMin:rangeMax:lowColor:highColor:_ ---- */
/* Function Stack Size: 0x40 bytes */

void DIDailyBarView::__DIDailyBarView_applyLow_high_rangeMin_rangeMax_lowColor_highColor__
               (ID param_1,SEL param_2,double param_3,double param_4,double param_5,double param_6,
               ID param_7,ID param_8)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  double dVar3;
  double dVar4;
  double dVar5;
  double dVar6;
  double dVar7;
  double dVar8;
  undefined auVar9 [16];
  undefined8 local_78;
  undefined8 local_70;
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  dVar7 = param_4;
  dVar8 = param_5;
  dVar6 = param_6;
  uVar1 = _objc_retainAutorelease(param_7);
  uVar2 = _objc_retain(param_8);
  local_78 = objcMsg_CGColor(uVar1);
  uVar1 = _objc_retainAutorelease(uVar2);
  uVar2 = objcMsg_CGColor();
  _objc_release(uVar1);
  local_70 = uVar2;
  objcMsg_arrayWithObjects_count_(&_OBJC_CLASS___NSArray,extraout_x1,&local_78,2);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_gradient(param_1);
  auVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setColors_(auVar9._0_8_,auVar9._8_8_,uVar1);
  _objc_release(auVar9._0_8_);
  _objc_release(uVar1);
  objcMsg_bounds(param_1);
  dVar3 = (double)_CGRectGetWidth();
  objcMsg_bounds(param_1);
  dVar4 = (double)_CGRectGetHeight();
  if ((0.0 < dVar3) && (0.0 < dVar4)) {
    dVar5 = param_6 - param_5;
    if (dVar5 <= 0.0) {
      dVar5 = (double)objcMsg_bounds(param_1);
    }
    else {
      dVar6 = (param_3 - param_5) / dVar5;
      dVar5 = (param_4 - param_5) / dVar5;
      dVar7 = 0.0;
      dVar8 = 0.0;
      if (0.0 <= dVar6) {
        dVar8 = dVar6;
      }
      dVar6 = (double)NEON_fminnm(dVar8,0x3ff0000000000000);
      dVar8 = 0.0;
      if (0.0 <= dVar5) {
        dVar8 = dVar5;
      }
      dVar5 = (double)NEON_fminnm(dVar8,0x3ff0000000000000);
      dVar8 = dVar6;
      if (dVar6 <= dVar5) {
        dVar8 = dVar5;
      }
      dVar5 = dVar6 * dVar3;
      dVar8 = (dVar8 - dVar6) * dVar3;
      dVar6 = dVar4;
    }
    objcMsg_gradient(param_1);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar5,dVar7,dVar8,dVar6);
    _objc_release(uVar1);
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x978c  -_DIDailyBarView_shadowView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIDailyBarView::__DIDailyBarView_shadowView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_shadowView);
}

/* ---- 0x979c  -_DIDailyBarView_gradient_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIDailyBarView::__DIDailyBarView_gradient_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_gradient);
}

/* ---- 0x97ac  -_DIDailyBarView_shadowDark_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIDailyBarView::__DIDailyBarView_shadowDark_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_shadowDark);
}

/* ---- 0x97bc  -_DIDailyBarView_setShadowDark:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIDailyBarView::__DIDailyBarView_setShadowDark__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_shadowDark) = (char)param_3;
  return;
}

/* ---- 0x97cc  -_DIDailyBarView_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIDailyBarView::__DIDailyBarView__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + (long)_gradient,0);
  _objc_storeStrong(param_1 + (long)_shadowView,0);
  return;
}
