//
//  DIHolidayPillView —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x980c  -_DIHolidayPillView_initWithFrame:_ ---- */
/* Function Stack Size: 0x30 bytes */

ID DIHolidayPillView::__DIHolidayPillView_initWithFrame__(ID param_1,SEL param_2,CGRect param_3)

{
  ID IVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined8 uVar4;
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
  undefined8 uVar5;
  long lVar6;
  undefined auVar7 [16];
  ID local_50;
  class_t *pcStack_48;
  
  pcStack_48 = &objc::class_t::DIHolidayPillView;
  local_50 = param_1;
  auVar7 = _objc_msgSendSuper2(param_3.field0_0x0,param_3.field0_0x0.field1_0x8,param_3.field1_0x10,
                               param_3.field1_0x10.field1_0x8,&local_50,"initWithFrame:");
  IVar1 = auVar7._0_8_;
  if (IVar1 != 0) {
    objcMsg_setUserInteractionEnabled_(IVar1,auVar7._8_8_,0);
    objcMsg_layer(IVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCornerRadius_(0x4022000000000000);
    _objc_release(uVar2);
    uVar2 = *(undefined8 *)PTR__kCACornerCurveContinuous_00050390;
    objcMsg_layer(IVar1);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCornerCurve_(auVar7._0_8_,auVar7._8_8_,uVar2);
    _objc_release(auVar7._0_8_);
    objcMsg_setClipsToBounds_(IVar1,extraout_x1,1);
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_00,2);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    uVar2 = auVar7._0_8_;
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar7._8_8_,2);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_makeLabel(IVar1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_makeLabel(IVar1);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    uVar5 = auVar7._0_8_;
    objcMsg_addSubview_(IVar1,auVar7._8_8_,uVar4);
    objcMsg_addSubview_(IVar1,extraout_x1_01,uVar5);
    objcMsg_addObject_(uVar2,extraout_x1_02,uVar4);
    objcMsg_addObject_(uVar3,extraout_x1_03,uVar5);
    _objc_release(uVar5);
    _objc_release(uVar4);
    objcMsg_di_makeLabel(IVar1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_makeLabel(IVar1);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    uVar5 = auVar7._0_8_;
    objcMsg_addSubview_(IVar1,auVar7._8_8_,uVar4);
    objcMsg_addSubview_(IVar1,extraout_x1_04,uVar5);
    objcMsg_addObject_(uVar2,extraout_x1_05,uVar4);
    objcMsg_addObject_(uVar3,extraout_x1_06,uVar5);
    _objc_release(uVar5);
    _objc_release(uVar4);
    uVar4 = *(undefined8 *)(IVar1 + (long)_leftLabels);
    *(undefined8 *)(IVar1 + (long)_leftLabels) = uVar2;
    uVar2 = _objc_retain(uVar2);
    _objc_release(uVar4);
    uVar4 = *(undefined8 *)(IVar1 + (long)_rightLabels);
    *(undefined8 *)(IVar1 + (long)_rightLabels) = uVar3;
    uVar3 = _objc_retain(uVar3);
    _objc_release(uVar4);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar4 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                         *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
    lVar6 = (long)_centerDivider;
    uVar5 = *(undefined8 *)(IVar1 + lVar6);
    *(undefined8 *)(IVar1 + lVar6) = uVar4;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar6),extraout_x1_07,0);
    objcMsg_addSubview_(IVar1,extraout_x1_08,*(undefined8 *)(IVar1 + lVar6));
    _objc_release(uVar3);
    _objc_release(uVar2);
    objcMsg_applyStyleForDark_(IVar1,extraout_x1_09,0);
    objcMsg_setHidden_(IVar1,extraout_x1_10,1);
  }
  return IVar1;
}

