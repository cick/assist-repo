//
//  DIBubbleView —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0xf5e8  -_DIBubbleView_initWithFrame:_ ---- */
/* Function Stack Size: 0x30 bytes */

ID DIBubbleView::__DIBubbleView_initWithFrame__(ID param_1,SEL param_2,CGRect param_3)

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
  undefined8 extraout_x1_38;
  undefined8 extraout_x1_39;
  undefined8 extraout_x1_40;
  undefined8 extraout_x1_41;
  undefined8 extraout_x1_42;
  undefined8 extraout_x1_43;
  undefined8 extraout_x1_44;
  undefined8 extraout_x1_45;
  undefined8 extraout_x1_46;
  undefined8 extraout_x1_47;
  undefined8 extraout_x1_48;
  undefined8 extraout_x1_49;
  undefined8 extraout_x1_50;
  undefined8 extraout_x1_51;
  undefined8 extraout_x1_52;
  undefined8 extraout_x1_53;
  undefined8 extraout_x1_54;
  undefined8 extraout_x1_55;
  undefined8 extraout_x1_56;
  undefined8 extraout_x1_57;
  undefined8 extraout_x1_58;
  undefined8 extraout_x1_59;
  undefined8 extraout_x1_60;
  undefined8 extraout_x1_61;
  undefined8 extraout_x1_62;
  undefined8 extraout_x1_63;
  undefined8 extraout_x1_64;
  undefined8 extraout_x1_65;
  undefined8 extraout_x1_66;
  undefined8 extraout_x1_67;
  undefined8 extraout_x1_68;
  undefined8 uVar5;
  long lVar6;
  long lVar7;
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
  int iVar28;
  long lVar29;
  undefined8 uVar30;
  undefined8 uVar31;
  undefined8 uVar32;
  undefined8 uVar33;
  undefined8 uVar34;
  undefined8 uVar35;
  undefined8 uVar36;
  undefined auVar37 [16];
  undefined auVar38 [16];
  ID local_b8;
  class_t *pcStack_b0;
  
  pcStack_b0 = &objc::class_t::DIBubbleView;
  local_b8 = param_1;
  IVar1 = _objc_msgSendSuper2(param_3.field0_0x0,param_3.field0_0x0.field1_0x8,param_3.field1_0x10,
                              param_3.field1_0x10.field1_0x8,&local_b8,"initWithFrame:");
  if (IVar1 != 0) {
    objcMsg_clearColor(&_OBJC_CLASS___UIColor);
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setBackgroundColor_(IVar1,auVar37._8_8_,auVar37._0_8_);
    _objc_release(auVar37._0_8_);
    objcMsg_setOpaque_(IVar1,extraout_x1,0);
    objcMsg_setUserInteractionEnabled_(IVar1,extraout_x1_00,1);
    objcMsg_layer(IVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setAnchorPoint_(0x3fe0000000000000,0);
    _objc_release(uVar2);
    objcMsg_setArrowX_(0x4055000000000000,IVar1);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar30 = *(undefined8 *)PTR__CGRectZero_000500f8;
    uVar31 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 8);
    uVar32 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10);
    uVar33 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar23 = (long)_contentView;
    uVar5 = *(undefined8 *)(IVar1 + lVar23);
    *(undefined8 *)(IVar1 + lVar23) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar23),extraout_x1_01,0);
    objcMsg_clearColor(&_OBJC_CLASS___UIColor);
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setBackgroundColor_(*(undefined8 *)(IVar1 + lVar23),auVar37._8_8_,auVar37._0_8_);
    _objc_release(auVar37._0_8_);
    objcMsg_addSubview_(IVar1,extraout_x1_02,*(undefined8 *)(IVar1 + lVar23));
    auVar37 = _objc_alloc(&_OBJC_CLASS___UIVisualEffectView);
    uVar2 = objcMsg_initWithEffect_(auVar37._0_8_,auVar37._8_8_,0);
    lVar29 = (long)_blurView;
    uVar5 = *(undefined8 *)(IVar1 + lVar29);
    *(undefined8 *)(IVar1 + lVar29) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar29),extraout_x1_03,0);
    objcMsg_addSubview_(*(undefined8 *)(IVar1 + lVar23),extraout_x1_04,*(undefined8 *)(IVar1 + lVar29));
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar24 = (long)_tintView;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_05,0);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar24));
    _objc_release(auVar37._0_8_);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar24 = (long)_speedBand;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_06,0);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar24));
    _objc_release(auVar37._0_8_);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar24 = (long)_weatherSeparator;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_07,0);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_08,1);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar24));
    _objc_release(auVar37._0_8_);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar24 = (long)_forecastSeparator;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_09,0);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_10,1);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar24));
    _objc_release(auVar37._0_8_);
    FUN_000108ac(0x402f000000000000,*(undefined8 *)PTR__UIFontWeightBold_00050208,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar10 = (long)_dateLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar10);
    *(undefined8 *)(IVar1 + lVar10) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar10),extraout_x1_11,1);
    uVar34 = *(undefined8 *)PTR__UIFontWeightRegular_00050218;
    FUN_000108ac(0x402a000000000000,uVar34,1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar11 = (long)_timeLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar11);
    *(undefined8 *)(IVar1 + lVar11) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar11),extraout_x1_12,1);
    _objc_alloc(&_OBJC_CLASS___UIImageView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar12 = (long)_weatherIconView;
    uVar5 = *(undefined8 *)(IVar1 + lVar12);
    *(undefined8 *)(IVar1 + lVar12) = uVar2;
    _objc_release(uVar5);
    objcMsg_setContentMode_(*(undefined8 *)(IVar1 + lVar12),extraout_x1_13,1);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar12),extraout_x1_14,0);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar12),extraout_x1_15,1);
    uVar35 = *(undefined8 *)PTR__UIFontWeightMedium_00050210;
    FUN_000108ac(0x4034000000000000,uVar35,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar13 = (long)_weatherMainLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar13);
    *(undefined8 *)(IVar1 + lVar13) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar13),extraout_x1_16,0);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar13),extraout_x1_17,1);
    uVar36 = *(undefined8 *)PTR__UIFontWeightSemibold_00050220;
    FUN_000108ac(0x402b000000000000,uVar36,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar14 = (long)_weatherDescLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar14);
    *(undefined8 *)(IVar1 + lVar14) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar14),extraout_x1_18,2);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar14),extraout_x1_19,1);
    FUN_000108ac(0x4022000000000000,uVar34,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar15 = (long)_weatherUpdateLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar15);
    *(undefined8 *)(IVar1 + lVar15) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar15),extraout_x1_20,2);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar15),extraout_x1_21,1);
    FUN_000108ac(0x4028000000000000,uVar35,1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar16 = (long)_weatherRangeLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar16);
    *(undefined8 *)(IVar1 + lVar16) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar16),extraout_x1_22,2);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar16),extraout_x1_23,1);
    _objc_alloc(&_OBJC_CLASS___UIImageView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar25 = (long)_locationPinView;
    uVar5 = *(undefined8 *)(IVar1 + lVar25);
    *(undefined8 *)(IVar1 + lVar25) = uVar2;
    _objc_release(uVar5);
    objcMsg_setContentMode_(*(undefined8 *)(IVar1 + lVar25),extraout_x1_24,1);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar25),extraout_x1_25,0);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar25),extraout_x1_26,1);
    objcMsg_configurationWithPointSize_weight_scale_(0x4026000000000000,&_OBJC_CLASS___UIImageSymbolConfiguration,extraout_x1_27,4,1);
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_systemImageNamed_withConfiguration_(&_OBJC_CLASS___UIImage,auVar37._8_8_,&cf_location_fill,auVar37._0_8_);
    auVar38 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setImage_(*(undefined8 *)(IVar1 + lVar25),auVar38._8_8_,auVar38._0_8_);
    _objc_release(auVar38._0_8_);
    _objc_release(auVar37._0_8_);
    FUN_000108ac(0x4028000000000000,uVar35,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar17 = (long)_cityLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar17);
    *(undefined8 *)(IVar1 + lVar17) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar17),extraout_x1_28,0);
    objcMsg_setAdjustsFontSizeToFitWidth_(*(undefined8 *)(IVar1 + lVar17),extraout_x1_29,0);
    objcMsg_setMinimumScaleFactor_(0x3ff0000000000000,*(undefined8 *)(IVar1 + lVar17));
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar17),extraout_x1_30,1);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar18 = (long)_aqiBadgeView;
    uVar5 = *(undefined8 *)(IVar1 + lVar18);
    *(undefined8 *)(IVar1 + lVar18) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar18),extraout_x1_31,0);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar18),extraout_x1_32,1);
    _objc_alloc(&_OBJC_CLASS___UIView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar26 = (long)_aqiDotView;
    uVar5 = *(undefined8 *)(IVar1 + lVar26);
    *(undefined8 *)(IVar1 + lVar26) = uVar2;
    _objc_release(uVar5);
    objcMsg_setUserInteractionEnabled_(*(undefined8 *)(IVar1 + lVar26),extraout_x1_33,0);
    objcMsg_layer(*(undefined8 *)(IVar1 + lVar26));
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setCornerRadius_(0x4008000000000000);
    _objc_release(uVar2);
    objcMsg_setClipsToBounds_(*(undefined8 *)(IVar1 + lVar26),extraout_x1_34,0);
    objcMsg_blackColor(&_OBJC_CLASS___UIColor);
    _objc_retainAutoreleasedReturnValue();
    uVar2 = _objc_retainAutorelease();
    uVar5 = objcMsg_CGColor();
    objcMsg_layer(*(undefined8 *)(IVar1 + lVar26));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowColor_(auVar37._0_8_,auVar37._8_8_,uVar5);
    _objc_release(auVar37._0_8_);
    _objc_release(uVar2);
    objcMsg_layer(*(undefined8 *)(IVar1 + lVar26));
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowOffset_(0,0x3fe999999999999a);
    _objc_release(uVar2);
    objcMsg_layer(*(undefined8 *)(IVar1 + lVar26));
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowRadius_(0x3ff3333333333333);
    _objc_release(uVar2);
    objcMsg_layer(*(undefined8 *)(IVar1 + lVar26));
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowOpacity_(0x3da3d70a);
    _objc_release(uVar2);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar26),extraout_x1_35,1);
    FUN_000108ac(0x4026000000000000,uVar35,1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar19 = (long)_weatherAQILabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar19);
    *(undefined8 *)(IVar1 + lVar19) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar19),extraout_x1_36,0);
    objcMsg_setAdjustsFontSizeToFitWidth_(*(undefined8 *)(IVar1 + lVar19),extraout_x1_37,0);
    objcMsg_setMinimumScaleFactor_(0x3ff0000000000000,*(undefined8 *)(IVar1 + lVar19));
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar19),extraout_x1_38,1);
    FUN_000108ac(0x4024000000000000,uVar34,0);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar20 = (long)_weatherTrendLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar20);
    *(undefined8 *)(IVar1 + lVar20) = uVar2;
    _objc_release(uVar5);
    objcMsg_setTextAlignment_(*(undefined8 *)(IVar1 + lVar20),extraout_x1_39,0);
    objcMsg_setAdjustsFontSizeToFitWidth_(*(undefined8 *)(IVar1 + lVar20),extraout_x1_40,1);
    objcMsg_setMinimumScaleFactor_(0x3feb333333333333,*(undefined8 *)(IVar1 + lVar20));
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar20),extraout_x1_41,1);
    FUN_000108ac(0x4026000000000000,uVar36,1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar24 = (long)_speedLabel;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    *(undefined *)(IVar1 + (long)_networkSpeedVisible) = 1;
    _objc_alloc(&objc::class_t::DIHolidayPillView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar21 = (long)_holidayPill;
    uVar5 = *(undefined8 *)(IVar1 + lVar21);
    *(undefined8 *)(IVar1 + lVar21) = uVar2;
    _objc_release(uVar5);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar21),extraout_x1_42,1);
    _objc_alloc(&objc::class_t::DISystemToolsCardView);
    uVar2 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
    lVar22 = (long)_systemToolsCard;
    uVar5 = *(undefined8 *)(IVar1 + lVar22);
    *(undefined8 *)(IVar1 + lVar22) = uVar2;
    _objc_release(uVar5);
    objcMsg_setHidden_(*(undefined8 *)(IVar1 + lVar22),extraout_x1_43,1);
    iVar28 = 3;
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_44,3);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar6 = (long)_dayLabels;
    uVar5 = *(undefined8 *)(IVar1 + lVar6);
    *(undefined8 *)(IVar1 + lVar6) = uVar2;
    _objc_release(uVar5);
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_45,3);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar7 = (long)_dayIcons;
    uVar5 = *(undefined8 *)(IVar1 + lVar7);
    *(undefined8 *)(IVar1 + lVar7) = uVar2;
    _objc_release(uVar5);
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_46,3);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar8 = (long)_dayLowLabels;
    uVar5 = *(undefined8 *)(IVar1 + lVar8);
    *(undefined8 *)(IVar1 + lVar8) = uVar2;
    _objc_release(uVar5);
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_47,3);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar9 = (long)_dayHighLabels;
    uVar5 = *(undefined8 *)(IVar1 + lVar9);
    *(undefined8 *)(IVar1 + lVar9) = uVar2;
    _objc_release(uVar5);
    objcMsg_arrayWithCapacity_(&_OBJC_CLASS___NSMutableArray,extraout_x1_48,3);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar27 = (long)_dayBars;
    uVar5 = *(undefined8 *)(IVar1 + lVar27);
    *(undefined8 *)(IVar1 + lVar27) = uVar2;
    _objc_release(uVar5);
    do {
      FUN_000108ac(0x4028000000000000,uVar35,0);
      auVar37 = _objc_retainAutoreleasedReturnValue();
      uVar2 = auVar37._0_8_;
      objcMsg_setTextAlignment_(uVar2,auVar37._8_8_,0);
      objcMsg_setAdjustsFontSizeToFitWidth_(uVar2,extraout_x1_49,0);
      objcMsg_setMinimumScaleFactor_(0x3ff0000000000000,uVar2);
      _objc_alloc(&_OBJC_CLASS___UIImageView);
      auVar37 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
      uVar5 = auVar37._0_8_;
      objcMsg_setContentMode_(uVar5,auVar37._8_8_,1);
      objcMsg_setUserInteractionEnabled_(uVar5,extraout_x1_50,0);
      FUN_000108ac(0x4028000000000000,uVar34,1);
      auVar37 = _objc_retainAutoreleasedReturnValue();
      uVar36 = auVar37._0_8_;
      objcMsg_setTextAlignment_(uVar36,auVar37._8_8_,2);
      objcMsg_setAdjustsFontSizeToFitWidth_(uVar36,extraout_x1_51,0);
      objcMsg_setMinimumScaleFactor_(0x3ff0000000000000,uVar36);
      _objc_alloc(&objc::class_t::DIDailyBarView);
      uVar3 = objcMsg_initWithFrame_(uVar30,uVar31,uVar32,uVar33);
      FUN_000108ac(0x4028000000000000,uVar35,1);
      auVar37 = _objc_retainAutoreleasedReturnValue();
      uVar4 = auVar37._0_8_;
      objcMsg_setTextAlignment_(uVar4,auVar37._8_8_,2);
      objcMsg_setAdjustsFontSizeToFitWidth_(uVar4,extraout_x1_52,0);
      objcMsg_setMinimumScaleFactor_(0x3ff0000000000000,uVar4);
      objcMsg_addObject_(*(undefined8 *)(IVar1 + lVar6),extraout_x1_53,uVar2);
      objcMsg_addObject_(*(undefined8 *)(IVar1 + lVar7),extraout_x1_54,uVar5);
      objcMsg_addObject_(*(undefined8 *)(IVar1 + lVar8),extraout_x1_55,uVar36);
      objcMsg_addObject_(*(undefined8 *)(IVar1 + lVar9),extraout_x1_56,uVar4);
      objcMsg_addObject_(*(undefined8 *)(IVar1 + lVar27),extraout_x1_57,uVar3);
      objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
      auVar37 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,uVar2);
      _objc_release(auVar37._0_8_);
      objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
      auVar37 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,uVar5);
      _objc_release(auVar37._0_8_);
      objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
      auVar37 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,uVar36);
      _objc_release(auVar37._0_8_);
      objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
      auVar37 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,uVar3);
      _objc_release(auVar37._0_8_);
      objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
      auVar37 = _objc_retainAutoreleasedReturnValue();
      objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,uVar4);
      _objc_release(auVar37._0_8_);
      _objc_release(uVar4);
      _objc_release(uVar3);
      _objc_release(uVar36);
      _objc_release(uVar5);
      _objc_release(uVar2);
      iVar28 = iVar28 + -1;
    } while (iVar28 != 0);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar10));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar11));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar12));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar13));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar14));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar16));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar25));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar17));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar18));
    _objc_release(auVar37._0_8_);
    objcMsg_addSubview_(*(undefined8 *)(IVar1 + lVar18),extraout_x1_58,*(undefined8 *)(IVar1 + lVar26));
    objcMsg_addSubview_(*(undefined8 *)(IVar1 + lVar18),extraout_x1_59,*(undefined8 *)(IVar1 + lVar19));
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar20));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar15));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar21));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar22));
    _objc_release(auVar37._0_8_);
    objcMsg_contentView(*(undefined8 *)(IVar1 + lVar29));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_addSubview_(auVar37._0_8_,auVar37._8_8_,*(undefined8 *)(IVar1 + lVar24));
    _objc_release(auVar37._0_8_);
    objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    uVar30 = objcMsg_scale();
    _objc_release(uVar2);
    objcMsg_layer(&_OBJC_CLASS___CALayer);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar24 = (long)_shapeMask;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setContentsScale_(uVar30,*(undefined8 *)(IVar1 + lVar24));
    objcMsg_layer(&_OBJC_CLASS___CALayer);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar6 = (long)_cardMask;
    uVar5 = *(undefined8 *)(IVar1 + lVar6);
    *(undefined8 *)(IVar1 + lVar6) = uVar2;
    _objc_release(uVar5);
    objcMsg_whiteColor(&_OBJC_CLASS___UIColor);
    _objc_retainAutoreleasedReturnValue();
    uVar2 = _objc_retainAutorelease();
    auVar37 = objcMsg_CGColor();
    objcMsg_setBackgroundColor_(*(undefined8 *)(IVar1 + lVar6),auVar37._8_8_,auVar37._0_8_);
    _objc_release(uVar2);
    objcMsg_setCornerRadius_(0x402c000000000000,*(undefined8 *)(IVar1 + lVar6));
    objcMsg_setCornerCurve_(*(undefined8 *)(IVar1 + lVar6),extraout_x1_60,
                 *(undefined8 *)PTR__kCACornerCurveContinuous_00050390);
    objcMsg_setMasksToBounds_(*(undefined8 *)(IVar1 + lVar6),extraout_x1_61,1);
    objcMsg_setContentsScale_(uVar30,*(undefined8 *)(IVar1 + lVar6));
    objcMsg_layer(&_OBJC_CLASS___CAShapeLayer);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    lVar7 = (long)_arrowMask;
    uVar5 = *(undefined8 *)(IVar1 + lVar7);
    *(undefined8 *)(IVar1 + lVar7) = uVar2;
    _objc_release(uVar5);
    objcMsg_whiteColor(&_OBJC_CLASS___UIColor);
    _objc_retainAutoreleasedReturnValue();
    uVar2 = _objc_retainAutorelease();
    auVar37 = objcMsg_CGColor();
    objcMsg_setFillColor_(*(undefined8 *)(IVar1 + lVar7),auVar37._8_8_,auVar37._0_8_);
    _objc_release(uVar2);
    objcMsg_setContentsScale_(uVar30,*(undefined8 *)(IVar1 + lVar7));
    objcMsg_addSublayer_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_62,*(undefined8 *)(IVar1 + lVar6));
    objcMsg_addSublayer_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_63,*(undefined8 *)(IVar1 + lVar7));
    uVar2 = *(undefined8 *)(IVar1 + lVar24);
    objcMsg_layer(*(undefined8 *)(IVar1 + lVar23));
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setMask_(auVar37._0_8_,auVar37._8_8_,uVar2);
    _objc_release(auVar37._0_8_);
    objcMsg_blackColor(&_OBJC_CLASS___UIColor);
    _objc_retainAutoreleasedReturnValue();
    uVar2 = _objc_retainAutorelease();
    uVar5 = objcMsg_CGColor();
    objcMsg_layer(IVar1);
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowColor_(auVar37._0_8_,auVar37._8_8_,uVar5);
    _objc_release(auVar37._0_8_);
    _objc_release(uVar2);
    objcMsg_layer(IVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowRadius_(0x4020000000000000);
    _objc_release(uVar2);
    objcMsg_layer(IVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowOffset_(0,0x4000000000000000);
    _objc_release(uVar2);
    objcMsg_layer(IVar1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowOpacity_(0x3e3851ec);
    _objc_release(uVar2);
    auVar37 = _objc_alloc(&_OBJC_CLASS___UISwipeGestureRecognizer);
    uVar2 = objcMsg_initWithTarget_action_(auVar37._0_8_,auVar37._8_8_,IVar1,"handleSwipeUp:");
    lVar24 = (long)_swipeUpGesture;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setDirection_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_64,4);
    objcMsg_setNumberOfTouchesRequired_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_65,1);
    objcMsg_addGestureRecognizer_(IVar1,extraout_x1_66,*(undefined8 *)(IVar1 + lVar24));
    auVar37 = _objc_alloc(&_OBJC_CLASS___UITapGestureRecognizer);
    uVar2 = objcMsg_initWithTarget_action_(auVar37._0_8_,auVar37._8_8_,IVar1,"handleBubbleTap:");
    lVar24 = (long)_tapGesture;
    uVar5 = *(undefined8 *)(IVar1 + lVar24);
    *(undefined8 *)(IVar1 + lVar24) = uVar2;
    _objc_release(uVar5);
    objcMsg_setCancelsTouchesInView_(*(undefined8 *)(IVar1 + lVar24),extraout_x1_67,0);
    objcMsg_addGestureRecognizer_(IVar1,extraout_x1_68,*(undefined8 *)(IVar1 + lVar24));
    objcMsg_traitCollection(IVar1);
    auVar37 = _objc_retainAutoreleasedReturnValue();
    objcMsg_applyStyleForTraitCollection_(IVar1,auVar37._8_8_,auVar37._0_8_);
    _objc_release(auVar37._0_8_);
  }
  return IVar1;
}

