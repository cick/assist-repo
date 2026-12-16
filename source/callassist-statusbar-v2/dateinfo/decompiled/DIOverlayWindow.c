//
//  DIOverlayWindow —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x865c  -_DIOverlayWindow_targetOrientation_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DIOverlayWindow::__DIOverlayWindow_targetOrientation_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + (long)_targetOrientation);
}

/* ---- 0x866c  -_DIOverlayWindow_di_commonInit_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIOverlayWindow::__DIOverlayWindow_di_commonInit_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 uVar2;
  long lVar3;
  undefined auVar4 [16];
  
  lVar3 = (long)_rootView;
  if (*(long *)(param_1 + lVar3) != 0) {
    return;
  }
  *(undefined8 *)(param_1 + (long)_targetOrientation) = 1;
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(param_1,auVar4._8_8_,auVar4._0_8_);
  _objc_release(auVar4._0_8_);
  objcMsg_setOpaque_(param_1,extraout_x1,0);
  objcMsg_setHidden_(param_1,extraout_x1_00,0);
  objcMsg_setUserInteractionEnabled_(param_1,extraout_x1_01,1);
  uVar1 = _objc_alloc(&objc::class_t::DIOverlayRootView);
  objcMsg_bounds(param_1);
  uVar1 = objcMsg_initWithFrame_(uVar1);
  uVar2 = *(undefined8 *)(param_1 + lVar3);
  *(undefined8 *)(param_1 + lVar3) = uVar1;
  _objc_release(uVar2);
  objcMsg_setAutoresizingMask_(*(undefined8 *)(param_1 + lVar3),extraout_x1_02,0);
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(*(undefined8 *)(param_1 + lVar3),auVar4._8_8_,auVar4._0_8_);
  _objc_release(auVar4._0_8_);
  objcMsg_setOpaque_(*(undefined8 *)(param_1 + lVar3),extraout_x1_03,0);
  objcMsg_setOverlay_(*(undefined8 *)(param_1 + lVar3),extraout_x1_04,param_1);
  objcMsg_addSubview_(param_1,extraout_x1_05,*(undefined8 *)(param_1 + lVar3));
  return;
}

/* ---- 0x8794  -_DIOverlayWindow_initWithFrame:_ ---- */
/* Function Stack Size: 0x30 bytes */

ID DIOverlayWindow::__DIOverlayWindow_initWithFrame__(ID param_1,SEL param_2,CGRect param_3)

{
  ID IVar1;
  ID local_30;
  class_t *pcStack_28;
  
  pcStack_28 = &objc::class_t::DIOverlayWindow;
  local_30 = param_1;
  IVar1 = _objc_msgSendSuper2(param_3.field0_0x0,param_3.field0_0x0.field1_0x8,param_3.field1_0x10,
                              param_3.field1_0x10.field1_0x8,&local_30,"initWithFrame:");
  if (IVar1 != 0) {
    objcMsg_di_commonInit(IVar1);
  }
  return IVar1;
}

/* ---- 0x87e4  -_DIOverlayWindow_initWithWindowScene:_ ---- */
/* Function Stack Size: 0x18 bytes */

ID DIOverlayWindow::__DIOverlayWindow_initWithWindowScene__(ID param_1,SEL param_2,ID param_3)

{
  int iVar1;
  undefined8 uVar2;
  ID IVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  ulong uVar6;
  undefined8 uVar7;
  undefined8 in_d1;
  undefined8 in_d2;
  undefined8 uVar8;
  undefined8 in_d3;
  undefined8 uVar9;
  ID local_60;
  class_t *pcStack_58;
  
  uVar2 = _objc_retain(param_3);
  pcStack_58 = &objc::class_t::DIOverlayWindow;
  local_60 = param_1;
  IVar3 = _objc_msgSendSuper2(&local_60,"initWithWindowScene:",uVar2);
  if (IVar3 != 0) {
    objcMsg_coordinateSpace(uVar2);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    uVar7 = objcMsg_bounds();
    _objc_release(uVar4);
    uVar4 = in_d1;
    uVar8 = in_d2;
    uVar9 = in_d3;
    iVar1 = _CGRectIsEmpty(uVar7,in_d1,in_d2,in_d3);
    if (iVar1 != 0) {
      objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
      uVar5 = _objc_retainAutoreleasedReturnValue();
      uVar7 = objcMsg_bounds();
      _objc_release(uVar5);
      in_d1 = uVar4;
      in_d2 = uVar8;
      in_d3 = uVar9;
    }
    objcMsg_frame(IVar3);
    uVar6 = _CGRectEqualToRect();
    if ((uVar6 & 1) == 0) {
      objcMsg_setFrame_(uVar7,in_d1,in_d2,in_d3,IVar3);
    }
    objcMsg_di_commonInit(IVar3);
  }
  _objc_release(uVar2);
  return IVar3;
}