/* ---- 0x9a94  -_DIHolidayPillView_applyStyleForDark:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayPillView::__DIHolidayPillView_applyStyleForDark__(ID param_1,SEL param_2,bool param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined auVar3 [16];
  
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(param_1,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  if (param_3 == 0) {
    uVar2 = 0x3fb999999999999a;
    uVar1 = 0;
  }
  else {
    uVar2 = 0x3fc1eb851eb851ec;
    uVar1 = 0x3ff0000000000000;
  }
  objcMsg_colorWithWhite_alpha_(uVar1,uVar2,&_OBJC_CLASS___UIColor);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_centerDivider(param_1);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar3._0_8_,auVar3._8_8_,uVar1);
  _objc_release(auVar3._0_8_);
  _objc_release(uVar1);
  return;
}

/* ---- 0x9b44  -_DIHolidayPillView_di_makeLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPillView::__DIHolidayPillView_di_makeLabel_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  ID IVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined auVar3 [16];
  
  _objc_alloc(&_OBJC_CLASS___UILabel);
  auVar3 = objcMsg_initWithFrame_(*(undefined8 *)PTR__CGRectZero_000500f8,
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                        *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18));
  uVar1 = auVar3._0_8_;
  objcMsg_setTextAlignment_(uVar1,auVar3._8_8_,1);
  objcMsg_clearColor(&_OBJC_CLASS___UIColor);
  auVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(uVar1,auVar3._8_8_,auVar3._0_8_);
  _objc_release(auVar3._0_8_);
  objcMsg_setLineBreakMode_(uVar1,extraout_x1,2);
  objcMsg_setAdjustsFontSizeToFitWidth_(uVar1,extraout_x1_00,1);
  objcMsg_setMinimumScaleFactor_(0x3fe8f5c28f5c28f6,uVar1);
  IVar2 = _objc_autoreleaseReturnValue(uVar1);
  return IVar2;
}

/* ---- 0x9be0  -_DIHolidayPillView_setCountdowns:loading:_ ---- */
/* Function Stack Size: 0x1c bytes */

void DIHolidayPillView::__DIHolidayPillView_setCountdowns_loading__
               (ID param_1,SEL param_2,ID param_3,bool param_4)

