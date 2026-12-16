//
//  DISystemToolsCardView —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0xa9dc  +_DISystemToolsCardView_preferredHeightForMask:chargingExpanded:btDeviceCount:_ ---- */
/* Function Stack Size: 0x24 bytes */

double DISystemToolsCardView::
       __DISystemToolsCardView_preferredHeightForMask_chargingExpanded_btDeviceCount__
                 (ID param_1,SEL param_2,unsigned_long_long param_3,bool param_4,
                 unsigned_long_long param_5)

{
  ulong uVar1;
  uint uVar2;
  double dVar3;
  double dVar4;
  undefined8 uVar5;
  
  uVar2 = (uint)param_3;
  if ((param_3 & 0xffc) == 0) {
    return 0.0;
  }
  uVar1 = (param_3 >> 5 & 1) + (param_3 >> 6 & 1) + (param_3 >> 7 & 1) + (param_3 >> 8 & 1) +
          (param_3 >> 9 & 1) + (param_3 >> 0xb & 1) + (param_3 >> 10 & 1);
  dVar3 = 6.5;
  if ((uVar2 >> 2 & 1) != 0) {
    dVar4 = 56.5;
    if (param_4 == 0) {
      dVar4 = 39.0;
    }
    dVar3 = dVar4 + 9.0;
    if ((param_3 & 0x18 | uVar1) == 0) {
      dVar3 = dVar4;
    }
  }
  if ((uVar2 >> 3 & 1) != 0) {
    dVar4 = dVar3 + 67.5;
    dVar3 = dVar4 + 9.0;
    if ((param_3 & 0x10 | uVar1) == 0) {
      dVar3 = dVar4;
    }
  }
  dVar4 = dVar3;
  if ((uVar2 >> 4 & 1) != 0) {
    uVar5 = NEON_fmadd((double)(unkuint9)param_5,0x402f000000000000,0x4031000000000000);
    dVar4 = (double)NEON_fmadd((double)(unkuint9)(param_5 - 1),0x4000000000000000,uVar5);
    dVar4 = dVar4 + dVar3;
    if (param_5 == 0) {
      dVar4 = dVar3 + 17.0;
    }
    dVar3 = dVar4 + 9.0;
  }
  if (uVar1 != 0) {
    dVar4 = (double)NEON_fmadd((double)uVar1,0x4031000000000000,(double)(uVar1 - 1) * 2.5);
    dVar4 = dVar4 + dVar3;
  }
  return (double)(long)dVar4;
}

/* ---- 0xab00  -_DISystemToolsCardView_preferredHeight_ ---- */
/* Function Stack Size: 0x10 bytes */

double DISystemToolsCardView::__DISystemToolsCardView_preferredHeight_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  undefined8 uVar2;
  double dVar3;
  undefined auVar4 [16];
  
  uVar1 = objcMsg_toolsMask();
  uVar2 = objcMsg_chargingExpanded(param_1);
  auVar4 = objcMsg_btDeviceCount(param_1);
  dVar3 = (double)objcMsg_preferredHeightForMask_chargingExpanded_btDeviceCount_(&objc::class_t::DISystemToolsCardView,auVar4._8_8_,uVar1,uVar2,
                               auVar4._0_8_);
  return dVar3;
}