/* ---- 0x109a8  -_DIBubbleView_weatherTrendExtraHeight_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIBubbleView::__DIBubbleView_weatherTrendExtraHeight_(ID param_1,SEL param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  long lVar4;
  double dVar5;
  
  iVar1 = objcMsg_weatherVisible();
  dVar5 = 0.0;
  if ((iVar1 != 0) && (iVar1 = objcMsg_weatherHasData(param_1), iVar1 != 0)) {
    objcMsg_weatherTrendLabel(param_1);
    uVar2 = _objc_retainAutoreleasedReturnValue();
    objcMsg_text();
    uVar3 = _objc_retainAutoreleasedReturnValue();
    lVar4 = objcMsg_length();
    dVar5 = 0.0;
    if (lVar4 != 0) {
      dVar5 = 16.5;
    }
    _objc_release(uVar3);
    _objc_release(uVar2);
  }
  return dVar5;
}

/* ---- 0x10a34  -_DIBubbleView_preferredSize_ ---- */
/* Function Stack Size: 0x10 bytes */

CGSize DIBubbleView::__DIBubbleView_preferredSize_(ID param_1,SEL param_2)

{
  int iVar1;
  undefined8 uVar2;
  ulong uVar3;
  double dVar4;
  double dVar5;
  double dVar6;
  double dVar7;
  double extraout_d0;
  CGSize CVar8;
  
  dVar4 = (double)objcMsg_holidayExtraHeight();
  dVar5 = (double)objcMsg_weatherTrendExtraHeight(param_1);
  objcMsg_systemToolsCard(param_1);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  dVar6 = (double)objcMsg_preferredHeight();
  _objc_release(uVar2);
  iVar1 = objcMsg_weatherVisible(param_1);
  dVar5 = dVar5 + 200.5;
  if (iVar1 == 0) {
    dVar5 = 54.0;
  }
  if (dVar6 <= 0.0) {
    iVar1 = objcMsg_networkSpeedVisible(param_1);
    if (iVar1 == 0) {
      objcMsg_weatherVisible(param_1);
      dVar4 = dVar4 + dVar5 + 3.0;
      goto LAB_00010b18;
    }
  }
  else {
    iVar1 = objcMsg_weatherVisible();
    dVar7 = 0.0;
    if (iVar1 == 0) {
      dVar7 = 2.0;
    }
    uVar3 = objcMsg_networkSpeedVisible(dVar6 + dVar4 + dVar5 + dVar7,0x4018000000000000,param_1);
    dVar4 = extraout_d0;
    if ((uVar3 & 1) == 0) goto LAB_00010b18;
  }
  dVar4 = 23.0;
LAB_00010b18:
  CVar8 = (CGSize)objcMsg_weatherVisible(dVar4,param_1);
  return CVar8;
}

/* ---- 0x10b5c  -_DIBubbleView_activeSize_ ---- */
/* Function Stack Size: 0x10 bytes */

CGSize DIBubbleView::__DIBubbleView_activeSize_(ID param_1,SEL param_2)

{
  CGSize CVar1;
  
  CVar1 = (CGSize)(*(code *)PTR__objc_msgSend_00050470)(param_1,"preferredSize");
  return CVar1;
}

/* ---- 0x10b60  -_DIBubbleView_holidayExtraHeight_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIBubbleView::__DIBubbleView_holidayExtraHeight_(ID param_1,SEL param_2)

{
  long lVar1;
  ulong uVar2;
  long lVar3;
  double dVar4;
  
  lVar1 = objcMsg_headerStyle();
  uVar2 = objcMsg_holidayRowCount(param_1);
  if (uVar2 < 2) {
    lVar3 = objcMsg_holidayRowCount(param_1);
    dVar4 = 15.5;
    if (lVar1 != 1) {
      dVar4 = 20.0;
    }
    if (lVar3 != 1) {
      dVar4 = 0.0;
    }
  }
  else {
    dVar4 = *(double *)(&DAT_000334d0 + (ulong)(lVar1 == 1) * 8);
  }
  return dVar4;
}

/* ---- 0x10bd0  -_DIBubbleView_activeCardHeight_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIBubbleView::__DIBubbleView_activeCardHeight_(ID param_1,SEL param_2)

{
  double in_d1;
  
  objcMsg_preferredSize(param_1,param_2);
  return in_d1 + -9.0;
}

/* ---- 0x10bec  -_DIBubbleView_arrowPath_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_arrowPath_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  ID IVar2;
  double dVar3;
  
  dVar3 = (double)objcMsg_arrowX();
  objcMsg_bezierPath(&_OBJC_CLASS___UIBezierPath);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_moveToPoint_(dVar3 + -6.0,0x4024000000000000);
  objcMsg_addLineToPoint_(dVar3 + -0.55,0x3fe6666666666666,uVar1);
  objcMsg_addQuadCurveToPoint_controlPoint_(dVar3 + 0.55,0x3fe6666666666666,dVar3,0,uVar1);
  objcMsg_addLineToPoint_(dVar3 + 6.0,0x4024000000000000,uVar1);
  objcMsg_closePath(uVar1);
  IVar2 = _objc_autoreleaseReturnValue(uVar1);
  return IVar2;
}

/* ---- 0x10c9c  -_DIBubbleView_silhouettePath_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_silhouettePath_(ID param_1,SEL param_2)

{
  ID IVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  
  uVar2 = objcMsg_activeSize();
  uVar3 = objcMsg_activeCardHeight(param_1);
  objcMsg_bezierPathWithRoundedRect_cornerRadius_(0,0x4022000000000000,uVar2,uVar3,0x402c000000000000,&_OBJC_CLASS___UIBezierPath);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_arrowPath(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_appendPath_(uVar2,auVar4._8_8_,auVar4._0_8_);
  _objc_release(auVar4._0_8_);
  IVar1 = _objc_autoreleaseReturnValue(uVar2);
  return IVar1;
}

/* ---- 0x10d28  -_DIBubbleView_setArrowCenterX:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setArrowCenterX__(ID param_1,SEL param_2,double param_3)

{
  undefined8 uVar1;
  double dVar2;
  double dVar3;
  double dVar4;
  
  dVar2 = (double)objcMsg_activeSize();
  dVar3 = 22.0;
  if (22.0 <= param_3) {
    dVar3 = param_3;
  }
  if (dVar2 + -22.0 <= dVar3) {
    dVar3 = dVar2 + -22.0;
  }
  dVar4 = (double)objcMsg_arrowX(param_1);
  if (ABS(dVar3 - dVar4) < 0.25) {
    return;
  }
  objcMsg_setArrowX_(dVar3,param_1);
  objcMsg_layer(param_1);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setAnchorPoint_(dVar3 / dVar2,0);
  _objc_release(uVar1);
  objcMsg_setNeedsLayout(param_1);
  return;
}

/* ---- 0x10dd8  -_DIBubbleView_placeWithLeft:top:arrowCenterX:_ ---- */
/* Function Stack Size: 0x28 bytes */