{
  ulong uVar1;
  bool bVar2;
  bool bVar3;
  uint uVar4;
  int iVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  ulong uVar9;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 uVar10;
  byte bVar11;
  bool bVar12;
  bool bVar13;
  long lVar14;
  ulong uVar15;
  undefined auVar16 [16];
  undefined auVar17 [16];
  undefined auVar18 [16];
  undefined auVar19 [16];
  undefined8 local_88;
  undefined8 local_80;
  undefined8 local_78;
  undefined8 local_70;
  long local_68;
  
  local_68 = *(long *)PTR____stack_chk_guard_00050260;
  uVar6 = _objc_retain(param_3);
  auVar16 = objcMsg_count();
  if (auVar16._0_8_ == 0) {
    objcMsg_setItems_(param_1,auVar16._8_8_,0);
  }
  else {
    auVar16 = objcMsg_copy(uVar6);
    objcMsg_setItems_(param_1,auVar16._8_8_,auVar16._0_8_);
    _objc_release(auVar16._0_8_);
  }
  objcMsg_items(param_1);
  uVar7 = _objc_retainAutoreleasedReturnValue();
  auVar16 = objcMsg_count();
  bVar2 = 0;
  if (auVar16._0_8_ == 0) {
    bVar2 = param_4;
  }
  objcMsg_setLoading_(param_1,auVar16._8_8_,bVar2);
  _objc_release(uVar7);
  objcMsg_items(param_1);
  uVar8 = _objc_retainAutoreleasedReturnValue();
  auVar16 = objcMsg_count();
  uVar7 = auVar16._8_8_;
  if (auVar16._0_8_ == 0) {
    uVar4 = objcMsg_loading(param_1);
    uVar4 = uVar4 ^ 1;
    uVar7 = extraout_x1;
  }
  else {
    uVar4 = 0;
  }
  objcMsg_setHidden_(param_1,uVar7,uVar4);
  _objc_release(uVar8);
  iVar5 = objcMsg_loading(param_1);
  if (iVar5 == 0) {
    objcMsg_items(param_1);
    uVar7 = _objc_retainAutoreleasedReturnValue();
    uVar9 = objcMsg_count();
    _objc_release(uVar7);
    bVar11 = 0;
    lVar14 = 0;
    bVar3 = true;
    do {
      bVar13 = bVar3;
      uVar15 = lVar14 << 1;
      uVar1 = lVar14 << 1 | 1;
      objcMsg_leftLabels(param_1);
      auVar16 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(auVar16._0_8_,auVar16._8_8_,lVar14);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar16._0_8_);
      objcMsg_rightLabels(param_1);
      auVar16 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(auVar16._0_8_,auVar16._8_8_,lVar14);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar16._0_8_);
      objcMsg_setHidden_(uVar7,extraout_x1_00,uVar9 <= uVar15);
      objcMsg_setHidden_(uVar8,extraout_x1_01,uVar9 <= uVar1);
      if (uVar15 < uVar9) {
        objcMsg_di_attributedTextForIndex_(param_1,extraout_x1_02,uVar15);
        auVar16 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setAttributedText_(uVar7,auVar16._8_8_,auVar16._0_8_);
        _objc_release(auVar16._0_8_);
        uVar10 = extraout_x1_04;
      }
      else {
        objcMsg_setAttributedText_(uVar7,extraout_x1_02,0);
        uVar10 = extraout_x1_03;
      }
      if (uVar1 < uVar9) {
        objcMsg_di_attributedTextForIndex_(param_1,uVar10,uVar1);
        auVar16 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setAttributedText_(uVar8,auVar16._8_8_,auVar16._0_8_);
        _objc_release(auVar16._0_8_);
      }
      else {
        objcMsg_setAttributedText_(uVar8,uVar10,0);
      }
      bVar11 = uVar9 > uVar1 | bVar11;
      _objc_release(uVar8);
      _objc_release(uVar7);
      lVar14 = 1;
      bVar3 = false;
    } while (bVar13);
    objcMsg_centerDivider(param_1);
    auVar16 = _objc_retainAutoreleasedReturnValue();
    bVar11 = (bVar11 ^ 0xff) & 1;
  }
  else {
    uVar7 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
    local_88 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
    objcMsg_systemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightRegular_00050218,
                 &_OBJC_CLASS___UIFont);
    uVar8 = _objc_retainAutoreleasedReturnValue();
    local_80 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
    local_78 = uVar8;
    objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
    auVar16 = _objc_retainAutoreleasedReturnValue();
    local_70 = auVar16._0_8_;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar16._8_8_,&local_78,&local_88,2);
    auVar17 = _objc_retainAutoreleasedReturnValue();
    uVar7 = objcMsg_initWithString_attributes_(uVar7,auVar17._8_8_,&cf_GPeBl_N_,auVar17._0_8_);
    objcMsg_leftLabels(param_1);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectAtIndexedSubscript_(auVar18._0_8_,auVar18._8_8_,0);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setAttributedText_(auVar19._0_8_,auVar19._8_8_,uVar7);
    _objc_release(auVar19._0_8_);
    _objc_release(auVar18._0_8_);
    _objc_release(uVar7);
    _objc_release(auVar17._0_8_);
    _objc_release(auVar16._0_8_);
    _objc_release(uVar8);
    bVar13 = false;
    uVar7 = 0;
    bVar3 = true;
    do {
      bVar12 = bVar3;
      if (bVar13) {
        objcMsg_leftLabels(param_1);
        auVar16 = _objc_retainAutoreleasedReturnValue();
        objcMsg_objectAtIndexedSubscript_(auVar16._0_8_,auVar16._8_8_,1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar17._0_8_,auVar17._8_8_,1);
        _objc_release(auVar17._0_8_);
        _objc_release(auVar16._0_8_);
      }
      objcMsg_rightLabels(param_1);
      auVar16 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(auVar16._0_8_,auVar16._8_8_,uVar7);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      bVar13 = true;
      objcMsg_setHidden_(auVar17._0_8_,auVar17._8_8_,1);
      _objc_release(auVar17._0_8_);
      _objc_release(auVar16._0_8_);
      uVar7 = 1;
      bVar3 = false;
    } while (bVar12);
    objcMsg_centerDivider(param_1);
    auVar16 = _objc_retainAutoreleasedReturnValue();
    bVar11 = 1;
  }
  objcMsg_setHidden_(auVar16._0_8_,auVar16._8_8_,bVar11);
  _objc_release(auVar16._0_8_);
  objcMsg_setNeedsLayout(param_1);
  _objc_release(uVar6);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_68) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0xa0ac  -_DIHolidayPillView_layoutSubviews_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayPillView::__DIHolidayPillView_layoutSubviews_(ID param_1,SEL param_2)