/* ---- 0xab58  -_DISystemToolsCardView_initWithFrame:_ ---- */
/* Function Stack Size: 0x30 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_initWithFrame__
             (ID param_1,SEL param_2,CGRect param_3)

{
  ID IVar1;
  undefined8 uVar2;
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
  undefined8 extraout_x1_10;
  undefined8 extraout_x1_11;
  undefined8 extraout_x1_12;
  undefined8 extraout_x1_13;
  undefined8 extraout_x1_14;
  undefined8 extraout_x1_15;
  undefined8 extraout_x1_16;
  undefined8 extraout_x1_17;
  undefined8 extraout_x1_18;
  undefined8 uVar4;
  long lVar5;
  long lVar6;
  undefined8 uVar7;
  long lVar8;
  long lVar9;
  long lVar10;
  long lVar11;
  long lVar12;
  long lVar13;
  long lVar14;
  long lVar15;
  long lVar16;
  long lVar17;
  long lVar18;
  long lVar19;
  long lVar20;
  long lVar21;
  long lVar22;
  long lVar23;
  long lVar24;
  long lVar25;
  long lVar26;
  long lVar27;
  long lVar28;
  long lVar29;
  long lVar30;
  long lVar31;
  long lVar32;
  long lVar33;
  long lVar34;
  long lVar35;
  long lVar36;
  long lVar37;
  long lVar38;
  long lVar39;
  long lVar40;
  long lVar41;
  long lVar42;
  long lVar43;
  undefined8 uVar44;
  long lVar45;
  undefined8 uVar46;
  long lVar47;
  long lVar48;
  long lVar49;
  int iVar50;
  long lVar51;
  long lVar52;
  long lVar53;
  long lVar54;
  undefined8 uVar55;
  undefined8 uVar56;
  undefined8 uVar57;
  undefined8 uVar58;
  undefined8 uVar59;
  undefined auVar60 [16];
  undefined auVar61 [16];
  undefined auVar62 [16];
  undefined8 local_340;
  long lStack_338;
  long *local_330;
  undefined8 uStack_328;
  undefined8 local_320;
  undefined8 uStack_318;
  undefined8 uStack_310;
  undefined8 uStack_308;
  ID local_300;
  class_t *pcStack_2f8;
  undefined *local_2f0;
  undefined8 local_2e8;
  code *local_2e0;
  undefined *puStack_2d8;
  undefined8 local_2d0;
  undefined8 uStack_2c8;
  undefined auStack_2c0 [128];
  undefined8 local_240;
  undefined8 local_238;
  undefined8 local_230;
  undefined8 local_228;
  undefined8 local_220;
  undefined8 local_218;
  undefined8 local_210;
  undefined8 local_208;
  undefined8 local_200;
  undefined8 local_1f8;
  undefined8 local_1f0;
  undefined8 local_1e8;
  undefined8 local_1e0;
  undefined8 local_1d8;
  undefined8 local_1d0;
  undefined8 local_1c8;
  undefined8 local_1c0;
  undefined8 local_1b8;
  undefined8 local_1b0;
  undefined8 local_1a8;
  undefined8 local_1a0;
  undefined8 local_198;
  undefined8 local_190;
  undefined8 local_188;
  undefined8 local_180;
  undefined8 local_178;
  undefined8 local_170;
  undefined8 local_168;
  undefined8 local_160;
  undefined8 local_158;
  undefined8 local_150;
  undefined8 local_148;
  undefined8 local_140;
  undefined8 local_138;
  undefined8 local_130;
  undefined8 local_128;
  undefined8 local_120;
  undefined8 local_118;
  undefined8 local_110;
  undefined8 local_108;
  undefined8 local_100;
  undefined8 local_f8;
  undefined8 local_f0;
  undefined8 local_e8;
  undefined8 local_e0;
  undefined8 local_d8;
  undefined8 uStack_d0;
  undefined8 local_c8;
  undefined8 local_c0;
  undefined8 local_b8;
  undefined8 local_b0;
  undefined8 local_a8;
  long local_a0;
  
  local_a0 = *(long *)PTR____stack_chk_guard_00050260;
  pcStack_2f8 = &objc::class_t::DISystemToolsCardView;
  local_300 = param_1;
  auVar60 = _objc_msgSendSuper2(param_3.field0_0x0,param_3.field0_0x0.field1_0x8,param_3.field1_0x10
                                ,param_3.field1_0x10.field1_0x8,&local_300,"initWithFrame:");
  IVar1 = auVar60._0_8_;
  if (IVar1 != 0) {
    objcMsg_setUserInteractionEnabled_(IVar1,auVar60._8_8_,0);
    objcMsg_clearColor(&_OBJC_CLASS___UIColor);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setBackgroundColor_(IVar1,auVar60._8_8_,auVar60._0_8_);
    _objc_release(auVar60._0_8_);
    objcMsg_setClipsToBounds_(IVar1,extraout_x1,0);
    objcMsg_setHidden_(IVar1,extraout_x1_00,1);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar55 = *(undefined8 *)PTR__CGRectZero_000500f8;
    uVar56 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 8);
    uVar57 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10);
    uVar58 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18);
    uVar2 = objcMsg_initWithFrame_(uVar55,uVar56,uVar57,uVar58);
    lVar40 = (long)_sepTop;
    uVar4 = *(undefined8 *)(IVar1 + lVar40);
    *(undefined8 *)(IVar1 + lVar40) = uVar2;
    _objc_release(uVar4);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar40),extraout_x1_01,0);
    FUN_0000bb70(&cf_bolt_fill);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar8 = (long)_chargingIcon;
    uVar4 = *(undefined8 *)(IVar1 + lVar8);
    *(undefined8 *)(IVar1 + lVar8) = uVar2;
    _objc_release(uVar4);
    FUN_0000bc34(&cf_EQ5u);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar9 = (long)_chargingTitle;
    uVar4 = *(undefined8 *)(IVar1 + lVar9);
    *(undefined8 *)(IVar1 + lVar9) = uVar2;
    _objc_release(uVar4);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar55,uVar56,uVar57,uVar58);
    lVar41 = (long)_chargingMidDivider;
    uVar4 = *(undefined8 *)(IVar1 + lVar41);
    *(undefined8 *)(IVar1 + lVar41) = uVar2;
    _objc_release(uVar4);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar41),extraout_x1_02,0);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar10 = (long)_chargingCellPower;
    uVar4 = *(undefined8 *)(IVar1 + lVar10);
    *(undefined8 *)(IVar1 + lVar10) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar11 = (long)_chargingCellMode;
    uVar4 = *(undefined8 *)(IVar1 + lVar11);
    *(undefined8 *)(IVar1 + lVar11) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar12 = (long)_chargingCellActual;
    uVar4 = *(undefined8 *)(IVar1 + lVar12);
    *(undefined8 *)(IVar1 + lVar12) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar13 = (long)_chargingCellVoltage;
    uVar4 = *(undefined8 *)(IVar1 + lVar13);
    *(undefined8 *)(IVar1 + lVar13) = uVar2;
    _objc_release(uVar4);
    FUN_0000bb70(&cf_battery_100);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar14 = (long)_batteryIcon;
    uVar4 = *(undefined8 *)(IVar1 + lVar14);
    *(undefined8 *)(IVar1 + lVar14) = uVar2;
    _objc_release(uVar4);
    FUN_0000bc34(&cf_5u_l);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar15 = (long)_batteryHeaderTitle;
    uVar4 = *(undefined8 *)(IVar1 + lVar15);
    *(undefined8 *)(IVar1 + lVar15) = uVar2;
    _objc_release(uVar4);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar55,uVar56,uVar57,uVar58);
    lVar42 = (long)_batteryMidDivider;
    uVar4 = *(undefined8 *)(IVar1 + lVar42);
    *(undefined8 *)(IVar1 + lVar42) = uVar2;
    _objc_release(uVar4);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar42),extraout_x1_03,0);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar16 = (long)_batteryCellLevel;
    uVar4 = *(undefined8 *)(IVar1 + lVar16);
    *(undefined8 *)(IVar1 + lVar16) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar17 = (long)_batteryCellHealth;
    uVar4 = *(undefined8 *)(IVar1 + lVar17);
    *(undefined8 *)(IVar1 + lVar17) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar18 = (long)_batteryCellTemp;
    uVar4 = *(undefined8 *)(IVar1 + lVar18);
    *(undefined8 *)(IVar1 + lVar18) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar19 = (long)_batteryCellCycle;
    uVar4 = *(undefined8 *)(IVar1 + lVar19);
    *(undefined8 *)(IVar1 + lVar19) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar20 = (long)_batteryCellCurrent;
    uVar4 = *(undefined8 *)(IVar1 + lVar20);
    *(undefined8 *)(IVar1 + lVar20) = uVar2;
    _objc_release(uVar4);
    FUN_0000bd40();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar21 = (long)_batteryCellRemain;
    uVar4 = *(undefined8 *)(IVar1 + lVar21);
    *(undefined8 *)(IVar1 + lVar21) = uVar2;
    _objc_release(uVar4);
    FUN_0000bb70(&cf_airpodspro);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar48 = (long)_btIcon;
    uVar4 = *(undefined8 *)(IVar1 + lVar48);
    *(undefined8 *)(IVar1 + lVar48) = uVar2;
    _objc_release(uVar4);
    objcMsg_preferredFormat(&_OBJC_CLASS___UIGraphicsImageRendererFormat);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    uVar2 = auVar60._0_8_;
    objcMsg_setOpaque_(uVar2,auVar60._8_8_,0);
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_scale();
    objcMsg_setScale_(uVar2);
    _objc_release(uVar4);
    auVar60 = _objc_alloc(&_OBJC_CLASS___UIGraphicsImageRenderer);
    auVar60 = objcMsg_initWithSize_format_(0x4028000000000000,0x4028000000000000,auVar60._0_8_,auVar60._8_8_,uVar2);
    local_2f0 = PTR___NSConcreteStackBlock_00050238;
    local_2e8 = 0xc0000000;
    local_2e0 = FUN_000163c4;
    puStack_2d8 = &DAT_00050a60;
    uStack_2c8 = 0x3ff4000000000000;
    local_2d0 = 0x4028000000000000;
    objcMsg_imageWithActions_(auVar60._0_8_,auVar60._8_8_,&local_2f0);
    auVar61 = _objc_retainAutoreleasedReturnValue();
    objcMsg_imageWithRenderingMode_(auVar61._0_8_,auVar61._8_8_,2);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar61._0_8_);
    _objc_release(auVar60._0_8_);
    _objc_release(uVar2);
    objcMsg_setImage_(*(undefined8 *)(IVar1 + lVar48),extraout_x1_04,uVar4);
    _objc_release(uVar4);
    FUN_0000bc34(&cf_Yr);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar22 = (long)_btHeaderTitle;
    uVar4 = *(undefined8 *)(IVar1 + lVar22);
    *(undefined8 *)(IVar1 + lVar22) = uVar2;
    _objc_release(uVar4);
    FUN_0000bddc();
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar43 = (long)_btEmptyLabel;
    uVar4 = *(undefined8 *)(IVar1 + lVar43);
    *(undefined8 *)(IVar1 + lVar43) = uVar2;
    _objc_release(uVar4);
    objcMsg_setText_(*(undefined8 *)(IVar1 + lVar43),extraout_x1_05,&cf_eYrY);
    objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTextColor_(*(undefined8 *)(IVar1 + lVar43),auVar60._8_8_,auVar60._0_8_);
    _objc_release(auVar60._0_8_);
    iVar50 = 4;
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_06,4);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    uVar2 = auVar60._0_8_;
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,auVar60._8_8_,4);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    uVar59 = *(undefined8 *)PTR__UIFontWeightRegular_00050218;
    do {
      FUN_0000bc34(&cf___);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      objcMsg_systemFontOfSize_weight_(0x4025000000000000,uVar59,&_OBJC_CLASS___UIFont);
      auVar60 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFont_(uVar3,auVar60._8_8_,auVar60._0_8_);
      _objc_release(auVar60._0_8_);
      objcMsg_setLineBreakMode_(uVar3,extraout_x1_07,4);
      FUN_0000bddc();
      auVar60 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addObject_(uVar2,auVar60._8_8_,uVar3);
      objcMsg_addObject_(uVar4,extraout_x1_08,auVar60._0_8_);
      _objc_release(auVar60._0_8_);
      _objc_release(uVar3);
      iVar50 = iVar50 + -1;
    } while (iVar50 != 0);
    lVar5 = (long)_btDeviceNameLabels;
    _objc_storeStrong((undefined8 *)(IVar1 + lVar5),uVar2);
    lVar6 = (long)_btDevicePctLabels;
    _objc_storeStrong((undefined8 *)(IVar1 + lVar6),uVar4);
    FUN_0000bb70(&cf_cpu);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar23 = (long)_cpuIcon;
    uVar7 = *(undefined8 *)(IVar1 + lVar23);
    *(undefined8 *)(IVar1 + lVar23) = uVar3;
    _objc_release(uVar7);
    FUN_0000bc34(&cf_CPU);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar24 = (long)_cpuTitle;
    uVar7 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar3;
    _objc_release(uVar7);
    FUN_0000bddc();
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar25 = (long)_cpuValue;
    uVar7 = *(undefined8 *)(IVar1 + lVar25);
    *(undefined8 *)(IVar1 + lVar25) = uVar3;
    _objc_release(uVar7);
    FUN_0000bb70(&cf_memorychip);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar26 = (long)_memIcon;
    uVar7 = *(undefined8 *)(IVar1 + lVar26);
    *(undefined8 *)(IVar1 + lVar26) = uVar3;
    _objc_release(uVar7);
    FUN_0000bc34(&cf_QX_);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar27 = (long)_memTitle;
    uVar7 = *(undefined8 *)(IVar1 + lVar27);
    *(undefined8 *)(IVar1 + lVar27) = uVar3;
    _objc_release(uVar7);
    FUN_0000bddc();
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar28 = (long)_memValue;
    uVar7 = *(undefined8 *)(IVar1 + lVar28);
    *(undefined8 *)(IVar1 + lVar28) = uVar3;
    _objc_release(uVar7);
    FUN_0000bb70(&cf_internaldrive);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar29 = (long)_storageIcon;
    uVar7 = *(undefined8 *)(IVar1 + lVar29);
    *(undefined8 *)(IVar1 + lVar29) = uVar3;
    _objc_release(uVar7);
    FUN_0000bc34(&cf_X_P);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar30 = (long)_storageTitle;
    uVar7 = *(undefined8 *)(IVar1 + lVar30);
    *(undefined8 *)(IVar1 + lVar30) = uVar3;
    _objc_release(uVar7);
    FUN_0000bddc();
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar31 = (long)_storageValue;
    uVar7 = *(undefined8 *)(IVar1 + lVar31);
    *(undefined8 *)(IVar1 + lVar31) = uVar3;
    _objc_release(uVar7);
    FUN_0000bb70(&cf_thermometer);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar32 = (long)_thermalIcon;
    uVar7 = *(undefined8 *)(IVar1 + lVar32);
    *(undefined8 *)(IVar1 + lVar32) = uVar3;
    _objc_release(uVar7);
    FUN_0000bc34(&cf__nc);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar33 = (long)_thermalTitle;
    uVar7 = *(undefined8 *)(IVar1 + lVar33);
    *(undefined8 *)(IVar1 + lVar33) = uVar3;
    _objc_release(uVar7);
    FUN_0000bddc();
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar34 = (long)_thermalValue;
    uVar7 = *(undefined8 *)(IVar1 + lVar34);
    *(undefined8 *)(IVar1 + lVar34) = uVar3;
    _objc_release(uVar7);
    FUN_0000bb70(&cf_network);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar35 = (long)_ipIcon;
    uVar7 = *(undefined8 *)(IVar1 + lVar35);
    *(undefined8 *)(IVar1 + lVar35) = uVar3;
    _objc_release(uVar7);
    FUN_0000bc34(&cf_I);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar36 = (long)_ipTitle;
    uVar7 = *(undefined8 *)(IVar1 + lVar36);
    *(undefined8 *)(IVar1 + lVar36) = uVar3;
    _objc_release(uVar7);
    uVar3 = _objc_alloc(&_OBJC_CLASS___NSMutableAttributedString);
    uVar44 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
    local_c0 = uVar44;
    objcMsg_systemFontOfSize_weight_(0x4025000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
                 &_OBJC_CLASS___UIFont);
    uVar7 = _objc_retainAutoreleasedReturnValue();
    uVar46 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
    local_b8 = uVar46;
    local_b0 = uVar7;
    objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    local_a8 = auVar60._0_8_;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar60._8_8_,&local_b0,&local_c0,2);
    auVar61 = _objc_retainAutoreleasedReturnValue();
    uVar3 = objcMsg_initWithString_attributes_(uVar3,auVar61._8_8_,&cf_IP,auVar61._0_8_);
    _objc_release(auVar61._0_8_);
    _objc_release(auVar60._0_8_);
    _objc_release(uVar7);
    uVar7 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
    local_e0 = uVar44;
    objcMsg_systemFontOfSize_weight_(0x4023000000000000,uVar59,&_OBJC_CLASS___UIFont);
    uVar59 = _objc_retainAutoreleasedReturnValue();
    local_d8 = uVar46;
    uStack_d0 = uVar59;
    objcMsg_tertiaryLabelColor(&_OBJC_CLASS___UIColor);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    local_c8 = auVar60._0_8_;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar60._8_8_,&uStack_d0,&local_e0,2);
    auVar61 = _objc_retainAutoreleasedReturnValue();
    auVar62 = objcMsg_initWithString_attributes_(uVar7,auVar61._8_8_,&cf__,auVar61._0_8_);
    objcMsg_appendAttributedString_(uVar3,auVar62._8_8_,auVar62._0_8_);
    _objc_release(auVar62._0_8_);
    _objc_release(auVar61._0_8_);
    _objc_release(auVar60._0_8_);
    _objc_release(uVar59);
    objcMsg_setAttributedText_(*(undefined8 *)(IVar1 + lVar36),extraout_x1_09,uVar3);
    _objc_release(uVar3);
    FUN_0000bddc();
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar37 = (long)_ipValue;
    uVar3 = *(undefined8 *)(IVar1 + lVar37);
    *(undefined8 *)(IVar1 + lVar37) = uVar59;
    _objc_release(uVar3);
    FUN_0000bb70(&cf_figure_walk);
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar38 = (long)_stepsIcon;
    uVar3 = *(undefined8 *)(IVar1 + lVar38);
    *(undefined8 *)(IVar1 + lVar38) = uVar59;
    _objc_release(uVar3);
    FUN_0000bc34(&cf_ekpe);
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar39 = (long)_stepsTitle;
    uVar3 = *(undefined8 *)(IVar1 + lVar39);
    *(undefined8 *)(IVar1 + lVar39) = uVar59;
    _objc_release(uVar3);
    FUN_0000bddc();
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar53 = (long)_stepsValue;
    uVar3 = *(undefined8 *)(IVar1 + lVar53);
    *(undefined8 *)(IVar1 + lVar53) = uVar59;
    _objc_release(uVar3);
    FUN_0000bb70(&cf_clock_arrow_circlepath);
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar54 = (long)_uptimeIcon;
    uVar3 = *(undefined8 *)(IVar1 + lVar54);
    *(undefined8 *)(IVar1 + lVar54) = uVar59;
    _objc_release(uVar3);
    FUN_0000bc34(&cf_L);
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar45 = (long)_uptimeTitle;
    uVar3 = *(undefined8 *)(IVar1 + lVar45);
    *(undefined8 *)(IVar1 + lVar45) = uVar59;
    _objc_release(uVar3);
    FUN_0000bddc();
    uVar59 = _objc_retainAutoreleasedReturnValue();
    lVar47 = (long)_uptimeValue;
    uVar3 = *(undefined8 *)(IVar1 + lVar47);
    *(undefined8 *)(IVar1 + lVar47) = uVar59;
    _objc_release(uVar3);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar59 = objcMsg_initWithFrame_(uVar55,uVar56,uVar57,uVar58);
    lVar49 = (long)_sepAfterCharging;
    uVar3 = *(undefined8 *)(IVar1 + lVar49);
    *(undefined8 *)(IVar1 + lVar49) = uVar59;
    _objc_release(uVar3);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar49),extraout_x1_10,0);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar59 = objcMsg_initWithFrame_(uVar55,uVar56,uVar57,uVar58);
    lVar51 = (long)_sepAfterBattery;
    uVar3 = *(undefined8 *)(IVar1 + lVar51);
    *(undefined8 *)(IVar1 + lVar51) = uVar59;
    _objc_release(uVar3);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar51),extraout_x1_11,0);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar55 = objcMsg_initWithFrame_(uVar55,uVar56,uVar57,uVar58);
    lVar52 = (long)_sepAfterBluetooth;
    uVar56 = *(undefined8 *)(IVar1 + lVar52);
    *(undefined8 *)(IVar1 + lVar52) = uVar55;
    _objc_release(uVar56);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar52),extraout_x1_12,0);
    local_240 = *(undefined8 *)(IVar1 + lVar40);
    local_238 = *(undefined8 *)(IVar1 + lVar8);
    local_230 = *(undefined8 *)(IVar1 + lVar9);
    local_228 = *(undefined8 *)(IVar1 + lVar41);
    local_220 = *(undefined8 *)(IVar1 + lVar10);
    local_218 = *(undefined8 *)(IVar1 + lVar11);
    local_210 = *(undefined8 *)(IVar1 + lVar12);
    local_208 = *(undefined8 *)(IVar1 + lVar13);
    local_200 = *(undefined8 *)(IVar1 + lVar14);
    local_1f8 = *(undefined8 *)(IVar1 + lVar15);
    local_1f0 = *(undefined8 *)(IVar1 + lVar42);
    local_1e8 = *(undefined8 *)(IVar1 + lVar16);
    local_1e0 = *(undefined8 *)(IVar1 + lVar17);
    local_1d8 = *(undefined8 *)(IVar1 + lVar18);
    local_1d0 = *(undefined8 *)(IVar1 + lVar19);
    local_1c8 = *(undefined8 *)(IVar1 + lVar20);
    local_1c0 = *(undefined8 *)(IVar1 + lVar21);
    local_1b8 = *(undefined8 *)(IVar1 + lVar48);
    local_1b0 = *(undefined8 *)(IVar1 + lVar22);
    local_1a8 = *(undefined8 *)(IVar1 + lVar43);
    local_1a0 = *(undefined8 *)(IVar1 + lVar23);
    local_198 = *(undefined8 *)(IVar1 + lVar24);
    local_190 = *(undefined8 *)(IVar1 + lVar25);
    local_188 = *(undefined8 *)(IVar1 + lVar26);
    local_180 = *(undefined8 *)(IVar1 + lVar27);
    local_178 = *(undefined8 *)(IVar1 + lVar28);
    local_170 = *(undefined8 *)(IVar1 + lVar29);
    local_168 = *(undefined8 *)(IVar1 + lVar30);
    local_160 = *(undefined8 *)(IVar1 + lVar31);
    local_158 = *(undefined8 *)(IVar1 + lVar32);
    local_150 = *(undefined8 *)(IVar1 + lVar33);
    local_148 = *(undefined8 *)(IVar1 + lVar34);
    local_140 = *(undefined8 *)(IVar1 + lVar35);
    local_138 = *(undefined8 *)(IVar1 + lVar36);
    local_130 = *(undefined8 *)(IVar1 + lVar37);
    local_128 = *(undefined8 *)(IVar1 + lVar38);
    local_120 = *(undefined8 *)(IVar1 + lVar39);
    local_118 = *(undefined8 *)(IVar1 + lVar53);
    local_110 = *(undefined8 *)(IVar1 + lVar54);
    local_108 = *(undefined8 *)(IVar1 + lVar45);
    local_100 = *(undefined8 *)(IVar1 + lVar47);
    local_f8 = *(undefined8 *)(IVar1 + lVar49);
    local_f0 = *(undefined8 *)(IVar1 + lVar51);
    local_e8 = *(undefined8 *)(IVar1 + lVar52);
    objcMsg_arrayWithObjects_count_(&_OBJC_CLASS___NSArray,extraout_x1_13,&local_240,0x2c);
    auVar60 = _objc_retainAutoreleasedReturnValue();
    objcMsg_arrayWithArray_(&_OBJC_CLASS___NSMutableArray,auVar60._8_8_,auVar60._0_8_);
    uVar55 = _objc_retainAutoreleasedReturnValue();
    _objc_release(auVar60._0_8_);
    objcMsg_addObjectsFromArray_(uVar55,extraout_x1_14,*(undefined8 *)(IVar1 + lVar5));
    objcMsg_addObjectsFromArray_(uVar55,extraout_x1_15,*(undefined8 *)(IVar1 + lVar6));
    uStack_318 = 0;
    local_320 = 0;
    uStack_308 = 0;
    uStack_310 = 0;
    lStack_338 = 0;
    local_340 = 0;
    uStack_328 = 0;
    local_330 = (long *)0x0;
    auVar60 = _objc_retain(uVar55);
    uVar55 = auVar60._0_8_;
    auVar60 = objcMsg_countByEnumeratingWithState_objects_count_(uVar55,auVar60._8_8_,&local_340,auStack_2c0,0x10);
    if (auVar60._0_8_ != 0) {
      lVar8 = *local_330;
      do {
        uVar56 = auVar60._8_8_;
        lVar9 = 0;
        do {
          if (*local_330 != lVar8) {
            _objc_enumerationMutation(uVar55);
            uVar56 = extraout_x1_16;
          }
          objcMsg_addSubview_(IVar1,uVar56,*(undefined8 *)(lStack_338 + lVar9 * 8));
          lVar9 = lVar9 + 1;
          uVar56 = extraout_x1_17;
        } while (auVar60._0_8_ != lVar9);
        auVar60 = objcMsg_countByEnumeratingWithState_objects_count_(uVar55,extraout_x1_17,&local_340,auStack_2c0,0x10);
      } while (auVar60._0_8_ != 0);
    }
    _objc_release(uVar55);
    *(undefined8 *)(IVar1 + (long)_lastBatteryLevel) = 0xffffffffffffffff;
    objcMsg_applyStyleForDark_(IVar1,extraout_x1_18,0);
    _objc_release(uVar55);
    _objc_release(uVar4);
    _objc_release(uVar2);
  }
  if (*(long *)PTR____stack_chk_guard_00050260 == local_a0) {
    return IVar1;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0xbee8  -_DISystemToolsCardView_applyStyleForDark:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_applyStyleForDark__
               (ID param_1,SEL param_2,bool param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  
  if ((param_3 & 1) == 0) {
    uVar2 = 0x3fbeb851eb851eb8;
    uVar1 = 0;
  }
  else {
    uVar2 = 0x3fc47ae147ae147b;
    uVar1 = 0x3ff0000000000000;
  }
  objcMsg_colorWithWhite_alpha_(uVar1,uVar2,&_OBJC_CLASS___UIColor);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_sepTop(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar4._0_8_,auVar4._8_8_,uVar1);
  _objc_release(auVar4._0_8_);
  objcMsg_sepAfterCharging(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar4._0_8_,auVar4._8_8_,uVar1);
  _objc_release(auVar4._0_8_);
  objcMsg_sepAfterBattery(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar4._0_8_,auVar4._8_8_,uVar1);
  _objc_release(auVar4._0_8_);
  objcMsg_sepAfterBluetooth(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar4._0_8_,auVar4._8_8_,uVar1);
  _objc_release(auVar4._0_8_);
  if ((param_3 & 1) == 0) {
    uVar3 = 0x3fb999999999999a;
    uVar2 = 0;
  }
  else {
    uVar3 = 0x3fc1eb851eb851ec;
    uVar2 = 0x3ff0000000000000;
  }
  objcMsg_colorWithWhite_alpha_(uVar2,uVar3,&_OBJC_CLASS___UIColor);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_chargingMidDivider(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar4._0_8_,auVar4._8_8_,uVar2);
  _objc_release(auVar4._0_8_);
  objcMsg_batteryMidDivider(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar4._0_8_,auVar4._8_8_,uVar2);
  _objc_release(auVar4._0_8_);
  _objc_release(uVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0xc068  -_DISystemToolsCardView_applyMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_applyMask__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  bool bVar1;
  bool bVar2;
  bool bVar3;
  bool bVar4;
  bool bVar5;
  uint uVar6;
  long lVar7;
  undefined8 uVar8;
  ulong uVar9;
  undefined8 extraout_x1;
  uint uVar10;
  ulong uVar11;
  undefined auVar12 [16];
  undefined auVar13 [16];
  
  uVar11 = param_3 & 0xffc;
  objcMsg_setToolsMask_(param_1,param_2,uVar11);
  objcMsg_setHidden_(param_1,extraout_x1,uVar11 == 0);
  bVar1 = (param_3 & 4) == 0;
  objcMsg_sepTop(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,uVar11 == 0);
  _objc_release(auVar12._0_8_);
  objcMsg_chargingIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_chargingTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_chargingMidDivider(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_chargingCellPower(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_chargingCellMode(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  uVar10 = (uint)param_3;
  if ((uVar10 >> 2 & 1) == 0) {
    objcMsg_chargingCellActual();
    auVar12 = _objc_retainAutoreleasedReturnValue();
    uVar6 = 1;
    objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,1);
    _objc_release(auVar12._0_8_);
  }
  else {
    uVar6 = objcMsg_chargingExpanded(param_1);
    objcMsg_chargingCellActual(param_1);
    auVar12 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,uVar6 ^ 1);
    _objc_release(auVar12._0_8_);
    uVar6 = objcMsg_chargingExpanded(param_1);
    uVar6 = uVar6 ^ 1;
  }
  bVar1 = (param_3 & 0x10) == 0;
  bVar2 = (param_3 & 8) == 0;
  objcMsg_chargingCellVoltage(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,uVar6);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryHeaderTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryMidDivider(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryCellLevel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryCellHealth(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryCellTemp(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryCellCycle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryCellCurrent(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_batteryCellRemain(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_btIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_btHeaderTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  if ((uVar10 >> 4 & 1) == 0) {
    bVar1 = true;
  }
  else {
    lVar7 = objcMsg_btDeviceCount(param_1);
    bVar1 = lVar7 != 0;
  }
  objcMsg_btEmptyLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_btDeviceNameLabels(param_1);
  uVar8 = _objc_retainAutoreleasedReturnValue();
  lVar7 = objcMsg_count();
  _objc_release(uVar8);
  if (lVar7 != 0) {
    uVar11 = 0;
    do {
      if ((uVar10 >> 4 & 1) == 0) {
        bVar1 = false;
      }
      else {
        uVar9 = objcMsg_btDeviceCount(param_1);
        bVar1 = uVar11 < uVar9;
      }
      objcMsg_btDeviceNameLabels(param_1);
      auVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(auVar12._0_8_,auVar12._8_8_,uVar11);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setHidden_(auVar13._0_8_,auVar13._8_8_,bVar1 ^ 1U);
      _objc_release(auVar13._0_8_);
      _objc_release(auVar12._0_8_);
      objcMsg_btDevicePctLabels(param_1);
      auVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(auVar12._0_8_,auVar12._8_8_,uVar11);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setHidden_(auVar13._0_8_,auVar13._8_8_,bVar1 ^ 1U);
      _objc_release(auVar13._0_8_);
      _objc_release(auVar12._0_8_);
      uVar11 = uVar11 + 1;
      objcMsg_btDeviceNameLabels(param_1);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      uVar9 = objcMsg_count();
      _objc_release(uVar8);
    } while (uVar11 < uVar9);
  }
  bVar1 = (param_3 & 0x200) == 0;
  bVar2 = (param_3 & 0x100) == 0;
  bVar3 = (param_3 & 0x80) == 0;
  bVar4 = (param_3 & 0x40) == 0;
  bVar5 = (param_3 & 0x20) == 0;
  objcMsg_cpuIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar5);
  _objc_release(auVar12._0_8_);
  objcMsg_cpuTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar5);
  _objc_release(auVar12._0_8_);
  objcMsg_cpuValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar5);
  _objc_release(auVar12._0_8_);
  objcMsg_memIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar4);
  _objc_release(auVar12._0_8_);
  objcMsg_memTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar4);
  _objc_release(auVar12._0_8_);
  objcMsg_memValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar4);
  _objc_release(auVar12._0_8_);
  objcMsg_storageIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar3);
  _objc_release(auVar12._0_8_);
  objcMsg_storageTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar3);
  _objc_release(auVar12._0_8_);
  objcMsg_storageValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar3);
  _objc_release(auVar12._0_8_);
  objcMsg_thermalIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_thermalTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_thermalValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_ipIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_ipTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_ipValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  if ((uVar10 >> 9 & 1) == 0) {
    objcMsg_setIpRowRect_(*(undefined8 *)PTR__CGRectZero_000500f8,
                 *(undefined8 *)(PTR__CGRectZero_000500f8 + 8),
                 *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10),
                 *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18),param_1);
  }
  bVar1 = (param_3 & 0x400) == 0;
  bVar2 = (param_3 & 0x800) == 0;
  objcMsg_stepsIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_stepsTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_stepsValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar2);
  _objc_release(auVar12._0_8_);
  objcMsg_uptimeIcon(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_uptimeTitle(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  objcMsg_uptimeValue(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,bVar1);
  _objc_release(auVar12._0_8_);
  bVar1 = (param_3 & 0xff0) != 0;
  uVar6 = (uint)((param_3 & 4) >> 2);
  if (((uint)((param_3 & 4) == 0) | (uint)((param_3 & 8) >> 3)) == 0) {
    uVar6 = (uint)bVar1;
  }
  objcMsg_sepAfterCharging(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,uVar6 ^ 1);
  _objc_release(auVar12._0_8_);
  objcMsg_sepAfterBattery(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,!bVar1 || (param_3 & 8) == 0);
  _objc_release(auVar12._0_8_);
  objcMsg_sepAfterBluetooth(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar12._0_8_,auVar12._8_8_,(uint)((param_3 & 0xfe0) != 0) & uVar10 >> 4 ^ 1);
  _objc_release(auVar12._0_8_);
  objcMsg_setNeedsLayout(param_1);
  return;
}

/* ---- 0xc924  -_DISystemToolsCardView_updateSnapshot:_ ---- */
/* Function Stack Size: 0x18 bytes */