void DIBubbleView::__DIBubbleView_placeWithLeft_top_arrowCenterX__
               (ID param_1,SEL param_2,double param_3,double param_4,double param_5)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  double dVar4;
  undefined8 uVar5;
  
  dVar4 = param_4;
  objcMsg_setArrowCenterX_(param_5);
  uVar2 = objcMsg_activeSize(param_1);
  uVar5 = *(undefined8 *)(PTR__CGPointZero_00050080 + 8);
  objcMsg_setBounds_(*(undefined8 *)PTR__CGPointZero_00050080,uVar5,uVar2,dVar4,param_1);
  objcMsg_layer(param_1);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  uVar3 = objcMsg_anchorPoint();
  _objc_release(uVar1);
  uVar3 = NEON_fmadd(uVar3,uVar2,param_3);
  uVar2 = NEON_fmadd(uVar5,dVar4,param_4);
  objcMsg_layer(param_1);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setPosition_(uVar3,uVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0x10e9c  -_DIBubbleView_setHeaderStyle:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setHeaderStyle__(ID param_1,SEL param_2,long_long param_3)

{
  cfstringStruct *pcVar1;
  cfstringStruct *pcVar2;
  cfstringStruct *pcVar3;
  cfstringStruct *pcVar4;
  undefined8 extraout_x1;
  undefined auVar5 [16];
  
  if (*(long_long *)(param_1 + (long)_headerStyle) == param_3) {
    return;
  }
  *(long_long *)(param_1 + (long)_headerStyle) = param_3;
  objcMsg_lastDateLine();
  pcVar3 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
  objcMsg_lastTimeLine(param_1);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  pcVar4 = auVar5._0_8_;
  objcMsg_setLastDateLine_(param_1,auVar5._8_8_,0);
  if (((ulong)pcVar3 | (ulong)pcVar4) != 0) {
    pcVar1 = pcVar3;
    if (pcVar3 == (cfstringStruct *)0x0) {
      pcVar1 = &cf___;
    }
    pcVar2 = pcVar4;
    if (pcVar4 == (cfstringStruct *)0x0) {
      pcVar2 = &cf___;
    }
    objcMsg_updateDateLine_timeLine_uploadLine_downloadLine_(param_1,extraout_x1,pcVar1,pcVar2,&cf___,&cf___);
  }
  objcMsg_setNeedsLayout(param_1);
  _objc_release(pcVar4);
  _objc_release(pcVar3);
  return;
}

/* ---- 0x10f58  -_DIBubbleView_setWeatherVisible:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIBubbleView::__DIBubbleView_setWeatherVisible__(ID param_1,SEL param_2,bool param_3)

{
  uint uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  undefined8 extraout_x1_07;
  
  if (*(byte *)(param_1 + (long)_weatherVisible) == param_3) {
    return;
  }
  *(char *)(param_1 + (long)_weatherVisible) = (char)param_3;
  uVar1 = param_3 ^ 1;
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_weatherSeparator),param_2,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_forecastSeparator),extraout_x1,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_weatherIconView),extraout_x1_00,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_weatherMainLabel),extraout_x1_01,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_weatherDescLabel),extraout_x1_02,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_weatherRangeLabel),extraout_x1_03,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_locationPinView),extraout_x1_04,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_cityLabel),extraout_x1_05,uVar1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_weatherUpdateLabel),extraout_x1_06,uVar1);
  objcMsg_refreshAQIBadgeVisibility(param_1);
  objcMsg_setForecastStripVisible_(param_1,extraout_x1_07,param_3);
  objcMsg_setNeedsLayout(param_1);
  return;
}

/* ---- 0x11078  -_DIBubbleView_setNetworkSpeedVisible:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIBubbleView::__DIBubbleView_setNetworkSpeedVisible__(ID param_1,SEL param_2,bool param_3)

{
  undefined8 extraout_x1;
  
  if (*(byte *)(param_1 + (long)_networkSpeedVisible) == param_3) {
    return;
  }
  *(char *)(param_1 + (long)_networkSpeedVisible) = (char)param_3;
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_speedBand),param_2,param_3 ^ 1);
  objcMsg_setHidden_(*(undefined8 *)(param_1 + (long)_speedLabel),extraout_x1,param_3 ^ 1);
  objcMsg_setNeedsLayout(param_1);
  return;
}

/* ---- 0x110e8  -_DIBubbleView_setSystemToolsMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setSystemToolsMask__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  if (*(ulong *)(param_1 + (long)_systemToolsMask) == (param_3 & 0xffc)) {
    return;
  }
  *(unsigned_long_long *)(param_1 + (long)_systemToolsMask) = param_3 & 0xffc;
  objcMsg_applyMask_(*(undefined8 *)(param_1 + (long)_systemToolsCard));
  objcMsg_setNeedsLayout(param_1);
  return;
}

/* ---- 0x11140  -_DIBubbleView_updateSystemSnapshot:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_updateSystemSnapshot__(ID param_1,SEL param_2,ID param_3)

{
  int iVar1;
  long lVar2;
  
  iVar1 = objcMsg_updateSnapshot_(*(undefined8 *)(param_1 + (long)_systemToolsCard));
  if (iVar1 != 0) {
    objcMsg_setNeedsLayout(param_1);
    objcMsg_onPreferredSizeChanged(param_1);
    lVar2 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar2 != 0) {
      objcMsg_onPreferredSizeChanged(param_1);
      lVar2 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar2 + 0x10))();
      _objc_release(lVar2);
      return;
    }
  }
  return;
}

/* ---- 0x111c0  -_DIBubbleView_holidayRowsForCountdowns:loading:_ ---- */
/* Function Stack Size: 0x1c bytes */

unsigned_long_long
DIBubbleView::__DIBubbleView_holidayRowsForCountdowns_loading__
          (ID param_1,SEL param_2,ID param_3,bool param_4)

{
  undefined8 uVar1;
  long lVar2;
  ulong uVar3;
  unsigned_long_long uVar4;
  
  uVar4 = (unsigned_long_long)param_4;
  uVar1 = _objc_retain(param_3);
  lVar2 = objcMsg_count();
  if (lVar2 != 0) {
    uVar3 = objcMsg_count(uVar1);
    uVar4 = 1;
    if (2 < uVar3) {
      uVar4 = 2;
    }
  }
  _objc_release(uVar1);
  return uVar4;
}

/* ---- 0x11218  -_DIBubbleView_refreshHolidayRows_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIBubbleView::__DIBubbleView_refreshHolidayRows_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  long lVar2;
  undefined auVar3 [16];
  
  objcMsg_holidayCountdowns();
  uVar1 = _objc_retainAutoreleasedReturnValue();
  auVar3 = objcMsg_holidayLoading(param_1);
  lVar2 = objcMsg_holidayRowsForCountdowns_loading_(param_1,auVar3._8_8_,uVar1,auVar3._0_8_);
  _objc_release(uVar1);
  auVar3 = objcMsg_holidayRowCount(param_1);
  if (lVar2 == auVar3._0_8_) {
    return;
  }
  objcMsg_setHolidayRowCount_(param_1,auVar3._8_8_,lVar2);
  objcMsg_setNeedsLayout(param_1);
  return;
}

/* ---- 0x112a0  -_DIBubbleView_updateHolidayCountdowns:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_updateHolidayCountdowns__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  undefined auVar3 [16];
  
  auVar3 = _objc_retain(param_3);
  uVar1 = auVar3._0_8_;
  objcMsg_setHolidayCountdowns_(param_1,auVar3._8_8_,uVar1);
  objcMsg_holidayPill(param_1);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  auVar3 = objcMsg_holidayLoading(param_1);
  objcMsg_setCountdowns_loading_(uVar2,auVar3._8_8_,uVar1,auVar3._0_8_);
  _objc_release(uVar1);
  _objc_release(uVar2);
  objcMsg_refreshHolidayRows(param_1);
  return;
}

/* ---- 0x1131c  -_DIBubbleView_setHolidayLoading:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIBubbleView::__DIBubbleView_setHolidayLoading__(ID param_1,SEL param_2,bool param_3)

{
  undefined8 uVar1;
  undefined auVar2 [16];
  
  if (*(byte *)(param_1 + (long)_holidayLoading) == param_3) {
    return;
  }
  *(char *)(param_1 + (long)_holidayLoading) = (char)param_3;
  objcMsg_holidayPill();
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_holidayCountdowns(param_1);
  auVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setCountdowns_loading_(uVar1,auVar2._8_8_,auVar2._0_8_,param_3);
  _objc_release(auVar2._0_8_);
  _objc_release(uVar1);
  objcMsg_refreshHolidayRows(param_1);
  return;
}

/* ---- 0x113b4  -_DIBubbleView_refreshAQIBadgeVisibility_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIBubbleView::__DIBubbleView_refreshAQIBadgeVisibility_(ID param_1,SEL param_2)

{
  bool bVar1;
  int iVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  long lVar5;
  undefined auVar6 [16];
  
  iVar2 = objcMsg_weatherVisible();
  if (iVar2 == 0) {
    bVar1 = true;
  }
  else {
    objcMsg_weatherAQILabel(param_1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_text();
    uVar4 = _objc_retainAutoreleasedReturnValue();
    lVar5 = objcMsg_length();
    bVar1 = lVar5 == 0;
    _objc_release(uVar4);
    _objc_release(uVar3);
  }
  objcMsg_aqiBadgeView(param_1);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar6._0_8_,auVar6._8_8_,bVar1);
  _objc_release(auVar6._0_8_);
  objcMsg_aqiDotView(param_1);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar6._0_8_,auVar6._8_8_,bVar1);
  _objc_release(auVar6._0_8_);
  objcMsg_weatherAQILabel(param_1);
  auVar6 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar6._0_8_,auVar6._8_8_,bVar1);
  _objc_release(auVar6._0_8_);
  return;
}

/* ---- 0x11490  -_DIBubbleView_setForecastStripVisible:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIBubbleView::__DIBubbleView_setForecastStripVisible__(ID param_1,SEL param_2,bool param_3)

{
  undefined8 uVar1;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  undefined8 uVar2;
  undefined8 extraout_x1_07;
  undefined8 extraout_x1_08;
  long lVar3;
  long lVar4;
  undefined auVar5 [16];
  undefined8 local_420;
  long lStack_418;
  long *local_410;
  undefined8 uStack_408;
  undefined8 local_400;
  undefined8 uStack_3f8;
  undefined8 uStack_3f0;
  undefined8 uStack_3e8;
  undefined8 local_3e0;
  long lStack_3d8;
  long *local_3d0;
  undefined8 uStack_3c8;
  undefined8 local_3c0;
  undefined8 uStack_3b8;
  undefined8 uStack_3b0;
  undefined8 uStack_3a8;
  undefined8 local_3a0;
  long lStack_398;
  long *local_390;
  undefined8 uStack_388;
  undefined8 local_380;
  undefined8 uStack_378;
  undefined8 uStack_370;
  undefined8 uStack_368;
  undefined8 local_360;
  long lStack_358;
  long *local_350;
  undefined8 uStack_348;
  undefined8 local_340;
  undefined8 uStack_338;
  undefined8 uStack_330;
  undefined8 uStack_328;
  undefined8 local_320;
  long lStack_318;
  long *local_310;
  undefined8 uStack_308;
  undefined8 local_300;
  undefined8 uStack_2f8;
  undefined8 uStack_2f0;
  undefined8 uStack_2e8;
  undefined auStack_2d8 [128];
  undefined auStack_258 [128];
  undefined auStack_1d8 [128];
  undefined auStack_158 [128];
  undefined auStack_d8 [128];
  long local_58;
  
  local_58 = *(long *)PTR____stack_chk_guard_00050260;
  lStack_318 = 0;
  local_320 = 0;
  uStack_308 = 0;
  local_310 = (long *)0x0;
  uStack_2f8 = 0;
  local_300 = 0;
  uStack_2e8 = 0;
  uStack_2f0 = 0;
  auVar5 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayLabels));
  uVar1 = auVar5._0_8_;
  auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar5._8_8_,&local_320,auStack_d8,0x10);
  if (auVar5._0_8_ != 0) {
    lVar3 = *local_310;
    do {
      uVar2 = auVar5._8_8_;
      lVar4 = 0;
      do {
        if (*local_310 != lVar3) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1;
        }
        objcMsg_setHidden_(*(undefined8 *)(lStack_318 + lVar4 * 8),uVar2,param_3 ^ 1);
        lVar4 = lVar4 + 1;
        uVar2 = extraout_x1_00;
      } while (auVar5._0_8_ != lVar4);
      auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_00,&local_320,auStack_d8,0x10);
    } while (auVar5._0_8_ != 0);
  }
  _objc_release(uVar1);
  uStack_338 = 0;
  local_340 = 0;
  uStack_328 = 0;
  uStack_330 = 0;
  lStack_358 = 0;
  local_360 = 0;
  uStack_348 = 0;
  local_350 = (long *)0x0;
  auVar5 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayIcons));
  uVar1 = auVar5._0_8_;
  auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar5._8_8_,&local_360,auStack_158,0x10);
  if (auVar5._0_8_ != 0) {
    lVar3 = *local_350;
    do {
      uVar2 = auVar5._8_8_;
      lVar4 = 0;
      do {
        if (*local_350 != lVar3) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1_01;
        }
        objcMsg_setHidden_(*(undefined8 *)(lStack_358 + lVar4 * 8),uVar2,param_3 ^ 1);
        lVar4 = lVar4 + 1;
        uVar2 = extraout_x1_02;
      } while (auVar5._0_8_ != lVar4);
      auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_02,&local_360,auStack_158,0x10);
    } while (auVar5._0_8_ != 0);
  }
  _objc_release(uVar1);
  uStack_378 = 0;
  local_380 = 0;
  uStack_368 = 0;
  uStack_370 = 0;
  lStack_398 = 0;
  local_3a0 = 0;
  uStack_388 = 0;
  local_390 = (long *)0x0;
  auVar5 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayLowLabels));
  uVar1 = auVar5._0_8_;
  auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar5._8_8_,&local_3a0,auStack_1d8,0x10);
  if (auVar5._0_8_ != 0) {
    lVar3 = *local_390;
    do {
      uVar2 = auVar5._8_8_;
      lVar4 = 0;
      do {
        if (*local_390 != lVar3) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1_03;
        }
        objcMsg_setHidden_(*(undefined8 *)(lStack_398 + lVar4 * 8),uVar2,param_3 ^ 1);
        lVar4 = lVar4 + 1;
        uVar2 = extraout_x1_04;
      } while (auVar5._0_8_ != lVar4);
      auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_04,&local_3a0,auStack_1d8,0x10);
    } while (auVar5._0_8_ != 0);
  }
  _objc_release(uVar1);
  uStack_3b8 = 0;
  local_3c0 = 0;
  uStack_3a8 = 0;
  uStack_3b0 = 0;
  lStack_3d8 = 0;
  local_3e0 = 0;
  uStack_3c8 = 0;
  local_3d0 = (long *)0x0;
  auVar5 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayHighLabels));
  uVar1 = auVar5._0_8_;
  auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar5._8_8_,&local_3e0,auStack_258,0x10);
  if (auVar5._0_8_ != 0) {
    lVar3 = *local_3d0;
    do {
      uVar2 = auVar5._8_8_;
      lVar4 = 0;
      do {
        if (*local_3d0 != lVar3) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1_05;
        }
        objcMsg_setHidden_(*(undefined8 *)(lStack_3d8 + lVar4 * 8),uVar2,param_3 ^ 1);
        lVar4 = lVar4 + 1;
        uVar2 = extraout_x1_06;
      } while (auVar5._0_8_ != lVar4);
      auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_06,&local_3e0,auStack_258,0x10);
    } while (auVar5._0_8_ != 0);
  }
  _objc_release(uVar1);
  uStack_3f8 = 0;
  local_400 = 0;
  uStack_3e8 = 0;
  uStack_3f0 = 0;
  lStack_418 = 0;
  local_420 = 0;
  uStack_408 = 0;
  local_410 = (long *)0x0;
  auVar5 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayBars));
  uVar1 = auVar5._0_8_;
  auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,auVar5._8_8_,&local_420,auStack_2d8,0x10);
  if (auVar5._0_8_ != 0) {
    lVar3 = *local_410;
    do {
      uVar2 = auVar5._8_8_;
      lVar4 = 0;
      do {
        if (*local_410 != lVar3) {
          _objc_enumerationMutation(uVar1);
          uVar2 = extraout_x1_07;
        }
        objcMsg_setHidden_(*(undefined8 *)(lStack_418 + lVar4 * 8),uVar2,param_3 ^ 1);
        lVar4 = lVar4 + 1;
        uVar2 = extraout_x1_08;
      } while (auVar5._0_8_ != lVar4);
      auVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar1,extraout_x1_08,&local_420,auStack_2d8,0x10);
    } while (auVar5._0_8_ != 0);
  }
  _objc_release(uVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_58) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x1181c  -_DIBubbleView_updateWeatherSnapshot:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_updateWeatherSnapshot__(ID param_1,SEL param_2,ID param_3)

{
  cfstringStruct *pcVar1;
  int iVar2;
  long lVar3;
  undefined8 uVar4;
  long lVar5;
  long lVar6;
  ulong uVar7;
  undefined8 uVar8;
  cfstringStruct *pcVar9;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  undefined8 extraout_x1_06;
  ulong uVar10;
  undefined auVar11 [16];
  undefined auVar12 [16];
  undefined auVar13 [16];
  
  lVar3 = _objc_retain(param_3);
  if ((lVar3 == 0) || (iVar2 = objcMsg_hasData(lVar3), iVar2 == 0)) {
    objcMsg_statusText(lVar3);
    pcVar9 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
    pcVar1 = &cf__YlR__N_;
    if (pcVar9 != (cfstringStruct *)0x0) {
      pcVar1 = pcVar9;
    }
    uVar8 = _objc_retain(pcVar1);
    _objc_release(pcVar9);
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTextAlignment_(auVar11._0_8_,auVar11._8_8_,1);
    _objc_release(auVar11._0_8_);
    objcMsg_systemFontOfSize_weight_(0x402e000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
                 &_OBJC_CLASS___UIFont);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFont_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTextColor_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar8);
    _objc_release(auVar11._0_8_);
    objcMsg_weatherDescLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_weatherRangeLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_setRawWeatherIcon_(param_1,extraout_x1_00,0);
    objcMsg_weatherIconView(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setImage_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_weatherUpdateLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_weatherAQILabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_weatherTrendLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_cityLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_refreshAQIBadgeVisibility(param_1);
    objcMsg_setDailyForecasts_(param_1,extraout_x1_01,0);
    lVar5 = 0;
    lVar6 = (long)_dayLabels;
    uVar4 = extraout_x1_02;
    do {
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar6),uVar4,lVar5);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
      _objc_release(auVar11._0_8_);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayIcons),extraout_x1_03,lVar5);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setImage_(auVar11._0_8_,auVar11._8_8_,0);
      _objc_release(auVar11._0_8_);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayLowLabels),extraout_x1_04,lVar5);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
      _objc_release(auVar11._0_8_);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayHighLabels),extraout_x1_05,lVar5);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
      _objc_release(auVar11._0_8_);
      lVar5 = lVar5 + 1;
      uVar4 = extraout_x1_06;
    } while (lVar5 != 3);
    objcMsg_setWeatherHasData_(param_1,extraout_x1_06,0);
  }
  else {
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTextAlignment_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_systemFontOfSize_weight_(0x4034000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
                 &_OBJC_CLASS___UIFont);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFont_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_labelColor(&_OBJC_CLASS___UIColor);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setTextColor_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_currentTempText(lVar3);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherMainLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_conditionText(lVar3);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherDescLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_conditionIcon(lVar3);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setRawWeatherIcon_(param_1,auVar11._8_8_,auVar11._0_8_);
    _objc_release(auVar11._0_8_);
    _DIWeatherCity();
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_cityLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_highLowText(lVar3);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherRangeLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_weatherUpdateLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,0);
    _objc_release(auVar11._0_8_);
    objcMsg_updatedAt(lVar3);
    lVar5 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar5 != 0) {
      if (DAT_00066278 != -1) {
        _dispatch_once(&DAT_00066278,&PTR___NSConcreteGlobalBlock_00050980);
      }
      uVar4 = DAT_00066270;
      objcMsg_updatedAt(lVar3);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringFromDate_(uVar4,auVar11._8_8_,auVar11._0_8_);
      auVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar12._8_8_,&cf__);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_weatherUpdateLabel(param_1);
      auVar13 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar13._0_8_,auVar13._8_8_,uVar4);
      _objc_release(auVar13._0_8_);
      _objc_release(uVar4);
      _objc_release(auVar12._0_8_);
      _objc_release(auVar11._0_8_);
    }
    objcMsg_aqiText(lVar3);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherAQILabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_aqiColor(lVar3);
    lVar6 = _objc_retainAutoreleasedReturnValue();
    lVar5 = lVar6;
    if (lVar6 == 0) {
      objcMsg_systemGreenColor(&_OBJC_CLASS___UIColor);
      lVar5 = _objc_retainAutoreleasedReturnValue();
    }
    objcMsg_aqiDotView(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setBackgroundColor_(auVar11._0_8_,auVar11._8_8_,lVar5);
    _objc_release(auVar11._0_8_);
    if (lVar6 == 0) {
      _objc_release(lVar5);
    }
    _objc_release(lVar6);
    objcMsg_trendText(lVar3);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_weatherTrendLabel(param_1);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setText_(auVar11._0_8_,auVar11._8_8_,uVar4);
    _objc_release(auVar11._0_8_);
    _objc_release(uVar4);
    objcMsg_refreshAQIBadgeVisibility(param_1);
    objcMsg_dailyForecasts(lVar3);
    auVar11 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setDailyForecasts_(param_1,auVar11._8_8_,auVar11._0_8_);
    _objc_release(auVar11._0_8_);
    uVar10 = 0;
    do {
      objcMsg_dailyForecasts(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      uVar7 = objcMsg_count();
      if (uVar10 < uVar7) {
        objcMsg_dailyForecasts(param_1);
        auVar11 = _objc_retainAutoreleasedReturnValue();
        objcMsg_objectAtIndexedSubscript_(auVar11._0_8_,auVar11._8_8_,uVar10);
        uVar8 = _objc_retainAutoreleasedReturnValue();
        _objc_release(auVar11._0_8_);
      }
      else {
        uVar8 = 0;
      }
      _objc_release(uVar4);
      objcMsg_weekday(uVar8);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayLabels),auVar11._8_8_,uVar10);
      auVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar12._0_8_,auVar12._8_8_,auVar11._0_8_);
      _objc_release(auVar12._0_8_);
      _objc_release(auVar11._0_8_);
      objcMsg_lowText(uVar8);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayLowLabels),auVar11._8_8_,uVar10);
      auVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar12._0_8_,auVar12._8_8_,auVar11._0_8_);
      _objc_release(auVar12._0_8_);
      _objc_release(auVar11._0_8_);
      objcMsg_highText(uVar8);
      auVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayHighLabels),auVar11._8_8_,uVar10);
      auVar12 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setText_(auVar12._0_8_,auVar12._8_8_,auVar11._0_8_);
      _objc_release(auVar12._0_8_);
      _objc_release(auVar11._0_8_);
      _objc_release(uVar8);
      uVar10 = uVar10 + 1;
    } while (uVar10 != 3);
    objcMsg_setWeatherHasData_(param_1,extraout_x1,1);
    objcMsg_traitCollection(param_1);
    uVar8 = _objc_retainAutoreleasedReturnValue();
    auVar11 = objcMsg_userInterfaceStyle();
    objcMsg_refreshWeatherIconShadowsForDark_(param_1,auVar11._8_8_,auVar11._0_8_ == 2);
  }
  _objc_release(uVar8);
  objcMsg_setNeedsLayout(param_1);
  _objc_release(lVar3);
  return;
}

/* ---- 0x1216c  -_DIBubbleView_updateDateLine:timeLine:uploadLine:downloadLine:_ ---- */
/* Function Stack Size: 0x30 bytes */

void DIBubbleView::__DIBubbleView_updateDateLine_timeLine_uploadLine_downloadLine__
               (ID param_1,SEL param_2,ID param_3,ID param_4,ID param_5,ID param_6)

{
  cfstringStruct *pcVar1;
  cfstringStruct *pcVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  long lVar5;
  cfstringStruct *pcVar6;
  ulong uVar7;
  long lVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  undefined8 uVar11;
  cfstringStruct *pcVar12;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar13;
  undefined8 uVar14;
  undefined8 uVar15;
  undefined8 uVar16;
  undefined8 uVar17;
  undefined auVar18 [16];
  undefined auVar19 [16];
  undefined auVar20 [16];
  undefined auVar21 [16];
  undefined8 local_1e0;
  undefined8 local_1d8;
  undefined8 uStack_1d0;
  undefined8 local_1c8;
  undefined8 local_1c0;
  undefined8 local_1b8;
  undefined8 local_1b0;
  undefined8 local_1a8;
  undefined8 local_1a0;
  undefined **ppuStack_198;
  undefined8 local_190;
  undefined8 local_188;
  undefined8 local_180;
  undefined8 local_178;
  undefined8 local_170;
  undefined **ppuStack_168;
  undefined8 local_160;
  undefined8 local_158;
  undefined8 local_150;
  undefined8 local_148;
  undefined8 local_140;
  undefined8 local_138;
  undefined8 uStack_130;
  undefined8 local_128;
  undefined8 local_120;
  undefined8 local_118;
  undefined8 local_110;
  undefined8 local_108;
  undefined8 local_100;
  undefined8 local_f8;
  undefined8 uStack_f0;
  undefined8 local_e8;
  undefined8 local_e0;
  undefined8 local_d8;
  undefined8 uStack_d0;
  undefined8 local_c8;
  undefined8 local_c0;
  undefined8 local_b8;
  undefined8 uStack_b0;
  undefined8 local_a8;
  undefined8 local_a0;
  undefined8 local_98;
  undefined8 local_90;
  undefined8 local_88;
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  pcVar1 = (cfstringStruct *)_objc_retain(param_3);
  pcVar2 = (cfstringStruct *)_objc_retain(param_4);
  uVar3 = _objc_retain(param_5);
  uVar4 = _objc_retain(param_6);
  auVar18 = objcMsg_copy(pcVar2);
  objcMsg_setLastTimeLine_(param_1,auVar18._8_8_,auVar18._0_8_);
  _objc_release(auVar18._0_8_);
  lVar5 = objcMsg_headerStyle(param_1);
  objcMsg_lastDateLine(param_1);
  pcVar6 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
  pcVar12 = pcVar1;
  if (pcVar6 == pcVar1) {
LAB_000129d0:
    _objc_release(pcVar12);
  }
  else {
    objcMsg_lastDateLine(param_1);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    uVar7 = objcMsg_isEqualToString_(pcVar1,auVar18._8_8_,auVar18._0_8_);
    _objc_release(auVar18._0_8_);
    _objc_release(pcVar6);
    if ((uVar7 & 1) == 0) {
      auVar18 = objcMsg_copy(pcVar1);
      objcMsg_setLastDateLine_(param_1,auVar18._8_8_,auVar18._0_8_);
      _objc_release(auVar18._0_8_);
      pcVar12 = &cf___;
      if (pcVar1 != (cfstringStruct *)0x0) {
        pcVar12 = pcVar1;
      }
      auVar18 = _objc_retain(pcVar12);
      auVar19 = objcMsg_rangeOfString_options_(pcVar1,auVar18._8_8_,&cf_space_s_,4);
      uVar7 = auVar19._8_8_;
      lVar8 = auVar19._0_8_;
      if (lVar8 == 0x7fffffffffffffff) {
        auVar19._8_8_ = 0;
        auVar19._0_8_ = uVar7;
        auVar19 = auVar19 << 0x40;
        uVar15 = auVar18._0_8_;
      }
      else {
        objcMsg_substringToIndex_(pcVar1,uVar7,lVar8);
        uVar15 = _objc_retainAutoreleasedReturnValue();
        _objc_release(auVar18._0_8_);
        objcMsg_substringFromIndex_(pcVar1,extraout_x1,lVar8 + uVar7);
        auVar19 = _objc_retainAutoreleasedReturnValue();
      }
      objcMsg_setLastLunar_(param_1,auVar19._8_8_,auVar19._0_8_);
      auVar18 = _objc_retain(uVar15);
      pcVar12 = auVar18._0_8_;
      auVar18 = objcMsg_rangeOfString_options_(pcVar12,auVar18._8_8_,&cf_space_s_,4);
      lVar8 = auVar18._0_8_;
      if (lVar8 == 0x7fffffffffffffff) {
        uVar15 = 0;
        pcVar6 = pcVar12;
      }
      else {
        objcMsg_substringToIndex_(pcVar12,auVar18._8_8_,lVar8);
        pcVar6 = (cfstringStruct *)_objc_retainAutoreleasedReturnValue();
        _objc_release(pcVar12);
        objcMsg_substringFromIndex_(pcVar12,extraout_x1_00,lVar8 + auVar18._8_8_);
        uVar15 = _objc_retainAutoreleasedReturnValue();
      }
      lVar8 = objcMsg_length(pcVar6);
      if (lVar8 == 0) {
        objcMsg_dateLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setAttributedText_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
      }
      else {
        uVar9 = _objc_alloc(&_OBJC_CLASS___NSMutableAttributedString);
        uVar13 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
        if (lVar5 == 1) {
          uVar16 = *(undefined8 *)PTR__UIFontWeightRegular_00050218;
          local_a0 = uVar13;
          objcMsg_systemFontOfSize_weight_(0x4027000000000000,uVar16,&_OBJC_CLASS___UIFont);
          uVar10 = _objc_retainAutoreleasedReturnValue();
          uVar14 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
          local_98 = uVar14;
          local_90 = uVar10;
          objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
          auVar18 = _objc_retainAutoreleasedReturnValue();
          local_88 = auVar18._0_8_;
          objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&local_90,&local_a0,2);
          auVar20 = _objc_retainAutoreleasedReturnValue();
          uVar9 = objcMsg_initWithString_attributes_(uVar9,auVar20._8_8_,pcVar6,auVar20._0_8_);
          _objc_release(auVar20._0_8_);
          _objc_release(auVar18._0_8_);
          _objc_release(uVar10);
          lVar8 = objcMsg_length(uVar15);
          if (lVar8 != 0) {
            auVar18 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar18._8_8_,&cf___);
            uVar10 = _objc_retainAutoreleasedReturnValue();
            local_c0 = uVar13;
            objcMsg_systemFontOfSize_weight_(0x4027000000000000,uVar16,&_OBJC_CLASS___UIFont);
            uVar11 = _objc_retainAutoreleasedReturnValue();
            local_b8 = uVar14;
            uStack_b0 = uVar11;
            objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
            auVar20 = _objc_retainAutoreleasedReturnValue();
            local_a8 = auVar20._0_8_;
            objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar20._8_8_,&uStack_b0,&local_c0,2);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            auVar18 = objcMsg_initWithString_attributes_(auVar18._0_8_,auVar21._8_8_,uVar10,auVar21._0_8_);
            objcMsg_appendAttributedString_(uVar9,auVar18._8_8_,auVar18._0_8_);
            _objc_release(auVar18._0_8_);
            _objc_release(auVar21._0_8_);
            _objc_release(auVar20._0_8_);
            _objc_release(uVar11);
            _objc_release(uVar10);
          }
          objcMsg_lastLunar(param_1);
          uVar10 = _objc_retainAutoreleasedReturnValue();
          lVar8 = objcMsg_length();
          _objc_release(uVar10);
          if (lVar8 != 0) {
            uVar10 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
            local_e0 = uVar13;
            objcMsg_systemFontOfSize_weight_(0x4027000000000000,uVar16,&_OBJC_CLASS___UIFont);
            uVar11 = _objc_retainAutoreleasedReturnValue();
            local_d8 = uVar14;
            uStack_d0 = uVar11;
            objcMsg_tertiaryLabelColor(&_OBJC_CLASS___UIColor);
            auVar18 = _objc_retainAutoreleasedReturnValue();
            local_c8 = auVar18._0_8_;
            objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&uStack_d0,&local_e0,2);
            auVar20 = _objc_retainAutoreleasedReturnValue();
            auVar21 = objcMsg_initWithString_attributes_(uVar10,auVar20._8_8_,&cf_space_s_,auVar20._0_8_);
            objcMsg_appendAttributedString_(uVar9,auVar21._8_8_,auVar21._0_8_);
            _objc_release(auVar21._0_8_);
            _objc_release(auVar20._0_8_);
            _objc_release(auVar18._0_8_);
            _objc_release(uVar11);
            uVar10 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
            objcMsg_lastLunar(param_1);
            uVar11 = _objc_retainAutoreleasedReturnValue();
            local_100 = uVar13;
            objcMsg_systemFontOfSize_weight_(0x4027000000000000,uVar16,&_OBJC_CLASS___UIFont);
            uVar13 = _objc_retainAutoreleasedReturnValue();
            local_f8 = uVar14;
            uStack_f0 = uVar13;
            objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
            auVar18 = _objc_retainAutoreleasedReturnValue();
            local_e8 = auVar18._0_8_;
            objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&uStack_f0,&local_100,2);
            auVar20 = _objc_retainAutoreleasedReturnValue();
            auVar21 = objcMsg_initWithString_attributes_(uVar10,auVar20._8_8_,uVar11,auVar20._0_8_);
            objcMsg_appendAttributedString_(uVar9,auVar21._8_8_,auVar21._0_8_);
            _objc_release(auVar21._0_8_);
            _objc_release(auVar20._0_8_);
            _objc_release(auVar18._0_8_);
            _objc_release(uVar13);
            _objc_release(uVar11);
          }
          objcMsg_dateLabel(param_1);
          auVar18 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setAttributedText_(auVar18._0_8_,auVar18._8_8_,uVar9);
          _objc_release(auVar18._0_8_);
          _objc_release(uVar9);
        }
        else {
          local_120 = uVar13;
          objcMsg_systemFontOfSize_weight_(0x402c000000000000,*(undefined8 *)PTR__UIFontWeightBold_00050208,
                       &_OBJC_CLASS___UIFont);
          uVar10 = _objc_retainAutoreleasedReturnValue();
          uVar14 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
          local_118 = uVar14;
          local_110 = uVar10;
          objcMsg_labelColor(&_OBJC_CLASS___UIColor);
          auVar18 = _objc_retainAutoreleasedReturnValue();
          local_108 = auVar18._0_8_;
          objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&local_110,&local_120,2);
          auVar20 = _objc_retainAutoreleasedReturnValue();
          uVar9 = objcMsg_initWithString_attributes_(uVar9,auVar20._8_8_,pcVar6,auVar20._0_8_);
          _objc_release(auVar20._0_8_);
          _objc_release(auVar18._0_8_);
          _objc_release(uVar10);
          lVar8 = objcMsg_length(uVar15);
          if (lVar8 != 0) {
            auVar18 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
            objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,auVar18._8_8_,&cf___);
            uVar10 = _objc_retainAutoreleasedReturnValue();
            local_140 = uVar13;
            objcMsg_systemFontOfSize_weight_(0x402c000000000000,*(undefined8 *)PTR__UIFontWeightMedium_00050210,
                         &_OBJC_CLASS___UIFont);
            uVar13 = _objc_retainAutoreleasedReturnValue();
            local_138 = uVar14;
            uStack_130 = uVar13;
            objcMsg_labelColor(&_OBJC_CLASS___UIColor);
            auVar20 = _objc_retainAutoreleasedReturnValue();
            local_128 = auVar20._0_8_;
            objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar20._8_8_,&uStack_130,&local_140,2);
            auVar21 = _objc_retainAutoreleasedReturnValue();
            auVar18 = objcMsg_initWithString_attributes_(auVar18._0_8_,auVar21._8_8_,uVar10,auVar21._0_8_);
            objcMsg_appendAttributedString_(uVar9,auVar18._8_8_,auVar18._0_8_);
            _objc_release(auVar18._0_8_);
            _objc_release(auVar21._0_8_);
            _objc_release(auVar20._0_8_);
            _objc_release(uVar13);
            _objc_release(uVar10);
          }
          objcMsg_dateLabel(param_1);
          auVar18 = _objc_retainAutoreleasedReturnValue();
          objcMsg_setAttributedText_(auVar18._0_8_,auVar18._8_8_,uVar9);
          _objc_release(auVar18._0_8_);
          _objc_release(uVar9);
        }
      }
      _objc_release(uVar15);
      _objc_release(pcVar6);
      _objc_release(auVar19._0_8_);
      goto LAB_000129d0;
    }
  }
  pcVar12 = &cf___;
  if (pcVar2 != (cfstringStruct *)0x0) {
    pcVar12 = pcVar2;
  }
  uVar15 = _objc_retain(pcVar12);
  if (lVar5 == 1) {
    uVar10 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
    local_160 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
    objcMsg_monospacedDigitSystemFontOfSize_weight_(0x4030000000000000,*(undefined8 *)PTR__UIFontWeightSemibold_00050220,
                 &_OBJC_CLASS___UIFont);
    uVar9 = _objc_retainAutoreleasedReturnValue();
    local_158 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
    local_150 = uVar9;
    objcMsg_labelColor(&_OBJC_CLASS___UIColor);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    uVar13 = auVar18._0_8_;
    local_148 = uVar13;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&local_150,&local_160,2);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    uVar10 = objcMsg_initWithString_attributes_(uVar10,auVar18._8_8_,uVar15,auVar18._0_8_);
    objcMsg_timeLabel(param_1);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setAttributedText_(auVar19._0_8_,auVar19._8_8_,uVar10);
    _objc_release(auVar19._0_8_);
    _objc_release(uVar10);
    _objc_release(auVar18._0_8_);
  }
  else {
    uVar9 = _objc_alloc(&_OBJC_CLASS___NSMutableAttributedString);
    uVar16 = *(undefined8 *)PTR__NSFontAttributeName_00050190;
    local_190 = uVar16;
    objcMsg_monospacedDigitSystemFontOfSize_weight_(0x402a000000000000,*(undefined8 *)PTR__UIFontWeightSemibold_00050220,
                 &_OBJC_CLASS___UIFont);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    uVar14 = *(undefined8 *)PTR__NSForegroundColorAttributeName_00050198;
    local_188 = uVar14;
    local_178 = uVar13;
    objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    uVar10 = *(undefined8 *)PTR__NSBaselineOffsetAttributeName_00050148;
    ppuStack_168 = &PTR__OBJC_CLASS___NSConstantDoubleNumber_0005f520;
    local_180 = uVar10;
    local_170 = auVar18._0_8_;
    objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&local_178,&local_190,3);
    auVar19 = _objc_retainAutoreleasedReturnValue();
    uVar9 = objcMsg_initWithString_attributes_(uVar9,auVar19._8_8_,uVar15,auVar19._0_8_);
    _objc_release(auVar19._0_8_);
    _objc_release(auVar18._0_8_);
    _objc_release(uVar13);
    objcMsg_lastLunar(param_1);
    uVar13 = _objc_retainAutoreleasedReturnValue();
    lVar5 = objcMsg_length();
    _objc_release(uVar13);
    if (lVar5 != 0) {
      uVar13 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
      uVar17 = *(undefined8 *)PTR__UIFontWeightRegular_00050218;
      local_1c0 = uVar16;
      objcMsg_systemFontOfSize_weight_(0x4027000000000000,uVar17,&_OBJC_CLASS___UIFont);
      uVar11 = _objc_retainAutoreleasedReturnValue();
      local_1b8 = uVar14;
      local_1a8 = uVar11;
      objcMsg_tertiaryLabelColor(&_OBJC_CLASS___UIColor);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      ppuStack_198 = &PTR__OBJC_CLASS___NSConstantDoubleNumber_0005f530;
      local_1b0 = uVar10;
      local_1a0 = auVar18._0_8_;
      objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&local_1a8,&local_1c0,3);
      auVar19 = _objc_retainAutoreleasedReturnValue();
      auVar20 = objcMsg_initWithString_attributes_(uVar13,auVar19._8_8_,&cf_space_s_,auVar19._0_8_);
      objcMsg_appendAttributedString_(uVar9,auVar20._8_8_,auVar20._0_8_);
      _objc_release(auVar20._0_8_);
      _objc_release(auVar19._0_8_);
      _objc_release(auVar18._0_8_);
      _objc_release(uVar11);
      uVar13 = _objc_alloc(&_OBJC_CLASS___NSAttributedString);
      objcMsg_lastLunar(param_1);
      uVar10 = _objc_retainAutoreleasedReturnValue();
      local_1e0 = uVar16;
      objcMsg_systemFontOfSize_weight_(0x4027000000000000,uVar17,&_OBJC_CLASS___UIFont);
      uVar16 = _objc_retainAutoreleasedReturnValue();
      local_1d8 = uVar14;
      uStack_1d0 = uVar16;
      objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      local_1c8 = auVar18._0_8_;
      objcMsg_dictionaryWithObjects_forKeys_count_(&_OBJC_CLASS___NSDictionary,auVar18._8_8_,&uStack_1d0,&local_1e0,2);
      auVar19 = _objc_retainAutoreleasedReturnValue();
      auVar20 = objcMsg_initWithString_attributes_(uVar13,auVar19._8_8_,uVar10,auVar19._0_8_);
      objcMsg_appendAttributedString_(uVar9,auVar20._8_8_,auVar20._0_8_);
      _objc_release(auVar20._0_8_);
      _objc_release(auVar19._0_8_);
      _objc_release(auVar18._0_8_);
      _objc_release(uVar16);
      _objc_release(uVar10);
    }
    objcMsg_timeLabel(param_1);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    uVar13 = auVar18._0_8_;
    objcMsg_setAttributedText_(uVar13,auVar18._8_8_,uVar9);
  }
  _objc_release(uVar13);
  _objc_release(uVar9);
  auVar18 = objcMsg_length(uVar3);
  uVar9 = auVar18._8_8_;
  if (auVar18._0_8_ == 0) {
    auVar18 = objcMsg_length(uVar4);
    uVar9 = auVar18._8_8_;
    if (auVar18._0_8_ == 0) goto LAB_00012e28;
  }
  objcMsg_stringWithFormat_(&_OBJC_CLASS___NSString,uVar9,&cf_____);
  uVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_speedLabel(param_1);
  auVar18 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setText_(auVar18._0_8_,auVar18._8_8_,uVar9);
  _objc_release(auVar18._0_8_);
  _objc_release(uVar9);