/* ---- 0x891c  -_DIOverlayWindow_screenBounds_ ---- */
/* Function Stack Size: 0x10 bytes */

void __thiscall
DIOverlayWindow::__DIOverlayWindow_screenBounds_
          (CGRect *__return_storage_ptr__,DIOverlayWindow *this,ID param_1,SEL param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 in_d1;
  undefined8 in_d2;
  undefined8 in_d3;
  
  objcMsg_windowScene();
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_coordinateSpace();
  uVar3 = _objc_retainAutoreleasedReturnValue();
  uVar4 = objcMsg_bounds();
  _objc_release(uVar3);
  _objc_release(uVar2);
  iVar1 = _CGRectIsEmpty(uVar4,in_d1,in_d2,in_d3);
  if (iVar1 != 0) {
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_bounds();
    _objc_release(uVar2);
  }
  return;
}

/* ---- 0x89e4  -_DIOverlayWindow_configureForTargetOrientation:orientedFrame:_ ---- */
/* Function Stack Size: 0x38 bytes */

void DIOverlayWindow::__DIOverlayWindow_configureForTargetOrientation_orientedFrame__
               (ID param_1,SEL param_2,long_long param_3,CGRect param_4)

{
  long lVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 uVar5;
  double dVar6;
  undefined8 uVar7;
  double dVar8;
  double dVar9;
  double dVar10;
  double dVar11;
  double dVar12;
  double dVar13;
  double dVar14;
  double dVar15;
  undefined auVar16 [16];
  undefined8 local_140;
  undefined8 uStack_138;
  double dStack_130;
  undefined8 uStack_128;
  undefined8 local_120;
  undefined8 uStack_118;
  undefined8 local_110;
  undefined8 uStack_108;
  double dStack_100;
  undefined8 uStack_f8;
  undefined8 local_f0;
  undefined8 uStack_e8;
  undefined8 local_e0;
  undefined8 uStack_d8;
  undefined8 local_d0;
  undefined8 uStack_c8;
  undefined8 uStack_c0;
  undefined8 uStack_b8;
  undefined8 local_b0;
  undefined8 uStack_a8;
  double dStack_a0;
  undefined8 uStack_98;
  undefined8 local_90;
  undefined8 uStack_88;
  
  dVar14 = param_4.field1_0x10.field1_0x8;
  dVar12 = param_4.field1_0x10;
  dVar8 = param_4.field0_0x0.field1_0x8;
  dVar11 = param_4.field0_0x0;
  *(long_long *)(param_1 + (long)_targetOrientation) = param_3;
  dVar6 = dVar12;
  dVar10 = dVar14;
  objcMsg_screen();
  lVar1 = _objc_retainAutoreleasedReturnValue();
  if (lVar1 == 0) {
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar2 = _objc_retainAutoreleasedReturnValue();
  }
  else {
    uVar2 = _objc_retain(lVar1);
  }
  _objc_release(lVar1);
  objcMsg_fixedCoordinateSpace(uVar2);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bounds();
  dVar9 = dVar6;
  dVar13 = dVar10;
  _objc_release(uVar3);
  if ((dVar6 <= 0.0) || (dVar10 <= 0.0)) {
    objcMsg_screenBounds(param_1);
    dVar10 = dVar13;
    dVar6 = dVar9;
  }
  lVar1 = _DIOrientationOfView(param_1);
  dVar9 = dVar8;
  dVar13 = dVar12;
  dVar15 = dVar14;
  _DIRectFromOrientedToFixed(dVar11,dVar8,dVar12,dVar14,dVar6,dVar10,param_3);
  uVar3 = _DIRectFromFixedToOriented(lVar1);
  uVar4 = _CGRectIsEmpty();
  if ((uVar4 & 1) == 0) {
    objcMsg_frame(param_1);
    uVar4 = _CGRectEqualToRect();
    if ((uVar4 & 1) == 0) {
      objcMsg_setFrame_(uVar3,dVar9,dVar13,dVar15,param_1);
    }
  }
  dVar6 = 0.0;
  dVar10 = 0.0;
  if (param_3 - 2 < 3) {
    dVar10 = *(double *)(&DAT_000332c0 + (param_3 - 2) * 8);
  }
  if (lVar1 - 2U < 3) {
    dVar6 = *(double *)(&DAT_000332c0 + (lVar1 - 2U) * 8);
  }
  if (0.01 <= ABS(dVar10 - dVar6)) {
    _CGAffineTransformMakeRotation(&local_b0,dVar10 - dVar6);
  }
  else {
    uStack_a8 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 8);
    local_b0 = *(undefined8 *)PTR__CGAffineTransformIdentity_00050048;
    uStack_98 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x18);
    dStack_a0 = *(double *)(PTR__CGAffineTransformIdentity_00050048 + 0x10);
    uStack_88 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x28);
    local_90 = *(undefined8 *)(PTR__CGAffineTransformIdentity_00050048 + 0x20);
  }
  uVar3 = _CGRectGetWidth(dVar11,dVar8,dVar12,dVar14);
  uVar7 = _CGRectGetHeight(dVar11,dVar8,dVar12,dVar14);
  objcMsg_bounds(param_1);
  dVar6 = (double)_CGRectGetWidth();
  objcMsg_bounds(param_1);
  dVar10 = (double)_CGRectGetHeight();
  lVar1 = (long)_rootView;
  if (*(long *)(param_1 + lVar1) == 0) {
    uVar5 = 0;
    uStack_c8 = 0;
    local_d0 = 0;
    uStack_b8 = 0;
    uStack_c0 = 0;
    uStack_d8 = 0;
    local_e0 = 0;
  }
  else {
    objcMsg_transform(&local_e0);
    uVar5 = *(undefined8 *)(param_1 + lVar1);
  }
  uStack_108 = uStack_a8;
  local_110 = local_b0;
  uStack_f8 = uStack_98;
  dStack_100 = dStack_a0;
  uStack_e8 = uStack_88;
  local_f0 = local_90;
  dVar11 = dStack_a0;
  auVar16 = _CGAffineTransformEqualToTransform(&local_e0,&local_110);
  if ((auVar16 & (undefined  [16])0x1) == (undefined  [16])0x0) {
    uStack_138 = uStack_a8;
    local_140 = local_b0;
    uStack_128 = uStack_98;
    dStack_130 = dStack_a0;
    uStack_118 = uStack_88;
    local_120 = local_90;
    dVar11 = dStack_a0;
    objcMsg_setTransform_(uVar5,auVar16._8_8_,&local_140);
    uVar5 = *(undefined8 *)(param_1 + lVar1);
  }
  objcMsg_bounds(uVar5);
  uVar4 = _CGRectEqualToRect();
  if ((uVar4 & 1) == 0) {
    dVar11 = 0.0;
    objcMsg_setBounds_(0,0,uVar3,uVar7,*(undefined8 *)(param_1 + lVar1));
  }
  dVar8 = (double)objcMsg_center(*(undefined8 *)(param_1 + lVar1));
  if ((dVar8 != dVar6 * 0.5) || (dVar11 != dVar10 * 0.5)) {
    objcMsg_setCenter_(dVar6 * 0.5,dVar10 * 0.5,*(undefined8 *)(param_1 + lVar1));
  }
  _objc_release(uVar2);
  return;
}