bool DISystemToolsCardView::__DISystemToolsCardView_updateSnapshot__
               (ID param_1,SEL param_2,ID param_3)

{
  undefined *puVar1;
  cfstringStruct *pcVar2;
  uint uVar3;
  uint uVar4;
  int iVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  ulong uVar9;
  undefined *puVar10;
  ulong uVar11;
  long lVar12;
  ulong uVar13;
  undefined8 uVar14;
  cfstringStruct *pcVar15;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  bool bVar16;
  undefined auVar17 [16];
  undefined auVar18 [16];
  
  lVar6 = _objc_retain(param_3);
  if (lVar6 != 0) {
    uVar3 = objcMsg_toolsMask(param_1);
    if ((uVar3 >> 2 & 1) == 0) {
      uVar3 = 0;
    }
    else {
      uVar7 = objcMsg_isExternalConnected(lVar6);
      uVar3 = objcMsg_chargingExpanded(param_1);
      uVar4 = (uint)uVar7;
      uVar3 = uVar4 ^ uVar3;
      if (uVar3 == 1) {
        objcMsg_setChargingExpanded_(param_1,extraout_x1,uVar7);
        objcMsg_chargingCellActual(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar17._0_8_,auVar17._8_8_,uVar4 ^ 1);
        _objc_release(auVar17._0_8_);
        objcMsg_chargingCellVoltage(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar17._0_8_,auVar17._8_8_,uVar4 ^ 1);
        _objc_release(auVar17._0_8_);
      }
      objcMsg_chargingText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf__gEQ5u;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      FUN_0000d590(&cf_Rs,pcVar2);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      objcMsg_chargingCellPower(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar7);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar7);
      _objc_release(pcVar15);
      objcMsg_chargingModeText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf_e;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      FUN_0000d590(&cf_e_,pcVar2);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      objcMsg_chargingCellMode(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar7);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar7);
      _objc_release(pcVar15);
      if (uVar4 != 0) {
        objcMsg_chargingActualWattsText(lVar6);
        pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
        pcVar2 = &cf___;
        if (pcVar15 != (cfstringStruct *)0x0) {
          pcVar2 = pcVar15;
        }
        FUN_0000d590(&cf__Km,pcVar2);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        objcMsg_chargingCellActual(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar7);
        _objc_release(auVar17._0_8_);
        _objc_release(uVar7);
        _objc_release(pcVar15);
        objcMsg_chargingVoltageText(lVar6);
        pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
        pcVar2 = &cf___;
        if (pcVar15 != (cfstringStruct *)0x0) {
          pcVar2 = pcVar15;
        }
        FUN_0000d590(&cf_5uS,pcVar2);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        objcMsg_chargingCellVoltage(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar7);
        _objc_release(auVar17._0_8_);
        _objc_release(uVar7);
        _objc_release(pcVar15);
      }
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 3 & 1) != 0) {
      objcMsg_batteryLevelText(lVar6);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      FUN_0000d590(&cf_5u,uVar7);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCellLevel(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar8);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar8);
      _objc_release(uVar7);
      objcMsg_batteryHealthText(lVar6);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      FUN_0000d590(&cf_eP_,uVar7);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCellHealth(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar8);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar8);
      _objc_release(uVar7);
      objcMsg_batteryTempText(lVar6);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      FUN_0000d590(&cf__n_,uVar7);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCellTemp(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar8);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar8);
      _objc_release(uVar7);
      objcMsg_batteryCycleText(lVar6);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      FUN_0000d590(&cf__s,uVar7);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCellCycle(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar8);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar8);
      _objc_release(uVar7);
      objcMsg_batteryCurrentText(lVar6);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      FUN_0000d590(&cf_5uAm,uVar7);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCellCurrent(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar8);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar8);
      _objc_release(uVar7);
      objcMsg_batteryRemainText(lVar6);
      uVar7 = _objc_retainAutoreleasedReturnValue();
      FUN_0000d590(&cf__,uVar7);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_batteryCellRemain(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setAttributedText_(auVar17._0_8_,auVar17._8_8_,uVar8);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar8);
      _objc_release(uVar7);
      uVar9 = objcMsg_batteryLevelPercent(lVar6);
      auVar17 = objcMsg_lastBatteryLevel(param_1);
      if (uVar9 != auVar17._0_8_) {
        objcMsg_setLastBatteryLevel_(param_1,auVar17._8_8_,uVar9);
        pcVar2 = &cf_battery_75;
        if (0x55 < uVar9) {
          pcVar2 = &cf_battery_100;
        }
        pcVar15 = &cf_battery_50;
        if (0x41 < uVar9) {
          pcVar15 = pcVar2;
        }
        pcVar2 = &cf_battery_25;
        if (0x23 < uVar9) {
          pcVar2 = pcVar15;
        }
        pcVar15 = &cf_battery_0;
        if (0xf < (long)uVar9) {
          pcVar15 = pcVar2;
        }
        FUN_0000d800(pcVar15);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        objcMsg_batteryIcon(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setImage_(auVar17._0_8_,auVar17._8_8_,uVar7);
        _objc_release(auVar17._0_8_);
        _objc_release(uVar7);
        objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        objcMsg_batteryIcon(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTintColor_(auVar17._0_8_,auVar17._8_8_,uVar7);
        _objc_release(auVar17._0_8_);
        _objc_release(uVar7);
      }
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 4 & 1) != 0) {
      objcMsg_bluetoothDevices(lVar6);
      puVar10 = (undefined *)_objc_retainAutoreleasedReturnValue();
      puVar1 = PTR____NSArray0__struct_00050248;
      if (puVar10 != (undefined *)0x0) {
        puVar1 = puVar10;
      }
      uVar7 = _objc_retain(puVar1);
      _objc_release(puVar10);
      uVar9 = objcMsg_count(uVar7);
      objcMsg_btDeviceNameLabels(param_1);
      uVar8 = _objc_retainAutoreleasedReturnValue();
      uVar11 = objcMsg_count();
      _objc_release(uVar8);
      if (uVar11 <= uVar9) {
        uVar9 = uVar11;
      }
      auVar17 = objcMsg_btDeviceCount(param_1);
      uVar8 = auVar17._8_8_;
      if (uVar9 != auVar17._0_8_) {
        objcMsg_setBtDeviceCount_(param_1,uVar8,uVar9);
        objcMsg_btEmptyLabel(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar17._0_8_,auVar17._8_8_,uVar9 != 0);
        _objc_release(auVar17._0_8_);
        objcMsg_btDeviceNameLabels(param_1);
        uVar8 = _objc_retainAutoreleasedReturnValue();
        lVar12 = objcMsg_count();
        _objc_release(uVar8);
        if (lVar12 != 0) {
          uVar11 = 0;
          do {
            objcMsg_btDeviceNameLabels(param_1);
            auVar17 = _objc_retainAutoreleasedReturnValue();
            objcMsg_objectAtIndexedSubscript_(auVar17._0_8_,auVar17._8_8_,uVar11);
            auVar18 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,uVar9 <= uVar11);
            _objc_release(auVar18._0_8_);
            _objc_release(auVar17._0_8_);
            objcMsg_btDevicePctLabels(param_1);
            auVar17 = _objc_retainAutoreleasedReturnValue();
            objcMsg_objectAtIndexedSubscript_(auVar17._0_8_,auVar17._8_8_,uVar11);
            auVar18 = _objc_retainAutoreleasedReturnValue();
            objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,uVar9 <= uVar11);
            _objc_release(auVar18._0_8_);
            _objc_release(auVar17._0_8_);
            uVar11 = uVar11 + 1;
            objcMsg_btDeviceNameLabels(param_1);
            uVar8 = _objc_retainAutoreleasedReturnValue();
            uVar13 = objcMsg_count();
            _objc_release(uVar8);
          } while (uVar11 < uVar13);
        }
        objcMsg_setNeedsLayout(param_1);
        uVar3 = 1;
        uVar8 = extraout_x1_00;
      }
      if (uVar9 != 0) {
        uVar11 = 0;
        do {
          objcMsg_objectAtIndexedSubscript_(uVar7,uVar8,uVar11);
          uVar8 = _objc_retainAutoreleasedReturnValue();
          objcMsg_name();
          uVar14 = _objc_retainAutoreleasedReturnValue();
          objcMsg_btDeviceNameLabels(param_1);
          auVar17 = _objc_retainAutoreleasedReturnValue();
          objcMsg_objectAtIndexedSubscript_(auVar17._0_8_,auVar17._8_8_,uVar11);
          auVar18 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setText_(auVar18._0_8_,auVar18._8_8_,uVar14);
          _objc_release(auVar18._0_8_);
          _objc_release(auVar17._0_8_);
          _objc_release(uVar14);
          objcMsg_percentText(uVar8);
          uVar14 = _objc_retainAutoreleasedReturnValue();
          objcMsg_btDevicePctLabels(param_1);
          auVar17 = _objc_retainAutoreleasedReturnValue();
          objcMsg_objectAtIndexedSubscript_(auVar17._0_8_,auVar17._8_8_,uVar11);
          auVar18 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setText_(auVar18._0_8_,auVar18._8_8_,uVar14);
          _objc_release(auVar18._0_8_);
          _objc_release(auVar17._0_8_);
          _objc_release(uVar14);
          _objc_release(uVar8);
          uVar11 = uVar11 + 1;
          uVar8 = extraout_x1_01;
        } while (uVar9 != uVar11);
      }
      _objc_release(uVar7);
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 5 & 1) != 0) {
      objcMsg_cpuText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf___;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      objcMsg_cpuValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
      _objc_release(auVar17._0_8_);
      _objc_release(pcVar15);
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 6 & 1) != 0) {
      objcMsg_memoryText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf___;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      objcMsg_memValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
      _objc_release(auVar17._0_8_);
      _objc_release(pcVar15);
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 7 & 1) != 0) {
      objcMsg_storageText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf___;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      objcMsg_storageValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
      _objc_release(auVar17._0_8_);
      _objc_release(pcVar15);
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 8 & 1) != 0) {
      objcMsg_thermalText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf_ck8_;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      objcMsg_thermalValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
      _objc_release(auVar17._0_8_);
      _objc_release(pcVar15);
      lVar12 = objcMsg_thermalLevel(lVar6);
      if (lVar12 < 3) {
        lVar12 = objcMsg_thermalLevel(lVar6);
        if (lVar12 == 2) {
          objcMsg_systemOrangeColor();
          uVar7 = _objc_retainAutoreleasedReturnValue();
        }
        else {
          objcMsg_labelColor(&_OBJC_CLASS___UIColor);
          uVar7 = _objc_retainAutoreleasedReturnValue();
        }
      }
      else {
        objcMsg_systemRedColor(&_OBJC_CLASS___UIColor);
        uVar7 = _objc_retainAutoreleasedReturnValue();
      }
      objcMsg_thermalValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setTextColor_(auVar17._0_8_,auVar17._8_8_,uVar7);
      _objc_release(auVar17._0_8_);
      _objc_release(uVar7);
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 9 & 1) != 0) {
      objcMsg_networkIPText(lVar6);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setCurrentIPAddress_(param_1,auVar17._8_8_,auVar17._0_8_);
      _objc_release(auVar17._0_8_);
      auVar17 = objcMsg_hasValidNetworkIP(lVar6);
      objcMsg_setHasValidIP_(param_1,auVar17._8_8_,auVar17._0_8_);
      uVar9 = objcMsg_showingIPCopied(param_1);
      if ((uVar9 & 1) == 0) {
        objcMsg_networkIPText(lVar6);
        pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
        pcVar2 = &cf__gc;
        if (pcVar15 != (cfstringStruct *)0x0) {
          pcVar2 = pcVar15;
        }
        objcMsg_ipValue(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
        _objc_release(auVar17._0_8_);
        _objc_release(pcVar15);
        iVar5 = objcMsg_hasValidNetworkIP(lVar6);
        if (iVar5 == 0) {
          objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
          uVar7 = _objc_retainAutoreleasedReturnValue();
        }
        else {
          objcMsg_labelColor();
          uVar7 = _objc_retainAutoreleasedReturnValue();
        }
        objcMsg_ipValue(param_1);
        auVar17 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTextColor_(auVar17._0_8_,auVar17._8_8_,uVar7);
        _objc_release(auVar17._0_8_);
        _objc_release(uVar7);
      }
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 0xb & 1) != 0) {
      objcMsg_stepsText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf__;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      objcMsg_stepsValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
      _objc_release(auVar17._0_8_);
      _objc_release(pcVar15);
    }
    uVar4 = objcMsg_toolsMask(param_1);
    if ((uVar4 >> 10 & 1) != 0) {
      objcMsg_uptimeText(lVar6);
      pcVar15 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
      pcVar2 = &cf___;
      if (pcVar15 != (cfstringStruct *)0x0) {
        pcVar2 = pcVar15;
      }
      objcMsg_uptimeValue(param_1);
      auVar17 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar17._0_8_,auVar17._8_8_,pcVar2);
      _objc_release(auVar17._0_8_);
      _objc_release(pcVar15);
    }
    if (uVar3 != 0) {
      objcMsg_setNeedsLayout(param_1);
      bVar16 = 1;
      goto LAB_0000d568;
    }
  }
  bVar16 = 0;