LAB_00012e28:
  _objc_release(uVar15);
  _objc_release(uVar4);
  _objc_release(uVar3);
  _objc_release(pcVar2);
  _objc_release(pcVar1);
  if (*(long *)PTR____stack_chk_guard_00050260 != local_80) {
                    /* WARNING: Subroutine does not return */
    ___stack_chk_fail();
  }
  return;
}

/* ---- 0x12e90  -_DIBubbleView_presentAnimated_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIBubbleView::__DIBubbleView_presentAnimated_(ID param_1,SEL param_2)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined *local_b8;
  undefined8 local_b0;
  code *local_a8;
  undefined *puStack_a0;
  ID local_98;
  undefined8 local_90;
  undefined8 uStack_88;
  undefined8 uStack_80;
  undefined8 uStack_78;
  undefined8 local_70;
  undefined8 uStack_68;
  undefined8 local_60;
  undefined8 uStack_58;
  undefined8 uStack_50;
  undefined8 uStack_48;
  undefined8 local_40;
  undefined8 uStack_38;
  
  objcMsg_setAlpha_(0);
  _CGAffineTransformMakeScale(&local_60,0x3feb851eb851eb85,0x3feb851eb851eb85);
  uStack_88 = uStack_58;
  local_90 = local_60;
  uStack_78 = uStack_48;
  uStack_80 = uStack_50;
  uStack_68 = uStack_38;
  local_70 = local_40;
  objcMsg_setTransform_(param_1,extraout_x1,&local_90);
  local_b8 = PTR___NSConcreteStackBlock_00050238;
  local_b0 = 0xc2000000;
  local_a8 = FUN_00012f9c;
  puStack_a0 = &DAT_000509a0;
  local_98 = param_1;
  uVar2 = _objc_retainBlock(&local_b8);
  iVar1 = _UIAccessibilityIsReduceMotionEnabled();
  if (iVar1 == 0) {
    objcMsg_animateWithDuration_delay_usingSpringWithDamping_initialSpringVelocity_options_animations_completion_(0x3fd47ae147ae147b,0,0x3feb851eb851eb85,0x3fe3333333333333,&_OBJC_CLASS___UIView,
                 extraout_x1_00,6,uVar2,0);
  }
  else {
    objcMsg_animateWithDuration_delay_options_animations_completion_(0x3fc1eb851eb851ec,0,&_OBJC_CLASS___UIView,extraout_x1_00,0x20006,uVar2,0);
  }
  _objc_release(uVar2);
  return;
}

/* ---- 0x12ff8  -_DIBubbleView_dismissAnimatedWithCompletion:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_dismissAnimatedWithCompletion__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  int iVar1;
  undefined8 uVar2;
  undefined8 uVar3;
  undefined auVar4 [16];
  undefined *local_90;
  undefined8 local_88;
  code *local_80;
  undefined *puStack_78;
  undefined8 local_70;
  undefined *puStack_68;
  undefined8 local_60;
  code *local_58;
  undefined *puStack_50;
  ID local_48;
  
  uVar2 = _objc_retain(param_3,param_2,param_3,param_4);
  objcMsg_swipeUpGesture(param_1);
  auVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setEnabled_(auVar4._0_8_,auVar4._8_8_,0);
  _objc_release(auVar4._0_8_);
  iVar1 = _UIAccessibilityIsReduceMotionEnabled();
  uVar3 = 0x3fb999999999999a;
  if (iVar1 == 0) {
    uVar3 = 0x3fc47ae147ae147b;
  }
  puStack_68 = PTR___NSConcreteStackBlock_00050238;
  local_60 = 0xc2000000;
  local_58 = FUN_00013108;
  puStack_50 = &DAT_000509a0;
  local_90 = PTR___NSConcreteStackBlock_00050238;
  local_88 = 0xc2000000;
  local_80 = FUN_00013168;
  puStack_78 = &DAT_000509d0;
  local_70 = uVar2;
  local_48 = param_1;
  auVar4 = _objc_retain(uVar2);
  objcMsg_animateWithDuration_delay_options_animations_completion_(uVar3,0,&_OBJC_CLASS___UIView,auVar4._8_8_,0x10004,&puStack_68,&local_90);
  _objc_release(local_70);
  _objc_release(auVar4._0_8_);
  return;
}

/* ---- 0x1317c  -_DIBubbleView_handleSwipeUp:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_handleSwipeUp__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  long lVar2;
  undefined8 extraout_x1;
  undefined auVar3 [16];
  
  uVar1 = _objc_retain(param_3);
  lVar2 = objcMsg_state();
  if (lVar2 == 3) {
    objcMsg_onSwipeUpDismiss(param_1);
    lVar2 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar2 != 0) {
      objcMsg_setEnabled_(uVar1,extraout_x1,0);
      objcMsg_onSwipeUpDismiss(param_1);
      auVar3 = _objc_retainAutoreleasedReturnValue();
      lVar2 = auVar3._0_8_;
      objcMsg_setOnSwipeUpDismiss_(param_1,auVar3._8_8_,0);
      (**(code **)(lVar2 + 0x10))(lVar2);
      _objc_release(lVar2);
    }
  }
  _objc_release(uVar1);
  return;
}

/* ---- 0x13218  -_DIBubbleView_handleBubbleTap:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_handleBubbleTap__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  long lVar2;
  undefined8 uVar3;
  ulong uVar4;
  undefined8 uVar5;
  undefined8 in_d1;
  undefined auVar6 [16];
  
  uVar1 = _objc_retain(param_3);
  lVar2 = objcMsg_state();
  if (lVar2 == 3) {
    objcMsg_systemToolsCard(param_1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    uVar4 = objcMsg_isHidden();
    _objc_release(uVar3);
    if ((uVar4 & 1) == 0) {
      objcMsg_systemToolsCard(param_1);
      auVar6 = _objc_retainAutoreleasedReturnValue();
      uVar5 = objcMsg_locationInView_(uVar1,auVar6._8_8_,auVar6._0_8_);
      _objc_release(auVar6._0_8_);
      objcMsg_systemToolsCard(param_1);
      uVar3 = _objc_retainAutoreleasedReturnValue();
      objcMsg_handleTapAtLocalPoint_(uVar5,in_d1);
      _objc_release(uVar3);
    }
  }
  _objc_release(uVar1);
  return;
}

/* ---- 0x132e0  -_DIBubbleView_applyStyleForTraitCollection:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_applyStyleForTraitCollection__(ID param_1,SEL param_2,ID param_3)

{
  int iVar1;
  long lVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  long lVar5;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 extraout_x1_01;
  undefined8 extraout_x1_02;
  undefined8 extraout_x1_03;
  undefined8 extraout_x1_04;
  undefined8 extraout_x1_05;
  long lVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  long lVar9;
  undefined8 uVar10;
  undefined4 uVar11;
  undefined auVar12 [16];
  undefined8 local_380;
  long lStack_378;
  long *local_370;
  undefined8 uStack_368;
  undefined8 local_360;
  undefined8 uStack_358;
  undefined8 uStack_350;
  undefined8 uStack_348;
  undefined8 local_340;
  long lStack_338;
  long *local_330;
  undefined8 uStack_328;
  undefined8 local_320;
  undefined8 uStack_318;
  undefined8 uStack_310;
  undefined8 uStack_308;
  undefined8 local_300;
  long lStack_2f8;
  long *local_2f0;
  undefined8 uStack_2e8;
  undefined8 local_2e0;
  undefined8 uStack_2d8;
  undefined8 uStack_2d0;
  undefined8 uStack_2c8;
  undefined8 local_2c0;
  long lStack_2b8;
  long *local_2b0;
  undefined8 uStack_2a8;
  undefined8 local_2a0;
  undefined8 uStack_298;
  undefined8 uStack_290;
  undefined8 uStack_288;
  undefined auStack_280 [128];
  undefined auStack_200 [128];
  undefined auStack_180 [128];
  undefined auStack_100 [128];
  long local_80;
  
  local_80 = *(long *)PTR____stack_chk_guard_00050260;
  auVar12 = objcMsg_userInterfaceStyle(param_3);
  lVar2 = auVar12._0_8_;
  uVar3 = 0x12;
  if (lVar2 != 2) {
    uVar3 = 0xd;
  }
  objcMsg_effectWithStyle_(&_OBJC_CLASS___UIBlurEffect,auVar12._8_8_,uVar3);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_blurView(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setEffect_(auVar12._0_8_,auVar12._8_8_,uVar3);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar3);
  if (lVar2 == 2) {
    uVar3 = 0x3fbeb851eb851eb8;
    uVar10 = 0x3fd3333333333333;
  }
  else {
    uVar10 = 0x3fa999999999999a;
    uVar3 = 0x3ff0000000000000;
  }
  objcMsg_colorWithWhite_alpha_(uVar3,uVar10,&_OBJC_CLASS___UIColor);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_tintView(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar12._0_8_,auVar12._8_8_,uVar3);
  _objc_release(auVar12._0_8_);
  if (lVar2 == 2) {
    _objc_release(uVar3);
    uVar10 = 0x3fb1eb851eb851ec;
    uVar3 = 0x3ff0000000000000;
  }
  else {
    _objc_release(uVar3);
    uVar10 = 0x3fa70a3d70a3d70a;
    uVar3 = 0;
  }
  objcMsg_colorWithWhite_alpha_(uVar3,uVar10,&_OBJC_CLASS___UIColor);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_speedBand(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar12._0_8_,auVar12._8_8_,uVar3);
  _objc_release(auVar12._0_8_);
  if (lVar2 == 2) {
    _objc_release(uVar3);
    objcMsg_colorWithWhite_alpha_(0x3ff0000000000000,0x3fc47ae147ae147b,&_OBJC_CLASS___UIColor);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    uVar11 = 0x3e8f5c29;
  }
  else {
    _objc_release(uVar3);
    objcMsg_colorWithWhite_alpha_(0,0x3fbeb851eb851eb8,&_OBJC_CLASS___UIColor);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    uVar11 = 0x3e3851ec;
  }
  objcMsg_weatherSeparator(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar12._0_8_,auVar12._8_8_,uVar3);
  _objc_release(auVar12._0_8_);
  objcMsg_forecastSeparator(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setBackgroundColor_(auVar12._0_8_,auVar12._8_8_,uVar3);
  _objc_release(auVar12._0_8_);
  objcMsg_layer(param_1);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setShadowOpacity_(uVar11);
  _objc_release(uVar10);
  objcMsg_labelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_dateLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_timeLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_holidayPill(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_applyStyleForDark_(auVar12._0_8_,auVar12._8_8_,lVar2 == 2);
  _objc_release(auVar12._0_8_);
  objcMsg_systemToolsCard(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_applyStyleForDark_(auVar12._0_8_,auVar12._8_8_,lVar2 == 2);
  _objc_release(auVar12._0_8_);
  iVar1 = objcMsg_weatherHasData(param_1);
  if (iVar1 == 0) {
    objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
    uVar10 = _objc_retainAutoreleasedReturnValue();
  }
  else {
    objcMsg_labelColor();
    uVar10 = _objc_retainAutoreleasedReturnValue();
  }
  objcMsg_weatherMainLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_labelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_weatherDescLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_weatherRangeLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_locationPinView(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTintColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_cityLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_weatherAQILabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_weatherTrendLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  uVar11 = *(undefined4 *)(&DAT_000333c8 + (ulong)(lVar2 == 2) * 4);
  objcMsg_aqiDotView(param_1);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_layer();
  uVar4 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setShadowOpacity_(uVar11);
  _objc_release(uVar4);
  _objc_release(uVar10);
  objcMsg_tertiaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_weatherUpdateLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  objcMsg_speedLabel(param_1);
  auVar12 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setTextColor_(auVar12._0_8_,auVar12._8_8_,uVar10);
  _objc_release(auVar12._0_8_);
  _objc_release(uVar10);
  if (lVar2 == 2) {
    uVar4 = 0x3fb3333333333333;
    uVar10 = 0x3ff0000000000000;
  }
  else {
    uVar4 = 0x3fa47ae147ae147b;
    uVar10 = 0;
  }
  objcMsg_colorWithWhite_alpha_(uVar10,uVar4,&_OBJC_CLASS___UIColor);
  uVar10 = _objc_retainAutoreleasedReturnValue();
  uStack_298 = 0;
  local_2a0 = 0;
  uStack_288 = 0;
  uStack_290 = 0;
  lStack_2b8 = 0;
  local_2c0 = 0;
  uStack_2a8 = 0;
  local_2b0 = (long *)0x0;
  auVar12 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayLabels));
  uVar4 = auVar12._0_8_;
  lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar12._8_8_,&local_2c0,auStack_100,0x10);
  if (lVar5 != 0) {
    lVar9 = *local_2b0;
    do {
      lVar6 = 0;
      do {
        if (*local_2b0 != lVar9) {
          _objc_enumerationMutation(uVar4);
        }
        uVar7 = *(undefined8 *)(lStack_2b8 + lVar6 * 8);
        objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
        auVar12 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTextColor_(uVar7,auVar12._8_8_,auVar12._0_8_);
        _objc_release(auVar12._0_8_);
        lVar6 = lVar6 + 1;
      } while (lVar5 != lVar6);
      lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,extraout_x1,&local_2c0,auStack_100,0x10);
    } while (lVar5 != 0);
  }
  _objc_release(uVar4);
  uStack_2d8 = 0;
  local_2e0 = 0;
  uStack_2c8 = 0;
  uStack_2d0 = 0;
  lStack_2f8 = 0;
  local_300 = 0;
  uStack_2e8 = 0;
  local_2f0 = (long *)0x0;
  auVar12 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayLowLabels));
  uVar4 = auVar12._0_8_;
  lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar12._8_8_,&local_300,auStack_180,0x10);
  if (lVar5 != 0) {
    lVar9 = *local_2f0;
    do {
      lVar6 = 0;
      do {
        if (*local_2f0 != lVar9) {
          _objc_enumerationMutation(uVar4);
        }
        uVar7 = *(undefined8 *)(lStack_2f8 + lVar6 * 8);
        objcMsg_secondaryLabelColor(&_OBJC_CLASS___UIColor);
        auVar12 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTextColor_(uVar7,auVar12._8_8_,auVar12._0_8_);
        _objc_release(auVar12._0_8_);
        lVar6 = lVar6 + 1;
      } while (lVar5 != lVar6);
      lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,extraout_x1_00,&local_300,auStack_180,0x10);
    } while (lVar5 != 0);
  }
  _objc_release(uVar4);
  uStack_318 = 0;
  local_320 = 0;
  uStack_308 = 0;
  uStack_310 = 0;
  lStack_338 = 0;
  local_340 = 0;
  uStack_328 = 0;
  local_330 = (long *)0x0;
  auVar12 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayHighLabels));
  uVar4 = auVar12._0_8_;
  lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar12._8_8_,&local_340,auStack_200,0x10);
  if (lVar5 != 0) {
    lVar9 = *local_330;
    do {
      lVar6 = 0;
      do {
        if (*local_330 != lVar9) {
          _objc_enumerationMutation(uVar4);
        }
        uVar7 = *(undefined8 *)(lStack_338 + lVar6 * 8);
        objcMsg_labelColor(&_OBJC_CLASS___UIColor);
        auVar12 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setTextColor_(uVar7,auVar12._8_8_,auVar12._0_8_);
        _objc_release(auVar12._0_8_);
        lVar6 = lVar6 + 1;
      } while (lVar5 != lVar6);
      lVar5 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,extraout_x1_01,&local_340,auStack_200,0x10);
    } while (lVar5 != 0);
  }
  _objc_release(uVar4);
  uStack_358 = 0;
  local_360 = 0;
  uStack_348 = 0;
  uStack_350 = 0;
  lStack_378 = 0;
  local_380 = 0;
  uStack_368 = 0;
  local_370 = (long *)0x0;
  auVar12 = _objc_retain(*(undefined8 *)(param_1 + (long)_dayBars));
  uVar4 = auVar12._0_8_;
  auVar12 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,auVar12._8_8_,&local_380,auStack_280,0x10);
  if (auVar12._0_8_ != 0) {
    lVar5 = *local_370;
    do {
      uVar7 = auVar12._8_8_;
      lVar9 = 0;
      do {
        if (*local_370 != lVar5) {
          _objc_enumerationMutation(uVar4);
          uVar7 = extraout_x1_02;
        }
        uVar8 = *(undefined8 *)(lStack_378 + lVar9 * 8);
        objcMsg_setBackgroundColor_(uVar8,uVar7,uVar10);
        objcMsg_updateShadowForDark_(uVar8,extraout_x1_03,lVar2 == 2);
        lVar9 = lVar9 + 1;
        uVar7 = extraout_x1_04;
      } while (auVar12._0_8_ != lVar9);
      auVar12 = objcMsg_countByEnumeratingWithState_objects_count_(uVar4,extraout_x1_04,&local_380,auStack_280,0x10);
    } while (auVar12._0_8_ != 0);
  }
  _objc_release(uVar4);
  iVar1 = objcMsg_weatherHasData(param_1);
  if (iVar1 != 0) {
    objcMsg_refreshWeatherIconShadowsForDark_(param_1,extraout_x1_05,lVar2 == 2);
  }
  _objc_release(uVar10);
  _objc_release(uVar3);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_80) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x13c28  -_DIBubbleView_refreshWeatherIconShadowsForDark:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIBubbleView::__DIBubbleView_refreshWeatherIconShadowsForDark__
               (ID param_1,SEL param_2,bool param_3)

{
  undefined8 uVar1;
  undefined8 uVar2;
  ulong uVar3;
  ulong uVar4;
  undefined auVar5 [16];
  undefined auVar6 [16];
  
  objcMsg_rawWeatherIcon();
  uVar1 = _objc_retainAutoreleasedReturnValue();
  FUN_00013db0(0x4034000000000000,0x4034000000000000,uVar1,1,param_3);
  uVar2 = _objc_retainAutoreleasedReturnValue();
  objcMsg_weatherIconView(param_1);
  auVar5 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setImage_(auVar5._0_8_,auVar5._8_8_,uVar2);
  _objc_release(auVar5._0_8_);
  _objc_release(uVar2);
  _objc_release(uVar1);
  uVar4 = 0;
  do {
    objcMsg_dailyForecasts(param_1);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    uVar3 = objcMsg_count();
    if (uVar4 < uVar3) {
      objcMsg_dailyForecasts(param_1);
      auVar5 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(auVar5._0_8_,auVar5._8_8_,uVar4);
      uVar2 = _objc_retainAutoreleasedReturnValue();
      _objc_release(auVar5._0_8_);
    }
    else {
      uVar2 = 0;
    }
    _objc_release(uVar1);
    objcMsg_icon(uVar2);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    FUN_00013db0(0x4032000000000000,0x4032000000000000,uVar1,0,param_3);
    auVar5 = _objc_retainAutoreleasedReturnValue();
    objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + (long)_dayIcons),auVar5._8_8_,uVar4);
    auVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setImage_(auVar6._0_8_,auVar6._8_8_,auVar5._0_8_);
    _objc_release(auVar6._0_8_);
    _objc_release(auVar5._0_8_);
    _objc_release(uVar1);
    _objc_release(uVar2);
    uVar4 = uVar4 + 1;
  } while (uVar4 != 3);
  return;
}

/* ---- 0x13ff4  -_DIBubbleView_traitCollectionDidChange:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_traitCollectionDidChange__(ID param_1,SEL param_2,ID param_3)

{
  undefined8 uVar1;
  long lVar2;
  long lVar3;
  undefined auVar4 [16];
  ID local_40;
  class_t *pcStack_38;
  
  pcStack_38 = &objc::class_t::DIBubbleView;
  local_40 = param_1;
  uVar1 = _objc_retain(param_3);
  _objc_msgSendSuper2(&local_40,"traitCollectionDidChange:",uVar1);
  lVar2 = objcMsg_userInterfaceStyle(uVar1);
  _objc_release(uVar1);
  objcMsg_traitCollection(param_1);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  lVar3 = objcMsg_userInterfaceStyle();
  _objc_release(uVar1);
  if (lVar2 != lVar3) {
    objcMsg_traitCollection(param_1);
    auVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_applyStyleForTraitCollection_(param_1,auVar4._8_8_,auVar4._0_8_);
    _objc_release(auVar4._0_8_);
  }
  return;
}

/* ---- 0x140b8  -_DIBubbleView_layoutSubviews_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIBubbleView::__DIBubbleView_layoutSubviews_(ID param_1,SEL param_2)

{
  undefined *puVar1;
  bool bVar2;
  int iVar3;
  undefined8 uVar4;
  long lVar5;
  ulong uVar6;
  undefined8 uVar7;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar8;
  double dVar9;
  double dVar10;
  double dVar11;
  undefined8 uVar12;
  double dVar13;
  undefined8 in_d1;
  undefined8 in_d2;
  undefined8 in_d3;
  undefined8 uVar14;
  double dVar15;
  undefined8 uVar16;
  double dVar17;
  undefined auVar18 [16];
  ID local_80;
  class_t *pcStack_78;
  
  pcStack_78 = &objc::class_t::DIBubbleView;
  local_80 = param_1;
  _objc_msgSendSuper2(&local_80,"layoutSubviews");
  uVar8 = objcMsg_bounds(param_1);
  dVar9 = (double)_CGRectGetWidth();
  if (0.0 < dVar9) {
    dVar15 = dVar9 + -24.0;
    dVar10 = (double)objcMsg_activeCardHeight(param_1);
    dVar11 = (double)objcMsg_holidayExtraHeight(param_1);
    objcMsg_contentView(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar8,in_d1,in_d2,in_d3);
    _objc_release(uVar4);
    objcMsg_blurView(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar8,in_d1,in_d2,in_d3);
    _objc_release(uVar4);
    objcMsg_tintView(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar8,in_d1,in_d2,in_d3);
    _objc_release(uVar4);
    lVar5 = objcMsg_headerStyle(param_1);
    objcMsg_dateLabel(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    bVar2 = lVar5 == 1;
    uVar12 = 0x4031800000000000;
    if (!bVar2) {
      uVar12 = 0x4032000000000000;
    }
    uVar7 = 0x402f000000000000;
    if (!bVar2) {
      uVar7 = 0x4032800000000000;
    }
    uVar14 = *(undefined8 *)(&DAT_000334e0 + (ulong)bVar2 * 8);
    uVar16 = *(undefined8 *)(&DAT_000334f0 + (ulong)bVar2 * 8);
    objcMsg_setFrame_(0x4028000000000000,uVar12,dVar15,uVar7);
    _objc_release(uVar4);
    objcMsg_timeLabel(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0x4028000000000000,uVar14,dVar15,uVar16);
    _objc_release(uVar4);
    lVar5 = objcMsg_headerStyle(param_1);
    uVar6 = objcMsg_holidayRowCount(param_1);
    uVar12 = *(undefined8 *)(&DAT_00033500 + (ulong)(1 < uVar6) * 8);
    uVar4 = 0x404ac00000000000;
    if (lVar5 != 1) {
      uVar4 = 0x404d000000000000;
    }
    objcMsg_holidayPill(param_1);
    uVar7 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0x4028000000000000,uVar4,dVar15,uVar12);
    _objc_release(uVar7);
    objcMsg_systemToolsCard(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    dVar13 = (double)objcMsg_preferredHeight();
    _objc_release(uVar4);
    iVar3 = objcMsg_weatherVisible(param_1);
    if (iVar3 != 0) {
      dVar17 = dVar11 + 61.0;
      objcMsg_weatherSeparator(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0x4028000000000000,dVar17,dVar15,0x3fe0000000000000);
      _objc_release(uVar4);
      iVar3 = objcMsg_weatherHasData(param_1);
      objcMsg_weatherIconView(param_1);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      uVar4 = auVar18._0_8_;
      if (iVar3 == 0) {
        objcMsg_setHidden_(uVar4,auVar18._8_8_,1);
        _objc_release(uVar4);
        objcMsg_weatherDescLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_weatherRangeLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_locationPinView(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_cityLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_aqiBadgeView(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_weatherTrendLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_forecastSeparator(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_weatherUpdateLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
        _objc_release(auVar18._0_8_);
        objcMsg_setForecastStripVisible_(param_1,extraout_x1_00,0);
        objcMsg_weatherMainLabel(param_1);
        uVar4 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setFrame_(0x4028000000000000,dVar17 + 18.0,dVar15,0x4036000000000000);
        _objc_release(uVar4);
      }
      else {
        objcMsg_setHidden_(uVar4,auVar18._8_8_,0);
        _objc_release(uVar4);
        objcMsg_weatherDescLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
        objcMsg_weatherRangeLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
        objcMsg_locationPinView(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
        objcMsg_cityLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
        objcMsg_forecastSeparator(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
        objcMsg_weatherUpdateLabel(param_1);
        auVar18 = _objc_retainAutoreleasedReturnValue();
        objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
        _objc_release(auVar18._0_8_);
        objcMsg_refreshAQIBadgeVisibility(param_1);
        objcMsg_setForecastStripVisible_(param_1,extraout_x1,1);
        objcMsg_layoutWeatherContentWithTop_contentWidth_(dVar17,dVar15,param_1);
      }
    }
    iVar3 = objcMsg_weatherVisible(param_1);
    if (iVar3 == 0) {
      dVar17 = 63.0;
    }
    else {
      dVar17 = (double)objcMsg_weatherTrendExtraHeight(param_1);
      dVar17 = dVar17 + 209.5;
    }
    puVar1 = PTR__CGRectZero_000500f8;
    dVar11 = dVar11 + dVar17;
    if (dVar13 <= 0.0) {
      objcMsg_systemToolsCard(param_1);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
      _objc_release(auVar18._0_8_);
      uVar14 = *(undefined8 *)puVar1;
      uVar7 = *(undefined8 *)(puVar1 + 8);
      uVar16 = *(undefined8 *)(puVar1 + 0x10);
      uVar12 = *(undefined8 *)(puVar1 + 0x18);
      objcMsg_systemToolsCard(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar14,uVar7,uVar16,uVar12);
      _objc_release(uVar4);
    }
    else {
      iVar3 = objcMsg_weatherVisible();
      dVar17 = 0.0;
      if (iVar3 == 0) {
        dVar17 = 2.0;
      }
      objcMsg_systemToolsCard(param_1);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
      _objc_release(auVar18._0_8_);
      objcMsg_systemToolsCard(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0x4028000000000000,dVar11 + dVar17,dVar15,dVar13);
      _objc_release(uVar4);
      dVar11 = dVar13 + dVar11 + dVar17 + 6.0;
    }
    iVar3 = objcMsg_networkSpeedVisible(param_1);
    objcMsg_speedBand(param_1);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    uVar4 = auVar18._0_8_;
    if (iVar3 == 0) {
      objcMsg_setHidden_(uVar4,auVar18._8_8_,1);
      _objc_release(uVar4);
      objcMsg_speedLabel(param_1);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,1);
      _objc_release(auVar18._0_8_);
      uVar12 = *(undefined8 *)puVar1;
      uVar7 = *(undefined8 *)(puVar1 + 8);
      uVar14 = *(undefined8 *)(puVar1 + 0x10);
      uVar16 = *(undefined8 *)(puVar1 + 0x18);
      objcMsg_speedBand(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar12,uVar7,uVar14,uVar16);
      _objc_release(uVar4);
      objcMsg_speedLabel(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar12,uVar7,uVar14,uVar16);
    }
    else {
      objcMsg_setHidden_(uVar4,auVar18._8_8_,0);
      _objc_release(uVar4);
      objcMsg_speedLabel(param_1);
      auVar18 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setHidden_(auVar18._0_8_,auVar18._8_8_,0);
      _objc_release(auVar18._0_8_);
      dVar13 = (dVar10 + 9.0) - dVar11;
      if (dVar13 <= 0.0) {
        dVar13 = 0.0;
      }
      objcMsg_speedBand(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0,dVar11,dVar9,dVar13);
      _objc_release(uVar4);
      objcMsg_speedLabel(param_1);
      uVar4 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0x4028000000000000,dVar11 + (dVar13 + -15.0) * 0.5,dVar15,0x402e000000000000);
    }
    _objc_release(uVar4);
    objcMsg_shapeMask(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar8,in_d1,in_d2,in_d3);
    _objc_release(uVar4);
    objcMsg_cardMask(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0,0x4022000000000000,dVar9,dVar10);
    _objc_release(uVar4);
    objcMsg_arrowMask(param_1);
    uVar4 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar8,in_d1,in_d2,in_d3);
    _objc_release(uVar4);
    objcMsg_arrowPath(param_1);
    _objc_retainAutoreleasedReturnValue();
    uVar8 = _objc_retainAutorelease();
    uVar4 = objcMsg_CGPath();
    objcMsg_arrowMask(param_1);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setPath_(auVar18._0_8_,auVar18._8_8_,uVar4);
    _objc_release(auVar18._0_8_);
    _objc_release(uVar8);
    objcMsg_silhouettePath(param_1);
    _objc_retainAutoreleasedReturnValue();
    uVar8 = _objc_retainAutorelease();
    uVar4 = objcMsg_CGPath();
    objcMsg_layer(param_1);
    auVar18 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setShadowPath_(auVar18._0_8_,auVar18._8_8_,uVar4);
    _objc_release(auVar18._0_8_);
    _objc_release(uVar8);
  }
  return;
}

/* ---- 0x14a20  -_DIBubbleView_layoutWeatherContentWithTop:contentWidth:_ ---- */
/* Function Stack Size: 0x20 bytes */