{
  bool bVar1;
  ulong uVar2;
  undefined8 uVar3;
  long lVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  bool bVar7;
  double dVar8;
  double dVar9;
  double dVar10;
  double dVar11;
  double dVar12;
  undefined8 uVar13;
  double dVar14;
  undefined auVar15 [16];
  ID local_a0;
  class_t *pcStack_98;
  
  pcStack_98 = &objc::class_t::DIHolidayPillView;
  local_a0 = param_1;
  _objc_msgSendSuper2(&local_a0,"layoutSubviews");
  objcMsg_bounds(param_1);
  dVar8 = (double)_CGRectGetWidth();
  objcMsg_bounds(param_1);
  dVar9 = (double)_CGRectGetHeight();
  uVar2 = objcMsg_loading(param_1);
  if ((uVar2 & 1) == 0) {
    objcMsg_items(param_1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar4 = objcMsg_count();
    _objc_release(uVar3);
    if (lVar4 != 0) {
      dVar14 = dVar8 * 0.5;
      objcMsg_items(param_1);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      uVar2 = objcMsg_count();
      _objc_release(uVar3);
      lVar4 = 0;
      dVar10 = dVar14 + -7.0;
      if (dVar10 <= 0.0) {
        dVar10 = 0.0;
      }
      bVar1 = true;
      do {
        bVar7 = bVar1;
        if ((ulong)(lVar4 << 1) < uVar2) {
          uVar13 = NEON_fmadd((double)lVar4,0x4031800000000000,0x3ff0000000000000);
          objcMsg_leftLabels(param_1);
          auVar15 = _objc_retainAutoreleasedReturnValue();
          objcMsg_objectAtIndexedSubscript_(auVar15._0_8_,auVar15._8_8_,lVar4);
          uVar3 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar15._0_8_);
          objcMsg_rightLabels(param_1);
          auVar15 = _objc_retainAutoreleasedReturnValue();
          objcMsg_objectAtIndexedSubscript_(auVar15._0_8_,auVar15._8_8_,lVar4);
          uVar5 = _objc_retainAutoreleasedReturnValue();
          _objc_release(auVar15._0_8_);
          if ((lVar4 << 1 | 1U) < uVar2) {
            objcMsg_setTextAlignment_(uVar3,extraout_x1,2);
            objcMsg_setTextAlignment_(uVar5,extraout_x1_00,0);
            objcMsg_setFrame_(0,uVar13,dVar10,0x402f000000000000,uVar3);
            uVar6 = uVar5;
            dVar11 = dVar14 + 7.0;
            dVar12 = dVar10;
          }
          else {
            objcMsg_setTextAlignment_(uVar3,extraout_x1,1);
            dVar11 = 0.0;
            uVar6 = uVar3;
            dVar12 = dVar8;
          }
          objcMsg_setFrame_(dVar11,uVar13,dVar12,0x402f000000000000,uVar6);
          _objc_release(uVar5);
          _objc_release(uVar3);
        }
        lVar4 = 1;
        bVar1 = false;
      } while (bVar7);
      objcMsg_centerDivider(param_1);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      uVar2 = objcMsg_isHidden();
      _objc_release(uVar3);
      if ((uVar2 & 1) != 0) {
        return;
      }
      dVar8 = dVar9 + -5.0;
      if (dVar8 <= 8.0) {
        dVar8 = 8.0;
      }
      objcMsg_centerDivider(param_1);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(dVar14 + -0.25,(dVar9 - dVar8) * 0.5,0x3fe0000000000000,dVar8);
      goto LAB_0000a3a0;
    }
  }
  objcMsg_leftLabels(param_1);
  auVar15 = _objc_retainAutoreleasedReturnValue();
  objcMsg_objectAtIndexedSubscript_(auVar15._0_8_,auVar15._8_8_,0);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar15._0_8_);
  objcMsg_setHidden_(uVar3,extraout_x1_01,0);
  objcMsg_setTextAlignment_(uVar3,extraout_x1_02,1);
  objcMsg_setFrame_(0,0x3ff0000000000000,dVar8,0x402f000000000000,uVar3);
  objcMsg_centerDivider(param_1);
  auVar15 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar15._0_8_,auVar15._8_8_,1);
  _objc_release(auVar15._0_8_);
LAB_0000a3a0:
  _objc_release(uVar3);
  return;
}

/* ---- 0xa3d4  -_DIHolidayPillView_di_attributedTextForIndex:_ ---- */
/* Function Stack Size: 0x18 bytes */