LAB_0000d568:
  _objc_release(lVar6);
  return bVar16;
}

/* ---- 0xd884  -_DISystemToolsCardView_handleTapAtLocalPoint:_ ---- */
/* Function Stack Size: 0x20 bytes */

bool DISystemToolsCardView::__DISystemToolsCardView_handleTapAtLocalPoint__
               (ID param_1,SEL param_2,CGPoint param_3)

{
  long lVar1;
  uint uVar2;
  int iVar3;
  undefined8 uVar4;
  long lVar5;
  ulong uVar6;
  undefined8 uVar7;
  dispatch_time_t dVar8;
  undefined8 extraout_x1;
  undefined auVar9 [16];
  undefined *local_88;
  undefined8 local_80;
  code *local_78;
  undefined *puStack_70;
  undefined auStack_68 [8];
  long local_60;
  undefined auStack_58 [8];
  
  uVar2 = objcMsg_toolsMask();
  if (((uVar2 >> 9 & 1) != 0) && (iVar3 = objcMsg_hasValidIP(param_1), iVar3 != 0)) {
    objcMsg_currentIPAddress(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    lVar5 = objcMsg_length();
    _objc_release(uVar4);
    if (lVar5 == 0) goto LAB_0000daf8;
    objcMsg_ipRowRect(param_1);
    uVar6 = _CGRectIsEmpty();
    if ((uVar6 & 1) == 0) {
      objcMsg_ipRowRect(param_1);
      _CGRectInset();
      iVar3 = _CGRectContainsPoint();
      if (iVar3 != 0) {
        objcMsg_currentIPAddress(param_1);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        objcMsg_generalPasteboard(&_OBJC_CLASS___UIPasteboard);
        auVar9 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setString_(auVar9._0_8_,auVar9._8_8_,uVar4);
        _objc_release(auVar9._0_8_);
        _objc_release(uVar4);
        objcMsg_currentIPAddress(param_1);
        auVar9 = _objc_retainAutoreleasedReturnValue();
        objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar9._8_8_,&cf_Y6R_g_gI);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        _DIWeatherLog();
        _objc_release(uVar4);
        _objc_release(auVar9._0_8_);
        auVar9 = _objc_alloc(&_OBJC_CLASS___UIImpactFeedbackGenerator);
        uVar4 = objcMsg_initWithStyle_(auVar9._0_8_,auVar9._8_8_,0);
        objcMsg_impactOccurred();
        auVar9 = objcMsg_ipCopyGeneration(param_1);
        lVar1 = auVar9._0_8_ + 1;
        objcMsg_setIpCopyGeneration_(param_1,auVar9._8_8_,lVar1);
        lVar5 = 1;
        objcMsg_setShowingIPCopied_(param_1,extraout_x1,1);
        objcMsg_ipValue(param_1);
        auVar9 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setText_(auVar9._0_8_,auVar9._8_8_,&cf__Y6R);
        _objc_release(auVar9._0_8_);
        objcMsg_systemGreenColor(&_OBJC_CLASS___UIColor);
        uVar7 = _objc_retainAutoreleasedReturnValue();
        objcMsg_ipValue(param_1);
        auVar9 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTextColor_(auVar9._0_8_,auVar9._8_8_,uVar7);
        _objc_release(auVar9._0_8_);
        _objc_release(uVar7);
        _objc_initWeak(auStack_58,param_1);
        dVar8 = _dispatch_time(0,1200000000);
        local_88 = PTR___NSConcreteStackBlock_00050238;
        local_80 = 0xc2000000;
        local_78 = FUN_0000db18;
        puStack_70 = &DAT_00050950;
        _objc_copyWeak(auStack_68,auStack_58);
        local_60 = lVar1;
        _dispatch_after(dVar8,PTR___dispatch_main_q_00050270,&local_88);
        _objc_destroyWeak(auStack_68);
        _objc_destroyWeak(auStack_58);
        _objc_release(uVar4);
        goto LAB_0000daf8;
      }
    }
  }
  lVar5 = 0;
LAB_0000daf8:
  return (bool)lVar5;
}