void DIBubbleView::__DIBubbleView_layoutWeatherContentWithTop_contentWidth__
               (ID param_1,SEL param_2,double param_3,double param_4)

{
  undefined *puVar1;
  bool bVar2;
  undefined8 uVar3;
  undefined8 uVar4;
  undefined8 uVar5;
  long lVar6;
  undefined8 uVar7;
  undefined8 uVar8;
  undefined8 uVar9;
  ulong uVar10;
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
  long lVar11;
  long lVar12;
  long lVar13;
  long lVar14;
  double dVar15;
  double dVar16;
  double dVar17;
  double dVar18;
  double dVar19;
  double dVar20;
  double dVar21;
  double dVar22;
  double dVar23;
  undefined8 uVar24;
  undefined8 uVar25;
  undefined8 uVar26;
  undefined8 uVar27;
  undefined8 uVar28;
  double dVar29;
  double dVar30;
  undefined8 uVar31;
  undefined8 uVar32;
  undefined auVar33 [16];
  undefined auVar34 [16];
  ulong local_180;
  undefined8 local_170;
  long lStack_168;
  long *local_160;
  undefined8 uStack_158;
  undefined8 local_150;
  undefined8 uStack_148;
  undefined8 uStack_140;
  undefined8 uStack_138;
  undefined auStack_130 [128];
  long local_b0;
  
  local_b0 = *(long *)PTR____stack_chk_guard_00050260;
  dVar29 = param_3 + 7.0;
  objcMsg_weatherDescLabel();
  uVar3 = _objc_retainAutoreleasedReturnValue();
  dVar15 = (double)objcMsg_sizeThatFits_(param_4,0x4030800000000000);
  _objc_release(uVar3);
  dVar16 = param_4 + 12.0;
  objcMsg_weatherDescLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(dVar16 - (double)(long)dVar15,dVar29,(long)dVar15,0x4030800000000000);
  _objc_release(uVar3);
  objcMsg_weatherDescLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_font();
  uVar4 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  objcMsg_cityLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_font();
  uVar5 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  dVar15 = (double)objcMsg_lineHeight(uVar4);
  dVar17 = (double)objcMsg_ascender(uVar4);
  uVar3 = objcMsg_pointSize(uVar4);
  dVar30 = (double)NEON_fmadd(uVar3,0x3fb47ae147ae147b,dVar17 + dVar29 + (16.5 - dVar15) * 0.5);
  dVar15 = (double)objcMsg_lineHeight(uVar5);
  dVar17 = (double)objcMsg_ascender(uVar5);
  uVar3 = objcMsg_pointSize(uVar5);
  dVar17 = (double)NEON_fmadd(uVar3,0x3fb47ae147ae147b,dVar17 + (16.0 - dVar15) * 0.5);
  objcMsg_locationPinView(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0x4028000000000000,(dVar30 - dVar17) + 2.5,0x4026000000000000,0x4026000000000000);
  _objc_release(uVar3);
  objcMsg_cityLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  dVar18 = (double)objcMsg_sizeThatFits_(param_4,0x4030000000000000);
  _objc_release(uVar3);
  dVar15 = (double)(long)dVar18;
  if (param_4 + -70.0 <= (double)(long)dVar18) {
    dVar15 = param_4 + -70.0;
  }
  objcMsg_cityLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0x403a000000000000,dVar30 - dVar17,dVar15,0x4030000000000000);
  _objc_release(uVar3);
  dVar17 = dVar29 + 16.5 + 2.5;
  dVar15 = dVar17 + 14.0 + 1.0;
  objcMsg_weatherIconView(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_image();
  lVar6 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  _objc_release(uVar3);
  dVar18 = 0.0;
  if (lVar6 != 0) {
    dVar18 = 20.0;
  }
  dVar29 = 0.0;
  if (lVar6 != 0) {
    dVar29 = 5.0;
  }
  objcMsg_weatherMainLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  dVar30 = (double)objcMsg_sizeThatFits_((param_4 - dVar18) - dVar29,0x403c000000000000);
  _objc_release(uVar3);
  objcMsg_weatherMainLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_font();
  uVar7 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  objcMsg_weatherAQILabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_font();
  uVar8 = _objc_retainAutoreleasedReturnValue();
  _objc_release(uVar3);
  dVar19 = (double)objcMsg_lineHeight(uVar7);
  dVar20 = (double)objcMsg_ascender(uVar7);
  dVar21 = (double)objcMsg_lineHeight(uVar8);
  dVar22 = (double)objcMsg_ascender(uVar8);
  dVar23 = (double)objcMsg_pointSize(uVar8);
  dVar19 = dVar23 * 0.08 +
           ((dVar15 + dVar22 + (14.5 - dVar21) * 0.5) - (dVar20 + (28.0 - dVar19) * 0.5));
  objcMsg_weatherMainLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(dVar29 + dVar18 + 12.0,dVar19,(long)dVar30,0x403c000000000000);
  _objc_release(uVar3);
  puVar1 = PTR__CGRectZero_000500f8;
  if (lVar6 == 0) {
    uVar3 = *(undefined8 *)PTR__CGRectZero_000500f8;
    dVar19 = *(double *)(PTR__CGRectZero_000500f8 + 8);
    uVar25 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x10);
    uVar27 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 0x18);
  }
  else {
    dVar19 = dVar19 + 4.0;
    uVar25 = 0x4034000000000000;
    uVar27 = 0x4034000000000000;
    uVar3 = _CGRectInset(0x4028000000000000,dVar19,0x4034000000000000,0x4034000000000000,
                         0xc010000000000000,0xc010000000000000);
  }
  objcMsg_weatherIconView(param_1);
  uVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(uVar3,dVar19,uVar25,uVar27);
  _objc_release(uVar9);
  objcMsg_weatherRangeLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  dVar18 = (double)objcMsg_sizeThatFits_(param_4,0x402c000000000000);
  _objc_release(uVar3);
  objcMsg_weatherRangeLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(dVar16 - (double)(long)dVar18,dVar17,(long)dVar18,0x402c000000000000);
  _objc_release(uVar3);
  objcMsg_weatherAQILabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  dVar17 = (double)objcMsg_sizeThatFits_(param_4,0x402d000000000000);
  _objc_release(uVar3);
  dVar18 = (double)(long)dVar17 + 10.0;
  objcMsg_aqiBadgeView(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(dVar16 - dVar18,dVar15,dVar18,0x402d000000000000);
  _objc_release(uVar3);
  objcMsg_aqiDotView(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0,0x4011000000000000,0x4018000000000000,0x4018000000000000);
  _objc_release(uVar3);
  objcMsg_aqiDotView(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_bounds();
  objcMsg_bezierPathWithOvalInRect_(&_OBJC_CLASS___UIBezierPath);
  _objc_retainAutoreleasedReturnValue();
  uVar25 = _objc_retainAutorelease();
  uVar27 = objcMsg_CGPath();
  objcMsg_aqiDotView(param_1);
  uVar9 = _objc_retainAutoreleasedReturnValue();
  objcMsg_layer();
  auVar33 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setShadowPath_(auVar33._0_8_,auVar33._8_8_,uVar27);
  _objc_release(auVar33._0_8_);
  _objc_release(uVar9);
  _objc_release(uVar25);
  _objc_release(uVar3);
  objcMsg_weatherAQILabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0x4024000000000000,0,(long)dVar17,0x402d000000000000);
  _objc_release(uVar3);
  objcMsg_weatherTrendLabel(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_text();
  uVar25 = _objc_retainAutoreleasedReturnValue();
  lVar6 = objcMsg_length();
  _objc_release(uVar25);
  _objc_release(uVar3);
  objcMsg_weatherTrendLabel(param_1);
  auVar33 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setHidden_(auVar33._0_8_,auVar33._8_8_,lVar6 == 0);
  _objc_release(auVar33._0_8_);
  if (lVar6 == 0) {
    dVar15 = dVar15 + 14.5 + 7.0;
    uVar25 = *(undefined8 *)puVar1;
    uVar27 = *(undefined8 *)(puVar1 + 8);
    uVar9 = *(undefined8 *)(puVar1 + 0x10);
    uVar31 = *(undefined8 *)(puVar1 + 0x18);
    objcMsg_weatherTrendLabel(param_1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(uVar25,uVar27,uVar9,uVar31);
    _objc_release(uVar3);
  }
  else {
    dVar15 = dVar15 + 14.5 + 4.0;
    objcMsg_weatherTrendLabel(param_1);
    uVar3 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setFrame_(0x4028000000000000,dVar15,param_4,0x402b000000000000);
    _objc_release(uVar3);
    dVar15 = dVar15 + 13.5 + 6.0;
  }
  objcMsg_forecastSeparator(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0x4028000000000000,dVar15,param_4,0x3fe0000000000000);
  _objc_release(uVar3);
  objcMsg_dailyForecasts(param_1);
  uVar3 = _objc_retainAutoreleasedReturnValue();
  uVar10 = objcMsg_count();
  if (uVar10 < 4) {
    local_180 = objcMsg_count(uVar3);
  }
  else {
    local_180 = 3;
  }
  uStack_148 = 0;
  local_150 = 0;
  uStack_138 = 0;
  uStack_140 = 0;
  lStack_168 = 0;
  local_170 = 0;
  uStack_158 = 0;
  local_160 = (long *)0x0;
  auVar33 = _objc_retain(uVar3);
  uVar3 = auVar33._0_8_;
  lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar3,auVar33._8_8_,&local_170,auStack_130,0x10);
  if (lVar6 == 0) {
    dVar18 = 1000.0;
    dVar17 = -1000.0;
  }
  else {
    lVar11 = *local_160;
    dVar18 = 1000.0;
    dVar17 = -1000.0;
    do {
      lVar12 = 0;
      dVar29 = dVar18;
      dVar30 = dVar17;
      do {
        if (*local_160 != lVar11) {
          _objc_enumerationMutation(uVar3);
        }
        uVar25 = *(undefined8 *)(lStack_168 + lVar12 * 8);
        dVar17 = (double)objcMsg_lowValue(uVar25);
        dVar19 = (double)objcMsg_highValue(uVar25);
        dVar18 = (double)(long)dVar17;
        if (dVar29 <= (double)(long)dVar17) {
          dVar18 = dVar29;
        }
        dVar17 = (double)(long)dVar19;
        if ((double)(long)dVar19 <= dVar30) {
          dVar17 = dVar30;
        }
        lVar12 = lVar12 + 1;
        dVar29 = dVar18;
        dVar30 = dVar17;
      } while (lVar6 != lVar12);
      lVar6 = objcMsg_countByEnumeratingWithState_objects_count_(uVar3,extraout_x1,&local_170,auStack_130,0x10);
    } while (lVar6 != 0);
  }
  _objc_release(uVar3);
  if (local_180 == 0 || dVar17 <= dVar18) {
    dVar17 = 1.0;
    dVar18 = 0.0;
  }
  dVar30 = dVar16 + -26.0 + -6.0 + -98.0;
  dVar29 = 8.0;
  if (8.0 <= dVar30) {
    dVar29 = dVar30;
  }
  objcMsg_weatherUpdateLabel(param_1);
  uVar25 = _objc_retainAutoreleasedReturnValue();
  objcMsg_setFrame_(0x4028000000000000,dVar15 + 8.0 + 51.0 + 8.0 + 3.0,param_4,0x4026000000000000);
  _objc_release(uVar25);
  uVar10 = 0;
  uVar27 = *(undefined8 *)puVar1;
  uVar9 = *(undefined8 *)(puVar1 + 8);
  uVar31 = *(undefined8 *)(puVar1 + 0x10);
  uVar32 = *(undefined8 *)(puVar1 + 0x18);
  lVar6 = (long)_dayLabels;
  uVar25 = extraout_x1_00;
  do {
    bVar2 = local_180 <= uVar10;
    objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar6),uVar25,uVar10);
    auVar33 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setHidden_(auVar33._0_8_,auVar33._8_8_,bVar2);
    _objc_release(auVar33._0_8_);
    lVar14 = (long)_dayIcons;
    objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar14),extraout_x1_01,uVar10);
    auVar33 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setHidden_(auVar33._0_8_,auVar33._8_8_,bVar2);
    _objc_release(auVar33._0_8_);
    lVar13 = (long)_dayLowLabels;
    objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar13),extraout_x1_02,uVar10);
    auVar33 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setHidden_(auVar33._0_8_,auVar33._8_8_,bVar2);
    _objc_release(auVar33._0_8_);
    lVar11 = (long)_dayHighLabels;
    objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar11),extraout_x1_03,uVar10);
    auVar33 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setHidden_(auVar33._0_8_,auVar33._8_8_,bVar2);
    _objc_release(auVar33._0_8_);
    lVar12 = (long)_dayBars;
    objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar12),extraout_x1_04,uVar10);
    auVar33 = _objc_retainAutoreleasedReturnValue();
    objcMsg_setHidden_(auVar33._0_8_,auVar33._8_8_,bVar2);
    _objc_release(auVar33._0_8_);
    if (uVar10 < local_180) {
      dVar19 = (double)NEON_fmadd((double)(unkuint9)uVar10,0x4035000000000000,dVar15 + 8.0);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar6),extraout_x1_05,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0x4028000000000000,dVar19,0x403e000000000000,0x4031000000000000);
      _objc_release(uVar25);
      dVar30 = dVar19 + -0.5;
      uVar26 = 0x4032000000000000;
      uVar28 = 0x4032000000000000;
      uVar24 = _CGRectInset(0x4047800000000000,dVar30,0x4032000000000000,0x4032000000000000,
                            0xc010000000000000,0xc010000000000000);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar14),extraout_x1_10,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar24,dVar30,uVar26,uVar28);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar13),extraout_x1_11,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(0x4051800000000000,dVar19,0x4036000000000000,0x4031000000000000);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar11),extraout_x1_12,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(dVar16 + -26.0,dVar19,0x403a000000000000,0x4031000000000000);
      _objc_release(uVar25);
      objcMsg_window(param_1);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_screen();
      uVar24 = _objc_retainAutoreleasedReturnValue();
      dVar30 = (double)objcMsg_scale();
      if (dVar30 == 0.0) {
        objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
        uVar26 = _objc_retainAutoreleasedReturnValue();
        dVar30 = (double)objcMsg_scale();
        _objc_release(uVar26);
      }
      _objc_release(uVar24);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar12),extraout_x1_13,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_((double)(long)(dVar30 * 98.0) / dVar30,
                   (double)(long)((dVar19 + 6.5) * dVar30) / dVar30,
                   (double)(long)(dVar29 * dVar30) / dVar30,0x4010000000000000);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(uVar3,extraout_x1_14,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      dVar30 = (double)objcMsg_lowValue();
      dVar19 = (double)objcMsg_highValue(uVar25);
      FUN_0001585c((double)(long)dVar30);
      uVar24 = _objc_retainAutoreleasedReturnValue();
      FUN_0001585c((double)(long)dVar19);
      auVar33 = _objc_retainAutoreleasedReturnValue();
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar12),auVar33._8_8_,uVar10);
      auVar34 = _objc_retainAutoreleasedReturnValue();
      objcMsg_applyLow_high_rangeMin_rangeMax_lowColor_highColor_((double)(long)dVar30,(double)(long)dVar19,dVar18,dVar17,auVar34._0_8_,
                   auVar34._8_8_,uVar24,auVar33._0_8_);
      _objc_release(auVar34._0_8_);
      _objc_release(auVar33._0_8_);
      _objc_release(uVar24);
    }
    else {
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar6),extraout_x1_05,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar27,uVar9,uVar31,uVar32);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar14),extraout_x1_06,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar27,uVar9,uVar31,uVar32);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar13),extraout_x1_07,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar27,uVar9,uVar31,uVar32);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar11),extraout_x1_08,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar27,uVar9,uVar31,uVar32);
      _objc_release(uVar25);
      objcMsg_objectAtIndexedSubscript_(*(undefined8 *)(param_1 + lVar12),extraout_x1_09,uVar10);
      uVar25 = _objc_retainAutoreleasedReturnValue();
      objcMsg_setFrame_(uVar27,uVar9,uVar31,uVar32);
    }
    _objc_release(uVar25);
    uVar10 = uVar10 + 1;
    uVar25 = extraout_x1_15;
  } while (uVar10 != 3);
  _objc_release(uVar3);
  _objc_release(uVar8);
  _objc_release(uVar7);
  _objc_release(uVar5);
  _objc_release(uVar4);
  if (*(long *)PTR____stack_chk_guard_00050260 == local_b0) {
    return;
  }
                    /* WARNING: Subroutine does not return */
  ___stack_chk_fail();
}