ID DIHolidayPillView::__DIHolidayPillView_di_attributedTextForIndex__
             (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  cfstringStruct *pcVar1;
  undefined8 uVar2;
  ulong uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  undefined8 uVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  undefined8 uVar12;
  ulong uVar13;
  long lVar14;
  cfstringStruct *pcVar15;
  ID IVar16;
  undefined8 uVar17;
  undefined8 uVar18;
  undefined auVar19 [16];
  undefined auVar20 [16];
  undefined auVar21 [16];
  undefined auVar22 [16];
  undefined8 local_100;
  undefined8 uStack_f8;
  undefined8 local_f0;
  undefined8 uStack_e8;
  undefined8 local_e0;
  undefined8 uStack_d8;
  undefined8 local_d0;
  undefined8 uStack_c8;
  undefined8 local_c0;
  undefined8 uStack_b8;
  undefined8 local_b0;
  undefined8 uStack_a8;
  undefined8 local_a0;
  undefined8 uStack_98;
  undefined8 local_90;
  undefined8 uStack_88;
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  objcMsg_items();
  uVar2 = _objc_retainAutoreleasedReturnValue();
  uVar3 = objcMsg_count();
  _objc_release(uVar2);
  if (uVar3 <= param_3) {
    uVar2 = 0;
    goto LAB_0000a888;
  }
  objcMsg_systemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
               &_OBJC_CLASS___UIFont);
  uVar4 = _objc_retainAutoreleasedReturnValue();
  uVar2 = *(undefined8 *)PTR__UIFontWeightSemibold_00050220;
  objcMsg_monospacedDigitSystemFontOfSize_weight_(0x4026000000000000,uVar2,&_OBJC_CLASS___UIFont);
  uVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_systemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightRegular_00050218,
               &_OBJC_CLASS___UIFont);
  uVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_systemFontOfSize_weight_(0x4025000000000000,uVar2,&_OBJC_CLASS___UIFont);
  uVar7 = _objc_retainAutoreleasedReturnValue();
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar8 = _objc_retainAutoreleasedReturnValue();
  objcMsg_labelColor(&_OBJC_CLASS___UIColor);
  uVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_items(param_1);
  auVar19 = _objc_retainAutoreleasedReturnValue();
  objcMsg_objectAtIndexedSubscript_(auVar19._0_8_,auVar19._8_8_,param_3);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  _objc_release(auVar19._0_8_);
  uVar2 = _objc_alloc_init(&_OBJC_CLASS___NSMutableAttributedString);
  uVar11 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
  objcMsg_name(uVar10);
  auVar19 = _objc_retainAutoreleasedReturnValue();
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar19._8_8_,&cf___);
  auVar20 = _objc_retainAutoreleasedReturnValue();
  uVar17 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
  uVar18 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
  local_a0 = uVar17;
  uStack_98 = uVar18;
  local_90 = uVar4;
  uStack_88 = uVar8;
  objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar20._8_8_,&local_90,&local_a0,2);
  auVar21 = _objc_retainAutoreleasedReturnValue();
  auVar22 = objcMsg_initWithString_attributes_(uVar11,auVar21._8_8_,auVar20._0_8_,auVar21._0_8_);
  objcMsg_appendAttributedString_(uVar2,auVar22._8_8_,auVar22._0_8_);
  _objc_release(auVar22._0_8_);
  _objc_release(auVar21._0_8_);
  _objc_release(auVar20._0_8_);
  _objc_release(auVar19._0_8_);
  objcMsg_detail(uVar10);
  auVar19 = _objc_retainAutoreleasedReturnValue();
  uVar11 = auVar19._0_8_;
  uVar3 = objcMsg_hasSuffix_(uVar11,auVar19._8_8_,&cf__YT);
  if ((uVar3 & 1) == 0) {
    _objc_release(uVar11);
LAB_0000a7b0:
    uVar11 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
    objcMsg_detail(uVar10);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    pcVar15 = auVar19._0_8_;
    pcVar1 = &cf___;
    if (pcVar15 != (cfstringStruct *)0x0) {
      pcVar1 = pcVar15;
    }
    local_100 = uVar17;
    uStack_f8 = uVar18;
    local_f0 = uVar7;
    uStack_e8 = uVar9;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar19._8_8_,&local_f0,&local_100,2);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    uVar17 = auVar19._0_8_;
    auVar19 = objcMsg_initWithString_attributes_(uVar11,auVar19._8_8_,pcVar1,uVar17);
  }
  else {
    objcMsg_detail(uVar10);
    uVar12 = _objc_retainAutoreleasedReturnValue();
    uVar3 = objcMsg_length();
    uVar13 = objcMsg_length(&cf__YT);
    _objc_release(uVar12);
    _objc_release(uVar11);
    if (uVar3 <= uVar13) goto LAB_0000a7b0;
    objcMsg_detail(uVar10);
    uVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_detail(uVar10);
    uVar12 = _objc_retainAutoreleasedReturnValue();
    lVar14 = objcMsg_length();
    auVar19 = objcMsg_length(&cf__YT);
    objcMsg_substringToIndex_(uVar11,auVar19._8_8_,lVar14 - auVar19._0_8_);
    pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    _objc_release(uVar12);
    _objc_release(uVar11);
    auVar19 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
    local_c0 = uVar17;
    uStack_b8 = uVar18;
    local_b0 = uVar5;
    uStack_a8 = uVar9;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar19._8_8_,&local_b0,&local_c0,2);
    auVar20 = _objc_retainAutoreleasedReturnValue();
    auVar19 = objcMsg_initWithString_attributes_(auVar19._0_8_,auVar20._8_8_,pcVar15,auVar20._0_8_);
    objcMsg_appendAttributedString_(uVar2,auVar19._8_8_,auVar19._0_8_);
    _objc_release(auVar19._0_8_);
    _objc_release(auVar20._0_8_);
    auVar19 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
    local_e0 = uVar17;
    uStack_d8 = uVar18;
    local_d0 = uVar6;
    uStack_c8 = uVar8;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar19._8_8_,&local_d0,&local_e0,2);
    auVar20 = _objc_retainAutoreleasedReturnValue();
    uVar17 = auVar20._0_8_;
    auVar19 = objcMsg_initWithString_attributes_(auVar19._0_8_,auVar20._8_8_,&cf__YT,uVar17);
  }
  objcMsg_appendAttributedString_(uVar2,auVar19._8_8_,auVar19._0_8_);
  _objc_release(auVar19._0_8_);
  _objc_release(uVar17);
  _objc_release(pcVar15);
  _objc_release(uVar10);
  _objc_release(uVar9);
  _objc_release(uVar8);
  _objc_release(uVar7);
  _objc_release(uVar6);
  _objc_release(uVar5);
  _objc_release(uVar4);