/* ---- 0xdc38  -_DISystemToolsCardView_di_layoutRowAtY:width:icon:title:value:_ ---- */
/* Function Stack Size: 0x38 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_di_layoutRowAtY_width_icon_title_value__
               (ID param_1,SEL param_2,double param_3,double param_4,ID param_5,ID param_6,
               ID param_7)

{
  undefined8 uVar1;
  undefined8 uVar2;
  double dVar3;
  double dVar4;
  
  uVar1 = _objc_retain(param_7);
  uVar2 = _objc_retain(param_6);
  objcMsg_setFrame_(0,param_3 + 2.75,0x4027000000000000,0x4027000000000000,param_5);
  dVar3 = (double)objcMsg_sizeThatFits_(param_4 * 0.65,0x4031000000000000,uVar2);
  dVar3 = (double)(long)dVar3;
  if (dVar3 <= 28.0) {
    dVar3 = 28.0;
  }
  objcMsg_setFrame_(0x402f000000000000,param_3,dVar3,0x4031000000000000,uVar2);
  _objc_release(uVar2);
  dVar3 = dVar3 + 15.5 + 4.0;
  dVar4 = param_4 - dVar3;
  if (dVar4 <= 0.0) {
    dVar4 = 0.0;
  }
  objcMsg_setFrame_(dVar3,param_3,dVar4,0x4031000000000000,uVar1);
  _objc_release(uVar1);
  return;
}

/* ---- 0xdd2c  -_DISystemToolsCardView_layoutSubviews_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_layoutSubviews_(ID param_1,SEL param_2)

{
  undefined *puVar1;
  bool bVar2;
  uint uVar3;
  uint uVar4;
  uint uVar5;
  uint uVar6;
  uint uVar7;
  uint uVar8;
  uint uVar9;
  uint uVar10;
  int iVar11;
  long lVar12;
  undefined8 uVar13;
  ulong uVar14;
  ulong uVar15;
  undefined8 uVar16;
  uint uVar17;
  double dVar18;
  double dVar19;
  double dVar20;
  double dVar21;
  double dVar22;
  double dVar23;
  undefined8 uVar24;
  undefined8 uVar25;
  double dVar26;
  double dVar27;
  double dVar28;
  undefined8 uVar29;
  double dVar30;
  undefined8 uVar31;
  undefined auVar32 [16];
  ID local_b8;
  class_t *pcStack_b0;
  
  pcStack_b0 = &objc::class_t::DISystemToolsCardView;
  local_b8 = param_1;
  _objc_msgSendSuper2(&local_b8,"layoutSubviews");
  objcMsg_bounds(param_1);
  dVar18 = (double)_CGRectGetWidth();
  if (dVar18 <= 0.0) {
    return;
  }
  lVar12 = objcMsg_toolsMask(param_1);
  if (lVar12 == 0) {
    return;
  }
  objcMsg_sepTop(param_1);
  uVar13 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0,0,dVar18,0x3fe0000000000000);
  _objc_release(uVar13);
  dVar27 = dVar18 * 0.5;
  dVar19 = dVar27 + -7.0;
  if (dVar19 <= 0.0) {
    dVar19 = 0.0;
  }
  dVar20 = dVar27 + 7.0;
  dVar21 = dVar18 - dVar20;
  if (dVar21 <= 0.0) {
    dVar21 = 0.0;
  }
  uVar3 = objcMsg_toolsMask(param_1);
  uVar14 = objcMsg_toolsMask(param_1);
  uVar15 = objcMsg_toolsMask(param_1);
  uVar4 = objcMsg_toolsMask(param_1);
  uVar5 = objcMsg_toolsMask(param_1);
  bVar2 = (uVar4 & 0x20) == 0;
  uVar6 = objcMsg_toolsMask(param_1);
  uVar7 = objcMsg_toolsMask(param_1);
  uVar8 = objcMsg_toolsMask(param_1);
  uVar9 = objcMsg_toolsMask(param_1);
  uVar10 = objcMsg_toolsMask(param_1);
  puVar1 = PTR__CGRectZero_000500f8;
  dVar23 = 6.5;
  uVar17 = (uint)((uVar4 & 0x20 | uVar5 & 0x40 | uVar6 & 0x80 | uVar7 & 0x100 |
                  uVar8 & 0x200 | uVar9 & 0x800 | uVar10 & 0x400) != 0);
  if ((uVar3 >> 2 & 1) != 0) {
    objcMsg_chargingIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,0x4020800000000000,0x4027000000000000,0x4027000000000000);
    _objc_release(uVar13);
    objcMsg_chargingTitle(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0x402f000000000000,0x401a000000000000,dVar18 + -11.5 + -4.0,0x402e000000000000);
    _objc_release(uVar13);
    objcMsg_chargingCellPower(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,0x4037800000000000,dVar19,0x402f000000000000);
    _objc_release(uVar13);
    objcMsg_chargingCellMode(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar20,0x4037800000000000,dVar21,0x402f000000000000);
    _objc_release(uVar13);
    iVar11 = objcMsg_chargingExpanded(param_1);
    if (iVar11 == 0) {
      uVar16 = *(undefined8 *)puVar1;
      uVar29 = *(undefined8 *)(puVar1 + 8);
      uVar31 = *(undefined8 *)(puVar1 + 0x10);
      uVar25 = *(undefined8 *)(puVar1 + 0x18);
      objcMsg_chargingCellActual(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar16,uVar29,uVar31,uVar25);
      _objc_release(uVar13);
      objcMsg_chargingCellVoltage(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      uVar24 = 0x4027000000000000;
      objcMsg_setFrame_(uVar16,uVar29,uVar31,uVar25);
      dVar23 = 39.0;
    }
    else {
      objcMsg_chargingCellActual(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0,0x4044800000000000,dVar19,0x402f000000000000);
      _objc_release(uVar13);
      objcMsg_chargingCellVoltage(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(dVar20,0x4044800000000000,dVar21,0x402f000000000000);
      uVar24 = 0x403d000000000000;
      dVar23 = 56.5;
    }
    _objc_release(uVar13);
    objcMsg_chargingMidDivider(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar27 + -0.25,0x4039800000000000,0x3fe0000000000000,uVar24);
    _objc_release(uVar13);
    uVar3 = uVar17;
    if ((uVar14 & 8 | uVar15 & 0x10) != 0) {
      uVar3 = 1;
    }
    if (uVar3 != 1) goto LAB_0000e640;
    objcMsg_sepAfterCharging(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,dVar23 + 4.25,dVar18,0x3fe0000000000000);
    _objc_release(uVar13);
    dVar23 = dVar23 + 9.0;
  }
  if (((uint)uVar14 >> 3 & 1) != 0) {
    objcMsg_batteryIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,dVar23 + 1.75,0x4027000000000000,0x4027000000000000);
    _objc_release(uVar13);
    objcMsg_batteryHeaderTitle(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0x402f000000000000,dVar23,dVar18 + -11.5 + -4.0,0x402e000000000000);
    _objc_release(uVar13);
    dVar26 = dVar23 + 15.0 + 2.0;
    dVar30 = dVar26 + 15.5 + 2.0;
    dVar28 = dVar30 + 15.5 + 2.0;
    dVar22 = ((dVar28 + 15.5) - dVar26) + -4.0;
    if (dVar22 <= 8.0) {
      dVar22 = 8.0;
    }
    objcMsg_batteryMidDivider(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar27 + -0.25,dVar26 + 2.0,0x3fe0000000000000,dVar22);
    _objc_release(uVar13);
    objcMsg_batteryCellLevel(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,dVar26,dVar19,0x402f000000000000);
    _objc_release(uVar13);
    objcMsg_batteryCellHealth(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar20,dVar26,dVar21,0x402f000000000000);
    _objc_release(uVar13);
    objcMsg_batteryCellTemp(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,dVar30,dVar19,0x402f000000000000);
    _objc_release(uVar13);
    objcMsg_batteryCellCycle(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar20,dVar30,dVar21,0x402f000000000000);
    _objc_release(uVar13);
    objcMsg_batteryCellCurrent(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,dVar28,dVar19,0x402f000000000000);
    _objc_release(uVar13);
    objcMsg_batteryCellRemain(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(dVar20,dVar28,dVar21,0x402f000000000000);
    _objc_release(uVar13);
    dVar23 = dVar23 + 67.5;
    if (((uint)(uVar15 >> 4) & 1 | uVar17) != 1) goto LAB_0000e640;
    objcMsg_sepAfterBattery(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,dVar23 + 4.25,dVar18,0x3fe0000000000000);
    _objc_release(uVar13);
    dVar23 = dVar23 + 9.0;
  }
  if (((uint)uVar15 >> 4 & 1) != 0) {
    lVar12 = objcMsg_btDeviceCount(param_1);
    if (lVar12 == 0) {
      objcMsg_btIcon(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_btHeaderTitle(param_1);
      uVar16 = _objc_retainAutoreleasedReturnValue();
      objcMsg_btEmptyLabel(param_1);
      auVar32 = _objc_retainAutoreleasedReturnValue();
      objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
      _objc_release(auVar32._0_8_);
      _objc_release(uVar16);
      _objc_release(uVar13);
      dVar19 = 17.0;
    }
    else {
      objcMsg_btIcon(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0,dVar23 + 1.75,0x4027000000000000,0x4027000000000000);
      _objc_release(uVar13);
      objcMsg_btHeaderTitle(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0x402f000000000000,dVar23,dVar18 + -11.5 + -4.0,0x402e000000000000);
      _objc_release(uVar13);
      lVar12 = objcMsg_btDeviceCount(param_1);
      if (lVar12 != 0) {
        uVar14 = 0;
        do {
          uVar16 = NEON_fmadd((double)(unkuint9)uVar14,0x4031800000000000,dVar23 + 15.0 + 2.0);
          objcMsg_btDeviceNameLabels(param_1);
          auVar32 = _objc_retainAutoreleasedReturnValue();
          objcMsg_objectAtIndexedSubscript_(auVar32._0_8_,auVar32._8_8_,uVar14);
          uVar13 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setFrame_(0,uVar16,dVar18 + -36.0 + -6.0,0x402f000000000000);
          _objc_release(uVar13);
          _objc_release(auVar32._0_8_);
          objcMsg_btDevicePctLabels(param_1);
          auVar32 = _objc_retainAutoreleasedReturnValue();
          objcMsg_objectAtIndexedSubscript_(auVar32._0_8_,auVar32._8_8_,uVar14);
          uVar13 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setFrame_(dVar18 + -36.0,uVar16,0x4042000000000000,0x402f000000000000);
          _objc_release(uVar13);
          _objc_release(auVar32._0_8_);
          uVar14 = uVar14 + 1;
          uVar15 = objcMsg_btDeviceCount(param_1);
        } while (uVar14 < uVar15);
      }
      uVar14 = objcMsg_btDeviceCount(param_1);
      uVar13 = NEON_fmadd((double)(unkuint9)uVar14,0x402f000000000000,0x4031000000000000);
      lVar12 = objcMsg_btDeviceCount(param_1);
      dVar19 = (double)NEON_fmadd((double)(unkuint9)(lVar12 - 1),0x4000000000000000,uVar13);
    }
    dVar23 = dVar23 + dVar19;
    if (uVar17 != 0) {
      objcMsg_sepAfterBluetooth(param_1);
      uVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0,dVar23 + 4.25,dVar18,0x3fe0000000000000);
      _objc_release(uVar13);
      dVar23 = dVar23 + 9.0;
    }
  }
LAB_0000e640:
  objcMsg_setIpRowRect_(*(undefined8 *)puVar1,*(undefined8 *)(puVar1 + 8),*(undefined8 *)(puVar1 + 0x10),
               *(undefined8 *)(puVar1 + 0x18),param_1);
  if ((uVar4 >> 5 & 1) != 0) {
    objcMsg_cpuIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_cpuTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_cpuValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
    dVar23 = dVar23 + 17.0;
  }
  if ((uVar5 >> 6 & 1) != 0) {
    if ((uVar4 & 0x20) != 0) {
      dVar23 = dVar23 + 2.5;
    }
    objcMsg_memIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_memTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_memValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
    bVar2 = false;
    dVar23 = dVar23 + 17.0;
  }
  if ((uVar6 >> 7 & 1) != 0) {
    if (!bVar2) {
      dVar23 = dVar23 + 2.5;
    }
    objcMsg_storageIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_storageTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_storageValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
    bVar2 = false;
    dVar23 = dVar23 + 17.0;
  }
  if ((uVar7 >> 8 & 1) != 0) {
    if (!bVar2) {
      dVar23 = dVar23 + 2.5;
    }
    objcMsg_thermalIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_thermalTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_thermalValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
    bVar2 = false;
    dVar23 = dVar23 + 17.0;
  }
  if ((uVar8 >> 9 & 1) != 0) {
    if (!bVar2) {
      dVar23 = dVar23 + 2.5;
    }
    objcMsg_ipIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_ipTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_ipValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
    objcMsg_setIpRowRect_(0,dVar23,dVar18,0x4031000000000000,param_1);
    bVar2 = false;
    dVar23 = dVar23 + 17.0;
  }
  if ((uVar9 >> 0xb & 1) != 0) {
    if (!bVar2) {
      dVar23 = dVar23 + 2.5;
    }
    objcMsg_stepsIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stepsTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_stepsValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
    bVar2 = false;
    dVar23 = dVar23 + 17.0;
  }
  if ((uVar10 >> 10 & 1) != 0) {
    if (!bVar2) {
      dVar23 = dVar23 + 2.5;
    }
    objcMsg_uptimeIcon(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    objcMsg_uptimeTitle(param_1);
    uVar16 = _objc_retainAutoreleasedReturnValue();
    objcMsg_uptimeValue(param_1);
    auVar32 = _objc_retainAutoreleasedReturnValue();
    objcMsg_di_layoutRowAtY_width_icon_title_value_(dVar23,dVar18,param_1,auVar32._8_8_,uVar13,uVar16,auVar32._0_8_);
    _objc_release(auVar32._0_8_);
    _objc_release(uVar16);
    _objc_release(uVar13);
  }
  return;
}

/* ---- 0xea80  -_DISystemToolsCardView_toolsMask_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DISystemToolsCardView::__DISystemToolsCardView_toolsMask_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + (long)_toolsMask);
}

/* ---- 0xea90  -_DISystemToolsCardView_setToolsMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setToolsMask__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + (long)_toolsMask) = param_3;
  return;
}

/* ---- 0xeaa0  -_DISystemToolsCardView_sepTop_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_sepTop_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_sepTop);
}

/* ---- 0xeab0  -_DISystemToolsCardView_setSepTop:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setSepTop__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_sepTop,param_3);
  return;
}

/* ---- 0xeac4  -_DISystemToolsCardView_chargingIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingIcon);
}

/* ---- 0xead4  -_DISystemToolsCardView_setChargingIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingIcon__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingIcon,param_3);
  return;
}

/* ---- 0xeae8  -_DISystemToolsCardView_chargingTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingTitle);
}

/* ---- 0xeaf8  -_DISystemToolsCardView_setChargingTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingTitle,param_3);
  return;
}

/* ---- 0xeb0c  -_DISystemToolsCardView_chargingMidDivider_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingMidDivider_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingMidDivider);
}

/* ---- 0xeb1c  -_DISystemToolsCardView_setChargingMidDivider:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingMidDivider__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingMidDivider,param_3);
  return;
}

/* ---- 0xeb30  -_DISystemToolsCardView_chargingCellPower_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingCellPower_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingCellPower);
}

/* ---- 0xeb40  -_DISystemToolsCardView_setChargingCellPower:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingCellPower__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingCellPower,param_3);
  return;
}

/* ---- 0xeb54  -_DISystemToolsCardView_chargingCellMode_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingCellMode_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingCellMode);
}

/* ---- 0xeb64  -_DISystemToolsCardView_setChargingCellMode:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingCellMode__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingCellMode,param_3);
  return;
}

/* ---- 0xeb78  -_DISystemToolsCardView_chargingCellActual_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingCellActual_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingCellActual);
}

/* ---- 0xeb88  -_DISystemToolsCardView_setChargingCellActual:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingCellActual__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingCellActual,param_3);
  return;
}

/* ---- 0xeb9c  -_DISystemToolsCardView_chargingCellVoltage_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_chargingCellVoltage_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_chargingCellVoltage);
}

/* ---- 0xebac  -_DISystemToolsCardView_setChargingCellVoltage:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingCellVoltage__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_chargingCellVoltage,param_3);
  return;
}

/* ---- 0xebc0  -_DISystemToolsCardView_chargingExpanded_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemToolsCardView::__DISystemToolsCardView_chargingExpanded_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_chargingExpanded);
}

/* ---- 0xebd0  -_DISystemToolsCardView_setChargingExpanded:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setChargingExpanded__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_chargingExpanded) = (char)param_3;
  return;
}

/* ---- 0xebe0  -_DISystemToolsCardView_batteryIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryIcon);
}

/* ---- 0xebf0  -_DISystemToolsCardView_setBatteryIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryIcon__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryIcon,param_3);
  return;
}

/* ---- 0xec04  -_DISystemToolsCardView_batteryHeaderTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryHeaderTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryHeaderTitle);
}

/* ---- 0xec14  -_DISystemToolsCardView_setBatteryHeaderTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryHeaderTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryHeaderTitle,param_3);
  return;
}

/* ---- 0xec28  -_DISystemToolsCardView_batteryMidDivider_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryMidDivider_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryMidDivider);
}

/* ---- 0xec38  -_DISystemToolsCardView_setBatteryMidDivider:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryMidDivider__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryMidDivider,param_3);
  return;
}

/* ---- 0xec4c  -_DISystemToolsCardView_batteryCellLevel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryCellLevel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryCellLevel);
}

/* ---- 0xec5c  -_DISystemToolsCardView_setBatteryCellLevel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryCellLevel__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryCellLevel,param_3);
  return;
}

/* ---- 0xec70  -_DISystemToolsCardView_batteryCellHealth_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryCellHealth_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryCellHealth);
}

/* ---- 0xec80  -_DISystemToolsCardView_setBatteryCellHealth:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryCellHealth__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryCellHealth,param_3);
  return;
}

/* ---- 0xec94  -_DISystemToolsCardView_batteryCellTemp_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryCellTemp_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryCellTemp);
}

/* ---- 0xeca4  -_DISystemToolsCardView_setBatteryCellTemp:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryCellTemp__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryCellTemp,param_3);
  return;
}

/* ---- 0xecb8  -_DISystemToolsCardView_batteryCellCycle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryCellCycle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryCellCycle);
}

/* ---- 0xecc8  -_DISystemToolsCardView_setBatteryCellCycle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryCellCycle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryCellCycle,param_3);
  return;
}

/* ---- 0xecdc  -_DISystemToolsCardView_batteryCellCurrent_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryCellCurrent_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryCellCurrent);
}

/* ---- 0xecec  -_DISystemToolsCardView_setBatteryCellCurrent:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryCellCurrent__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryCellCurrent,param_3);
  return;
}

/* ---- 0xed00  -_DISystemToolsCardView_batteryCellRemain_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_batteryCellRemain_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_batteryCellRemain);
}

/* ---- 0xed10  -_DISystemToolsCardView_setBatteryCellRemain:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBatteryCellRemain__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_batteryCellRemain,param_3);
  return;
}

/* ---- 0xed24  -_DISystemToolsCardView_btIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_btIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_btIcon);
}

/* ---- 0xed34  -_DISystemToolsCardView_setBtIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBtIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_btIcon,param_3);
  return;
}

/* ---- 0xed48  -_DISystemToolsCardView_btHeaderTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_btHeaderTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_btHeaderTitle);
}

/* ---- 0xed58  -_DISystemToolsCardView_setBtHeaderTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBtHeaderTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_btHeaderTitle,param_3);
  return;
}

/* ---- 0xed6c  -_DISystemToolsCardView_btEmptyLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_btEmptyLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_btEmptyLabel);
}

/* ---- 0xed7c  -_DISystemToolsCardView_setBtEmptyLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBtEmptyLabel__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_btEmptyLabel,param_3);
  return;
}

/* ---- 0xed90  -_DISystemToolsCardView_btDeviceNameLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_btDeviceNameLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_btDeviceNameLabels);
}

/* ---- 0xeda0  -_DISystemToolsCardView_setBtDeviceNameLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBtDeviceNameLabels__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_btDeviceNameLabels,param_3);
  return;
}

/* ---- 0xedb4  -_DISystemToolsCardView_btDevicePctLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_btDevicePctLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_btDevicePctLabels);
}

/* ---- 0xedc4  -_DISystemToolsCardView_setBtDevicePctLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBtDevicePctLabels__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_btDevicePctLabels,param_3);
  return;
}

/* ---- 0xedd8  -_DISystemToolsCardView_btDeviceCount_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long
DISystemToolsCardView::__DISystemToolsCardView_btDeviceCount_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + (long)_btDeviceCount);
}

/* ---- 0xede8  -_DISystemToolsCardView_setBtDeviceCount:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setBtDeviceCount__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + (long)_btDeviceCount) = param_3;
  return;
}

/* ---- 0xedf8  -_DISystemToolsCardView_cpuIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_cpuIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_cpuIcon);
}

/* ---- 0xee08  -_DISystemToolsCardView_setCpuIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setCpuIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_cpuIcon,param_3);
  return;
}

/* ---- 0xee1c  -_DISystemToolsCardView_cpuTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_cpuTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_cpuTitle);
}

/* ---- 0xee2c  -_DISystemToolsCardView_setCpuTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setCpuTitle__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_cpuTitle,param_3);
  return;
}

/* ---- 0xee40  -_DISystemToolsCardView_cpuValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_cpuValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_cpuValue);
}

/* ---- 0xee50  -_DISystemToolsCardView_setCpuValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setCpuValue__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_cpuValue,param_3);
  return;
}

/* ---- 0xee64  -_DISystemToolsCardView_memIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_memIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_memIcon);
}

/* ---- 0xee74  -_DISystemToolsCardView_setMemIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setMemIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_memIcon,param_3);
  return;
}

/* ---- 0xee88  -_DISystemToolsCardView_memTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_memTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_memTitle);
}

/* ---- 0xee98  -_DISystemToolsCardView_setMemTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setMemTitle__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_memTitle,param_3);
  return;
}

/* ---- 0xeeac  -_DISystemToolsCardView_memValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_memValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_memValue);
}

/* ---- 0xeebc  -_DISystemToolsCardView_setMemValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setMemValue__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_memValue,param_3);
  return;
}

/* ---- 0xeed0  -_DISystemToolsCardView_storageIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_storageIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_storageIcon);
}

/* ---- 0xeee0  -_DISystemToolsCardView_setStorageIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setStorageIcon__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_storageIcon,param_3);
  return;
}

/* ---- 0xeef4  -_DISystemToolsCardView_storageTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_storageTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_storageTitle);
}

/* ---- 0xef04  -_DISystemToolsCardView_setStorageTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setStorageTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_storageTitle,param_3);
  return;
}

/* ---- 0xef18  -_DISystemToolsCardView_storageValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_storageValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_storageValue);
}

/* ---- 0xef28  -_DISystemToolsCardView_setStorageValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setStorageValue__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_storageValue,param_3);
  return;
}

/* ---- 0xef3c  -_DISystemToolsCardView_thermalIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_thermalIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_thermalIcon);
}

/* ---- 0xef4c  -_DISystemToolsCardView_setThermalIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setThermalIcon__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_thermalIcon,param_3);
  return;
}

/* ---- 0xef60  -_DISystemToolsCardView_thermalTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_thermalTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_thermalTitle);
}

/* ---- 0xef70  -_DISystemToolsCardView_setThermalTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setThermalTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_thermalTitle,param_3);
  return;
}

/* ---- 0xef84  -_DISystemToolsCardView_thermalValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_thermalValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_thermalValue);
}

/* ---- 0xef94  -_DISystemToolsCardView_setThermalValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setThermalValue__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_thermalValue,param_3);
  return;
}

/* ---- 0xefa8  -_DISystemToolsCardView_ipIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_ipIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_ipIcon);
}

/* ---- 0xefb8  -_DISystemToolsCardView_setIpIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setIpIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_ipIcon,param_3);
  return;
}

/* ---- 0xefcc  -_DISystemToolsCardView_ipTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_ipTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_ipTitle);
}

/* ---- 0xefdc  -_DISystemToolsCardView_setIpTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setIpTitle__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_ipTitle,param_3);
  return;
}

/* ---- 0xeff0  -_DISystemToolsCardView_ipValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_ipValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_ipValue);
}

/* ---- 0xf000  -_DISystemToolsCardView_setIpValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setIpValue__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_ipValue,param_3);
  return;
}

/* ---- 0xf014  -_DISystemToolsCardView_currentIPAddress_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_currentIPAddress_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_currentIPAddress);
}

/* ---- 0xf024  -_DISystemToolsCardView_setCurrentIPAddress:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setCurrentIPAddress__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0xf030  -_DISystemToolsCardView_hasValidIP_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemToolsCardView::__DISystemToolsCardView_hasValidIP_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_hasValidIP);
}

/* ---- 0xf040  -_DISystemToolsCardView_setHasValidIP:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setHasValidIP__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_hasValidIP) = (char)param_3;
  return;
}

/* ---- 0xf050  -_DISystemToolsCardView_showingIPCopied_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DISystemToolsCardView::__DISystemToolsCardView_showingIPCopied_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_showingIPCopied);
}

/* ---- 0xf060  -_DISystemToolsCardView_setShowingIPCopied:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setShowingIPCopied__
               (ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_showingIPCopied) = (char)param_3;
  return;
}

/* ---- 0xf070  -_DISystemToolsCardView_ipCopyGeneration_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long
DISystemToolsCardView::__DISystemToolsCardView_ipCopyGeneration_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + (long)_ipCopyGeneration);
}

/* ---- 0xf080  -_DISystemToolsCardView_setIpCopyGeneration:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setIpCopyGeneration__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + (long)_ipCopyGeneration) = param_3;
  return;
}

/* ---- 0xf090  -_DISystemToolsCardView_ipRowRect_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_ipRowRect_
               (CGRect *__return_storage_ptr__,ID param_1,SEL param_2)

{
  return;
}

/* ---- 0xf0a8  -_DISystemToolsCardView_setIpRowRect:_ ---- */
/* Function Stack Size: 0x30 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setIpRowRect__
               (ID param_1,SEL param_2,CGRect param_3)

{
  double *pdVar1;
  
  pdVar1 = (double *)(param_1 + (long)_ipRowRect);
  *pdVar1 = param_3.field0_0x0;
  pdVar1[1] = param_3.field0_0x0.field1_0x8;
  pdVar1[2] = param_3.field1_0x10;
  pdVar1[3] = param_3.field1_0x10.field1_0x8;
  return;
}

/* ---- 0xf0c0  -_DISystemToolsCardView_stepsIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_stepsIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_stepsIcon);
}

/* ---- 0xf0d0  -_DISystemToolsCardView_setStepsIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setStepsIcon__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_stepsIcon,param_3);
  return;
}

/* ---- 0xf0e4  -_DISystemToolsCardView_stepsTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_stepsTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_stepsTitle);
}

/* ---- 0xf0f4  -_DISystemToolsCardView_setStepsTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setStepsTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_stepsTitle,param_3);
  return;
}

/* ---- 0xf108  -_DISystemToolsCardView_stepsValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_stepsValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_stepsValue);
}

/* ---- 0xf118  -_DISystemToolsCardView_setStepsValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setStepsValue__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_stepsValue,param_3);
  return;
}

/* ---- 0xf12c  -_DISystemToolsCardView_uptimeIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_uptimeIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_uptimeIcon);
}

/* ---- 0xf13c  -_DISystemToolsCardView_setUptimeIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setUptimeIcon__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_uptimeIcon,param_3);
  return;
}

/* ---- 0xf150  -_DISystemToolsCardView_uptimeTitle_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_uptimeTitle_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_uptimeTitle);
}

/* ---- 0xf160  -_DISystemToolsCardView_setUptimeTitle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setUptimeTitle__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_uptimeTitle,param_3);
  return;
}

/* ---- 0xf174  -_DISystemToolsCardView_uptimeValue_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_uptimeValue_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_uptimeValue);
}

/* ---- 0xf184  -_DISystemToolsCardView_setUptimeValue:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setUptimeValue__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_uptimeValue,param_3);
  return;
}

/* ---- 0xf198  -_DISystemToolsCardView_sepAfterCharging_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_sepAfterCharging_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_sepAfterCharging);
}

/* ---- 0xf1a8  -_DISystemToolsCardView_setSepAfterCharging:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setSepAfterCharging__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_sepAfterCharging,param_3);
  return;
}

/* ---- 0xf1bc  -_DISystemToolsCardView_sepAfterBattery_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_sepAfterBattery_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_sepAfterBattery);
}

/* ---- 0xf1cc  -_DISystemToolsCardView_setSepAfterBattery:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setSepAfterBattery__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_sepAfterBattery,param_3);
  return;
}

/* ---- 0xf1e0  -_DISystemToolsCardView_sepAfterBluetooth_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DISystemToolsCardView::__DISystemToolsCardView_sepAfterBluetooth_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_sepAfterBluetooth);
}

/* ---- 0xf1f0  -_DISystemToolsCardView_setSepAfterBluetooth:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setSepAfterBluetooth__
               (ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_sepAfterBluetooth,param_3);
  return;
}

/* ---- 0xf204  -_DISystemToolsCardView_lastBatteryLevel_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DISystemToolsCardView::__DISystemToolsCardView_lastBatteryLevel_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + (long)_lastBatteryLevel);
}

/* ---- 0xf214  -_DISystemToolsCardView_setLastBatteryLevel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DISystemToolsCardView::__DISystemToolsCardView_setLastBatteryLevel__
               (ID param_1,SEL param_2,long_long param_3)

{
  *(long_long *)(param_1 + (long)_lastBatteryLevel) = param_3;
  return;
}

/* ---- 0xf224  -_DISystemToolsCardView_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DISystemToolsCardView::__DISystemToolsCardView__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + (long)_sepAfterBluetooth,0);
  _objc_storeStrong(param_1 + (long)_sepAfterBattery,0);
  _objc_storeStrong(param_1 + (long)_sepAfterCharging,0);
  _objc_storeStrong(param_1 + (long)_uptimeValue,0);
  _objc_storeStrong(param_1 + (long)_uptimeTitle,0);
  _objc_storeStrong(param_1 + (long)_uptimeIcon,0);
  _objc_storeStrong(param_1 + (long)_stepsValue,0);
  _objc_storeStrong(param_1 + (long)_stepsTitle,0);
  _objc_storeStrong(param_1 + (long)_stepsIcon,0);
  _objc_storeStrong(param_1 + (long)_currentIPAddress,0);
  _objc_storeStrong(param_1 + (long)_ipValue,0);
  _objc_storeStrong(param_1 + (long)_ipTitle,0);
  _objc_storeStrong(param_1 + (long)_ipIcon,0);
  _objc_storeStrong(param_1 + (long)_thermalValue,0);
  _objc_storeStrong(param_1 + (long)_thermalTitle,0);
  _objc_storeStrong(param_1 + (long)_thermalIcon,0);
  _objc_storeStrong(param_1 + (long)_storageValue,0);
  _objc_storeStrong(param_1 + (long)_storageTitle,0);
  _objc_storeStrong(param_1 + (long)_storageIcon,0);
  _objc_storeStrong(param_1 + (long)_memValue,0);
  _objc_storeStrong(param_1 + (long)_memTitle,0);
  _objc_storeStrong(param_1 + (long)_memIcon,0);
  _objc_storeStrong(param_1 + (long)_cpuValue,0);
  _objc_storeStrong(param_1 + (long)_cpuTitle,0);
  _objc_storeStrong(param_1 + (long)_cpuIcon,0);
  _objc_storeStrong(param_1 + (long)_btDevicePctLabels,0);
  _objc_storeStrong(param_1 + (long)_btDeviceNameLabels,0);
  _objc_storeStrong(param_1 + (long)_btEmptyLabel,0);
  _objc_storeStrong(param_1 + (long)_btHeaderTitle,0);
  _objc_storeStrong(param_1 + (long)_btIcon,0);
  _objc_storeStrong(param_1 + (long)_batteryCellRemain,0);
  _objc_storeStrong(param_1 + (long)_batteryCellCurrent,0);
  _objc_storeStrong(param_1 + (long)_batteryCellCycle,0);
  _objc_storeStrong(param_1 + (long)_batteryCellTemp,0);
  _objc_storeStrong(param_1 + (long)_batteryCellHealth,0);
  _objc_storeStrong(param_1 + (long)_batteryCellLevel,0);
  _objc_storeStrong(param_1 + (long)_batteryMidDivider,0);
  _objc_storeStrong(param_1 + (long)_batteryHeaderTitle,0);
  _objc_storeStrong(param_1 + (long)_batteryIcon,0);
  _objc_storeStrong(param_1 + (long)_chargingCellVoltage,0);
  _objc_storeStrong(param_1 + (long)_chargingCellActual,0);
  _objc_storeStrong(param_1 + (long)_chargingCellMode,0);
  _objc_storeStrong(param_1 + (long)_chargingCellPower,0);
  _objc_storeStrong(param_1 + (long)_chargingMidDivider,0);
  _objc_storeStrong(param_1 + (long)_chargingTitle,0);
  _objc_storeStrong(param_1 + (long)_chargingIcon,0);
  _objc_storeStrong(param_1 + (long)_sepTop,0);
  return;
}