/* ---- 0x15974  -_DIBubbleView_onSwipeUpDismiss_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_onSwipeUpDismiss_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_onSwipeUpDismiss);
}

/* ---- 0x15984  -_DIBubbleView_setOnSwipeUpDismiss:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setOnSwipeUpDismiss__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x15990  -_DIBubbleView_onPreferredSizeChanged_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_onPreferredSizeChanged_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_onPreferredSizeChanged);
}

/* ---- 0x159a0  -_DIBubbleView_setOnPreferredSizeChanged:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setOnPreferredSizeChanged__
               (ID param_1,SEL param_2,ID param_3,undefined4 param_4)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x159ac  -_DIBubbleView_contentView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_contentView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_contentView);
}

/* ---- 0x159bc  -_DIBubbleView_setContentView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setContentView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_contentView,param_3);
  return;
}

/* ---- 0x159d0  -_DIBubbleView_blurView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_blurView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_blurView);
}

/* ---- 0x159e0  -_DIBubbleView_setBlurView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setBlurView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_blurView,param_3);
  return;
}

/* ---- 0x159f4  -_DIBubbleView_tintView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_tintView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_tintView);
}

/* ---- 0x15a04  -_DIBubbleView_setTintView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setTintView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_tintView,param_3);
  return;
}

/* ---- 0x15a18  -_DIBubbleView_speedBand_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_speedBand_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_speedBand);
}

/* ---- 0x15a28  -_DIBubbleView_setSpeedBand:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setSpeedBand__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_speedBand,param_3);
  return;
}

/* ---- 0x15a3c  -_DIBubbleView_weatherSeparator_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherSeparator_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherSeparator);
}

/* ---- 0x15a4c  -_DIBubbleView_setWeatherSeparator:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherSeparator__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherSeparator,param_3);
  return;
}

/* ---- 0x15a60  -_DIBubbleView_forecastSeparator_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_forecastSeparator_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_forecastSeparator);
}

/* ---- 0x15a70  -_DIBubbleView_setForecastSeparator:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setForecastSeparator__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_forecastSeparator,param_3);
  return;
}

/* ---- 0x15a84  -_DIBubbleView_dateLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dateLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dateLabel);
}

/* ---- 0x15a94  -_DIBubbleView_setDateLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDateLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_dateLabel,param_3);
  return;
}

/* ---- 0x15aa8  -_DIBubbleView_lastDateLine_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_lastDateLine_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_lastDateLine);
}

/* ---- 0x15ab8  -_DIBubbleView_setLastDateLine:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setLastDateLine__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x15ac4  -_DIBubbleView_lastTimeLine_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_lastTimeLine_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_lastTimeLine);
}

/* ---- 0x15ad4  -_DIBubbleView_setLastTimeLine:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setLastTimeLine__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x15ae0  -_DIBubbleView_lastLunar_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_lastLunar_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_lastLunar);
}

/* ---- 0x15af0  -_DIBubbleView_setLastLunar:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setLastLunar__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x15afc  -_DIBubbleView_timeLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_timeLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_timeLabel);
}

/* ---- 0x15b0c  -_DIBubbleView_setTimeLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setTimeLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_timeLabel,param_3);
  return;
}

/* ---- 0x15b20  -_DIBubbleView_headerStyle_ ---- */
/* Function Stack Size: 0x10 bytes */