/* ---- 0x8d0c  -_DIOverlayWindow_pointInside:withEvent:_ ---- */
/* Function Stack Size: 0x28 bytes */

bool __thiscall
DIOverlayWindow::__DIOverlayWindow_pointInside_withEvent__
          (DIOverlayWindow *this,ID param_1,SEL param_2,CGPoint param_3,ID param_4)

{
  bool bVar1;
  undefined8 uVar2;
  ulong uVar3;
  long lVar4;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  double dVar5;
  DIOverlayWindow *local_50;
  class_t *pcStack_48;
  
  uVar2 = _objc_retain(param_2);
  uVar3 = objcMsg_passThroughOutsideBubble(this);
  if ((uVar3 & 1) == 0) {
    pcStack_48 = &objc::class_t::DIOverlayWindow;
    local_50 = this;
    bVar1 = _objc_msgSendSuper2(param_3.field0_0x0,param_3.field1_0x8,&local_50,
                                "pointInside:withEvent:",uVar2);
  }
  else {
    objcMsg_bubbleView(this);
    lVar4 = _objc_retainAutoreleasedReturnValue();
    if (((lVar4 == 0) || (uVar3 = objcMsg_isHidden(lVar4), (uVar3 & 1) != 0)) ||
       (dVar5 = (double)objcMsg_alpha(lVar4), dVar5 <= 0.01)) {
      bVar1 = 0;
    }
    else {
      objcMsg_convertPoint_toView_(param_3.field0_0x0,param_3.field1_0x8,this,extraout_x1,lVar4);
      bVar1 = objcMsg_pointInside_withEvent_(lVar4,extraout_x1_00,uVar2);
    }
    _objc_release(lVar4);
  }
  _objc_release(uVar2);
  return bVar1;
}

