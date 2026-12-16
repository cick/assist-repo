//
//  DIOverlayRootView —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x832c  -_DIOverlayRootView_pointInside:withEvent:_ ---- */
/* Function Stack Size: 0x28 bytes */

bool __thiscall
DIOverlayRootView::__DIOverlayRootView_pointInside_withEvent__
          (DIOverlayRootView *this,ID param_1,SEL param_2,CGPoint param_3,ID param_4)

{
  int iVar1;
  bool bVar2;
  undefined8 uVar3;
  long lVar4;
  long lVar5;
  ulong uVar6;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  double dVar7;
  
  uVar3 = _objc_retain(param_2);
  objcMsg_overlay(this);
  lVar4 = _objc_retainAutoreleasedReturnValue();
  if (lVar4 == 0) {
    bVar2 = 0;
  }
  else {
    iVar1 = objcMsg_passThroughOutsideBubble(lVar4);
    if (iVar1 == 0) {
      bVar2 = 1;
    }
    else {
      objcMsg_bubbleView(lVar4);
      lVar5 = _objc_retainAutoreleasedReturnValue();
      if (((lVar5 == 0) || (uVar6 = objcMsg_isHidden(lVar5), (uVar6 & 1) != 0)) ||
         (dVar7 = (double)objcMsg_alpha(lVar5), dVar7 <= 0.01)) {
        bVar2 = 0;
      }
      else {
        objcMsg_convertPoint_toView_(param_3.field0_0x0,param_3.field1_0x8,this,extraout_x1,lVar5);
        bVar2 = objcMsg_pointInside_withEvent_(lVar5,extraout_x1_00,uVar3);
      }
      _objc_release(lVar5);
    }
  }
  _objc_release(lVar4);
  _objc_release(uVar3);
  return bVar2;
}

/* ---- 0x8424  -_DIOverlayRootView_touchesEnded:withEvent:_ ---- */
/* Function Stack Size: 0x20 bytes */

void DIOverlayRootView::__DIOverlayRootView_touchesEnded_withEvent__
               (ID param_1,SEL param_2,ID param_3,ID param_4)

{
  undefined8 uVar1;
  long lVar2;
  ulong uVar3;
  long lVar4;
  long lVar5;
  undefined8 uVar6;
  undefined auVar7 [16];
  
  uVar1 = _objc_retain(param_3);
  objcMsg_overlay(param_1);
  lVar2 = _objc_retainAutoreleasedReturnValue();
  if ((lVar2 == 0) || (uVar3 = objcMsg_passThroughOutsideBubble(lVar2), (uVar3 & 1) != 0)) goto LAB_0000853c;
  objcMsg_anyObject(uVar1);
  lVar4 = _objc_retainAutoreleasedReturnValue();
  if (lVar4 == 0) {
LAB_000084f4:
    objcMsg_onTapOutside(lVar2);
    lVar5 = _objc_retainAutoreleasedReturnValue();
    _objc_release();
    if (lVar5 != 0) {
      objcMsg_onTapOutside(lVar2);
      lVar5 = _objc_retainAutoreleasedReturnValue();
      (**(code **)(lVar5 + 0x10))();
      _objc_release(lVar5);
    }
  }
  else {
    objcMsg_bubbleView(lVar2);
    lVar5 = _objc_retainAutoreleasedReturnValue();
    if (lVar5 == 0) goto LAB_000084f4;
    objcMsg_view(lVar4);
    uVar6 = _objc_retainAutoreleasedReturnValue();
    objcMsg_bubbleView(lVar2);
    auVar7 = _objc_retainAutoreleasedReturnValue();
    uVar3 = objcMsg_isDescendantOfView_(uVar6,auVar7._8_8_,auVar7._0_8_);
    _objc_release(auVar7._0_8_);
    _objc_release(uVar6);
    _objc_release(lVar5);
    if ((uVar3 & 1) == 0) goto LAB_000084f4;
  }
  _objc_release(lVar4);
LAB_0000853c:
  _objc_release(lVar2);
  _objc_release(uVar1);
  return;
}

/* ---- 0x8560  -_DIOverlayRootView_layoutSubviews_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIOverlayRootView::__DIOverlayRootView_layoutSubviews_(ID param_1,SEL param_2)

{
  undefined8 uVar1;
  long lVar2;
  ID local_40;
  class_t *pcStack_38;
  
  pcStack_38 = &objc::class_t::DIOverlayRootView;
  local_40 = param_1;
  _objc_msgSendSuper2(&local_40,"layoutSubviews");
  objcMsg_overlay(param_1);
  uVar1 = _objc_retainAutoreleasedReturnValue();
  objcMsg_onLayout();
  lVar2 = _objc_retainAutoreleasedReturnValue();
  _objc_release();
  _objc_release(uVar1);
  if (lVar2 != 0) {
    objcMsg_overlay(param_1);
    uVar1 = _objc_retainAutoreleasedReturnValue();
    objcMsg_onLayout();
    lVar2 = _objc_retainAutoreleasedReturnValue();
    (**(code **)(lVar2 + 0x10))();
    _objc_release(lVar2);
    _objc_release(uVar1);
  }
  return;
}

/* ---- 0x8618  -_DIOverlayRootView_overlay_ ---- */
/* Function Stack Size: 0x10 bytes */

int DIOverlayRootView::__DIOverlayRootView_overlay_(WINDOW *param_1,WINDOW *param_2)

{
  int iVar1;
  
  _objc_loadWeakRetained(param_1 + _overlay);
  iVar1 = _objc_autoreleaseReturnValue();
  return iVar1;
}

/* ---- 0x8638  -_DIOverlayRootView_setOverlay:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIOverlayRootView::__DIOverlayRootView_setOverlay__(ID param_1,SEL param_2,ID param_3)

{
  _objc_storeWeak(param_1 + (long)_overlay,param_3);
  return;
}

/* ---- 0x864c  -_DIOverlayRootView_.cxx_destruct_ ---- */
/* Function Stack Size: 0x10 bytes */

void DIOverlayRootView::__DIOverlayRootView__cxx_destruct_(ID param_1,SEL param_2)

{
  _objc_destroyWeak(param_1 + (long)_overlay);
  return;
}