long_long DIBubbleView::__DIBubbleView_headerStyle_(ID param_1,SEL param_2)

{
  return *(long_long *)(param_1 + (long)_headerStyle);
}

/* ---- 0x15b30  -_DIBubbleView_weatherIconView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherIconView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherIconView);
}

/* ---- 0x15b40  -_DIBubbleView_setWeatherIconView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherIconView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherIconView,param_3);
  return;
}

/* ---- 0x15b54  -_DIBubbleView_rawWeatherIcon_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_rawWeatherIcon_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_rawWeatherIcon);
}

/* ---- 0x15b64  -_DIBubbleView_setRawWeatherIcon:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setRawWeatherIcon__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_rawWeatherIcon,param_3);
  return;
}

/* ---- 0x15b78  -_DIBubbleView_weatherMainLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherMainLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherMainLabel);
}

/* ---- 0x15b88  -_DIBubbleView_setWeatherMainLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherMainLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherMainLabel,param_3);
  return;
}

/* ---- 0x15b9c  -_DIBubbleView_weatherDescLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherDescLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherDescLabel);
}

/* ---- 0x15bac  -_DIBubbleView_setWeatherDescLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherDescLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherDescLabel,param_3);
  return;
}

/* ---- 0x15bc0  -_DIBubbleView_weatherRangeLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherRangeLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherRangeLabel);
}

/* ---- 0x15bd0  -_DIBubbleView_setWeatherRangeLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherRangeLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherRangeLabel,param_3);
  return;
}

/* ---- 0x15be4  -_DIBubbleView_locationPinView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_locationPinView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_locationPinView);
}

/* ---- 0x15bf4  -_DIBubbleView_setLocationPinView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setLocationPinView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_locationPinView,param_3);
  return;
}

/* ---- 0x15c08  -_DIBubbleView_cityLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_cityLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_cityLabel);
}

/* ---- 0x15c18  -_DIBubbleView_setCityLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setCityLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_cityLabel,param_3);
  return;
}

/* ---- 0x15c2c  -_DIBubbleView_aqiBadgeView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_aqiBadgeView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_aqiBadgeView);
}

/* ---- 0x15c3c  -_DIBubbleView_setAqiBadgeView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setAqiBadgeView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_aqiBadgeView,param_3);
  return;
}

/* ---- 0x15c50  -_DIBubbleView_aqiDotView_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_aqiDotView_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_aqiDotView);
}

/* ---- 0x15c60  -_DIBubbleView_setAqiDotView:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setAqiDotView__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_aqiDotView,param_3);
  return;
}

/* ---- 0x15c74  -_DIBubbleView_weatherAQILabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherAQILabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherAQILabel);
}

/* ---- 0x15c84  -_DIBubbleView_setWeatherAQILabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherAQILabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherAQILabel,param_3);
  return;
}

/* ---- 0x15c98  -_DIBubbleView_weatherTrendLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherTrendLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherTrendLabel);
}

/* ---- 0x15ca8  -_DIBubbleView_setWeatherTrendLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherTrendLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherTrendLabel,param_3);
  return;
}

/* ---- 0x15cbc  -_DIBubbleView_weatherUpdateLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_weatherUpdateLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_weatherUpdateLabel);
}

/* ---- 0x15ccc  -_DIBubbleView_setWeatherUpdateLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setWeatherUpdateLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_weatherUpdateLabel,param_3);
  return;
}

/* ---- 0x15ce0  -_DIBubbleView_speedLabel_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_speedLabel_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_speedLabel);
}

/* ---- 0x15cf0  -_DIBubbleView_setSpeedLabel:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setSpeedLabel__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_speedLabel,param_3);
  return;
}

/* ---- 0x15d04  -_DIBubbleView_holidayPill_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_holidayPill_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_holidayPill);
}

/* ---- 0x15d14  -_DIBubbleView_setHolidayPill:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setHolidayPill__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_holidayPill,param_3);
  return;
}

/* ---- 0x15d28  -_DIBubbleView_systemToolsCard_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_systemToolsCard_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_systemToolsCard);
}

/* ---- 0x15d38  -_DIBubbleView_setSystemToolsCard:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setSystemToolsCard__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_systemToolsCard,param_3);
  return;
}

/* ---- 0x15d4c  -_DIBubbleView_holidayCountdowns_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_holidayCountdowns_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_holidayCountdowns);
}

/* ---- 0x15d5c  -_DIBubbleView_setHolidayCountdowns:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setHolidayCountdowns__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x15d68  -_DIBubbleView_holidayLoading_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIBubbleView::__DIBubbleView_holidayLoading_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_holidayLoading);
}

/* ---- 0x15d78  -_DIBubbleView_holidayRowCount_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DIBubbleView::__DIBubbleView_holidayRowCount_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + (long)_holidayRowCount);
}

/* ---- 0x15d88  -_DIBubbleView_setHolidayRowCount:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setHolidayRowCount__
               (ID param_1,SEL param_2,unsigned_long_long param_3)

{
  *(unsigned_long_long *)(param_1 + (long)_holidayRowCount) = param_3;
  return;
}

/* ---- 0x15d98  -_DIBubbleView_weatherVisible_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIBubbleView::__DIBubbleView_weatherVisible_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_weatherVisible);
}

/* ---- 0x15da8  -_DIBubbleView_networkSpeedVisible_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIBubbleView::__DIBubbleView_networkSpeedVisible_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_networkSpeedVisible);
}

/* ---- 0x15db8  -_DIBubbleView_systemToolsMask_ ---- */
/* Function Stack Size: 0x10 bytes */