/* ---- 0x8e0c  -_DIOverlayWindow_presentBubble:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIOverlayWindow::__DIOverlayWindow_presentBubble__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined auVar2 [16];
  
  auVar2 = _objc_retain(param_3);
  uVar1 = auVar2._0_8_;
  objcMsg_setBubbleView_(param_1,auVar2._8_8_,uVar1);
  objcMsg_addSubview_(*(undefined8 *)(param_1 + (long)_rootView),extraout_x1,uVar1);
  _objc_release(uVar1);
  return;
}

/* ---- 0x8e58  -_DIOverlayWindow_onTapOutside_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIOverlayWindow::__DIOverlayWindow_onTapOutside_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_onTapOutside);
}

/* ---- 0x8e68  -_DIOverlayWindow_setOnTapOutside:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIOverlayWindow::__DIOverlayWindow_setOnTapOutside__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x8e74  -_DIOverlayWindow_onLayout_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIOverlayWindow::__DIOverlayWindow_onLayout_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_onLayout);
}

/* ---- 0x8e84  -_DIOverlayWindow_setOnLayout:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIOverlayWindow::__DIOverlayWindow_setOnLayout__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x8e90  -_DIOverlayWindow_bubbleView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIOverlayWindow::__DIOverlayWindow_bubbleView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_bubbleView);
}

/* ---- 0x8ea0  -_DIOverlayWindow_setBubbleView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIOverlayWindow::__DIOverlayWindow_setBubbleView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_bubbleView,param_3);
  return;
}

/* ---- 0x8eb4  -_DIOverlayWindow_passThroughOutsideBubble_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIOverlayWindow::__DIOverlayWindow_passThroughOutsideBubble_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_passThroughOutsideBubble);
}

/* ---- 0x8ec4  -_DIOverlayWindow_setPassThroughOutsideBubble:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIOverlayWindow::__DIOverlayWindow_setPassThroughOutsideBubble__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_passThroughOutsideBubble) = (char)param_3;
  return;
}

/* ---- 0x8ed4  -_DIOverlayWindow_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIOverlayWindow::__DIOverlayWindow__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + (long)_bubbleView,0);
  _objc_storeStrong(param_1 + (long)_onLayout,0);
  _objc_storeStrong(param_1 + (long)_onTapOutside,0);
  _objc_storeStrong(param_1 + (long)_rootView,0);
  return;
}