LAB_0000a888:
  if (*(long *)PTR____stack_chk_guard_00050260 == local_80) {
    IVar16 = _objc_autoreleaseReturnValue(uVar2);
    return IVar16;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0xa8cc  -_DIHolidayPillView_items_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPillView::__DIHolidayPillView_items_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_items);
}

/* ---- 0xa8dc  -_DIHolidayPillView_setItems:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPillView::__DIHolidayPillView_setItems__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0xa8e8  -_DIHolidayPillView_leftLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPillView::__DIHolidayPillView_leftLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_leftLabels);
}

/* ---- 0xa8f8  -_DIHolidayPillView_setLeftLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPillView::__DIHolidayPillView_setLeftLabels__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_leftLabels,param_3);
  return;
}

/* ---- 0xa90c  -_DIHolidayPillView_rightLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPillView::__DIHolidayPillView_rightLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_rightLabels);
}

/* ---- 0xa91c  -_DIHolidayPillView_setRightLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPillView::__DIHolidayPillView_setRightLabels__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_rightLabels,param_3);
  return;
}

/* ---- 0xa930  -_DIHolidayPillView_centerDivider_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIHolidayPillView::__DIHolidayPillView_centerDivider_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_centerDivider);
}

/* ---- 0xa940  -_DIHolidayPillView_setCenterDivider:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIHolidayPillView::__DIHolidayPillView_setCenterDivider__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_centerDivider,param_3);
  return;
}

/* ---- 0xa954  -_DIHolidayPillView_loading_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIHolidayPillView::__DIHolidayPillView_loading_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_loading);
}

/* ---- 0xa964  -_DIHolidayPillView_setLoading:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIHolidayPillView::__DIHolidayPillView_setLoading__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_loading) = (char)param_3;
  return;
}

/* ---- 0xa974  -_DIHolidayPillView_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIHolidayPillView::__DIHolidayPillView__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + (long)_centerDivider,0);
  _objc_storeStrong(param_1 + (long)_rightLabels,0);
  _objc_storeStrong(param_1 + (long)_leftLabels,0);
  _objc_storeStrong(param_1 + (long)_items,0);
  return;
}