unsigned_long_long DIBubbleView::__DIBubbleView_systemToolsMask_(ID param_1,SEL param_2)

{
  return *(unsigned_long_long *)(param_1 + (long)_systemToolsMask);
}

/* ---- 0x15dc8  -_DIBubbleView_weatherHasData_ ---- */
/* Function Stack Size: 0x10 bytes */

bool DIBubbleView::__DIBubbleView_weatherHasData_(ID param_1,SEL param_2)

{
  return (bool)*(byte *)(param_1 + (long)_weatherHasData);
}

/* ---- 0x15dd8  -_DIBubbleView_setWeatherHasData:_ ---- */
/* Function Stack Size: 0x14 bytes */

void DIBubbleView::__DIBubbleView_setWeatherHasData__(ID param_1,SEL param_2,bool param_3)

{
  *(char *)(param_1 + (long)_weatherHasData) = (char)param_3;
  return;
}

/* ---- 0x15de8  -_DIBubbleView_dailyForecasts_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dailyForecasts_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dailyForecasts);
}

/* ---- 0x15df8  -_DIBubbleView_setDailyForecasts:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDailyForecasts__(ID param_1,SEL param_2,ID param_3)

{
  _objc_setProperty_nonatomic_copy();
  return;
}

/* ---- 0x15e04  -_DIBubbleView_dayLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dayLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dayLabels);
}

/* ---- 0x15e14  -_DIBubbleView_setDayLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDayLabels__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_dayLabels,param_3);
  return;
}

/* ---- 0x15e28  -_DIBubbleView_dayIcons_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dayIcons_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dayIcons);
}

/* ---- 0x15e38  -_DIBubbleView_setDayIcons:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDayIcons__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_dayIcons,param_3);
  return;
}

/* ---- 0x15e4c  -_DIBubbleView_dayLowLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dayLowLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dayLowLabels);
}

/* ---- 0x15e5c  -_DIBubbleView_setDayLowLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDayLowLabels__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_dayLowLabels,param_3);
  return;
}

/* ---- 0x15e70  -_DIBubbleView_dayHighLabels_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dayHighLabels_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dayHighLabels);
}

/* ---- 0x15e80  -_DIBubbleView_setDayHighLabels:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDayHighLabels__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_dayHighLabels,param_3);
  return;
}

/* ---- 0x15e94  -_DIBubbleView_dayBars_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_dayBars_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_dayBars);
}

/* ---- 0x15ea4  -_DIBubbleView_setDayBars:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setDayBars__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_dayBars,param_3);
  return;
}

/* ---- 0x15eb8  -_DIBubbleView_shapeMask_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_shapeMask_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_shapeMask);
}

/* ---- 0x15ec8  -_DIBubbleView_setShapeMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setShapeMask__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_shapeMask,param_3);
  return;
}

/* ---- 0x15edc  -_DIBubbleView_cardMask_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_cardMask_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_cardMask);
}

/* ---- 0x15eec  -_DIBubbleView_setCardMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setCardMask__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_cardMask,param_3);
  return;
}

/* ---- 0x15f00  -_DIBubbleView_arrowMask_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_arrowMask_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_arrowMask);
}

/* ---- 0x15f10  -_DIBubbleView_setArrowMask:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setArrowMask__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_arrowMask,param_3);
  return;
}

/* ---- 0x15f24  -_DIBubbleView_arrowX_ ---- */
/* Function Stack Size: 0x10 bytes */

double DIBubbleView::__DIBubbleView_arrowX_(ID param_1,SEL param_2)

{
  return *(double *)(param_1 + (long)_arrowX);
}

/* ---- 0x15f34  -_DIBubbleView_setArrowX:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setArrowX__(ID param_1,SEL param_2,double param_3)

{
  *(double *)(param_1 + (long)_arrowX) = param_3;
  return;
}

/* ---- 0x15f44  -_DIBubbleView_swipeUpGesture_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_swipeUpGesture_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_swipeUpGesture);
}

/* ---- 0x15f54  -_DIBubbleView_setSwipeUpGesture:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setSwipeUpGesture__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_swipeUpGesture,param_3);
  return;
}

/* ---- 0x15f68  -_DIBubbleView_tapGesture_ ---- */
/* Function Stack Size: 0x10 bytes */

ID DIBubbleView::__DIBubbleView_tapGesture_(ID param_1,SEL param_2)

{
  return *(ID *)(param_1 + (long)_tapGesture);
}

/* ---- 0x15f78  -_DIBubbleView_setTapGesture:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIBubbleView::__DIBubbleView_setTapGesture__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeStrong(param_1 + (long)_tapGesture,param_3);
  return;
}

/* ---- 0x15f8c  -_DIBubbleView_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIBubbleView::__DIBubbleView__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_storeStrong(param_1 + (long)_tapGesture,0);
  _objc_storeStrong(param_1 + (long)_swipeUpGesture,0);
  _objc_storeStrong(param_1 + (long)_arrowMask,0);
  _objc_storeStrong(param_1 + (long)_cardMask,0);
  _objc_storeStrong(param_1 + (long)_shapeMask,0);
  _objc_storeStrong(param_1 + (long)_dayBars,0);
  _objc_storeStrong(param_1 + (long)_dayHighLabels,0);
  _objc_storeStrong(param_1 + (long)_dayLowLabels,0);
  _objc_storeStrong(param_1 + (long)_dayIcons,0);
  _objc_storeStrong(param_1 + (long)_dayLabels,0);
  _objc_storeStrong(param_1 + (long)_dailyForecasts,0);
  _objc_storeStrong(param_1 + (long)_holidayCountdowns,0);
  _objc_storeStrong(param_1 + (long)_systemToolsCard,0);
  _objc_storeStrong(param_1 + (long)_holidayPill,0);
  _objc_storeStrong(param_1 + (long)_speedLabel,0);
  _objc_storeStrong(param_1 + (long)_weatherUpdateLabel,0);
  _objc_storeStrong(param_1 + (long)_weatherTrendLabel,0);
  _objc_storeStrong(param_1 + (long)_weatherAQILabel,0);
  _objc_storeStrong(param_1 + (long)_aqiDotView,0);
  _objc_storeStrong(param_1 + (long)_aqiBadgeView,0);
  _objc_storeStrong(param_1 + (long)_cityLabel,0);
  _objc_storeStrong(param_1 + (long)_locationPinView,0);
  _objc_storeStrong(param_1 + (long)_weatherRangeLabel,0);
  _objc_storeStrong(param_1 + (long)_weatherDescLabel,0);
  _objc_storeStrong(param_1 + (long)_weatherMainLabel,0);
  _objc_storeStrong(param_1 + (long)_rawWeatherIcon,0);
  _objc_storeStrong(param_1 + (long)_weatherIconView,0);
  _objc_storeStrong(param_1 + (long)_timeLabel,0);
  _objc_storeStrong(param_1 + (long)_lastLunar,0);
  _objc_storeStrong(param_1 + (long)_lastTimeLine,0);
  _objc_storeStrong(param_1 + (long)_lastDateLine,0);
  _objc_storeStrong(param_1 + (long)_dateLabel,0);
  _objc_storeStrong(param_1 + (long)_forecastSeparator,0);
  _objc_storeStrong(param_1 + (long)_weatherSeparator,0);
  _objc_storeStrong(param_1 + (long)_speedBand,0);
  _objc_storeStrong(param_1 + (long)_tintView,0);
  _objc_storeStrong(param_1 + (long)_blurView,0);
  _objc_storeStrong(param_1 + (long)_contentView,0);
  _objc_storeStrong(param_1 + (long)_onPreferredSizeChanged,0);
  _objc_storeStrong(param_1 + (long)_onSwipeUpDismiss,0);
  return;
}
