//
//  DIClockTapTarget —— 反编译伪代码（Ghidra）
//  仅作翻译参考，不是可编译源码
//

/* ---- 0x23460  -_DIClockTapTarget_handleTap:_ ---- */
/* Function Stack Size: 0x18 bytes */

void DIClockTapTarget::__DIClockTapTarget_handleTap__(ID param_1,SEL param_2,ID param_3)

{
  bool bVar1;
  bool bVar2;
  undefined *puVar3;
  bool bVar4;
  int iVar5;
  undefined8 uVar6;
  long lVar7;
  long lVar8;
  undefined8 uVar9;
  undefined8 uVar10;
  long lVar11;
  undefined8 uVar12;
  undefined8 uVar13;
  undefined8 uVar14;
  undefined8 extraout_x1;
  undefined8 extraout_x1_00;
  undefined8 uVar15;
  undefined8 in_d1;
  double in_d2;
  double dVar16;
  double in_d3;
  double dVar17;
  undefined8 uVar18;
  ulong uVar19;
  ulong uVar20;
  undefined8 local_e0;
  ulong uStack_d8;
  ulong local_d0;
  undefined8 local_c8;
  undefined8 uStack_c0;
  double local_b8;
  double dStack_b0;
  undefined local_a8;
  
  uVar6 = _objc_retain(param_3);
  lVar7 = objcMsg_state();
  if (lVar7 == 3 && DAT_000660e0 != '\0') {
    lVar7 = _objc_retainBlock(DAT_00066388);
    if (lVar7 != 0) {
      objcMsg_view(uVar6);
      lVar8 = _objc_retainAutoreleasedReturnValue();
      objcMsg_window();
      uVar9 = _objc_retainAutoreleasedReturnValue();
      objcMsg_windowScene();
      uVar10 = _objc_retainAutoreleasedReturnValue();
      objcMsg_screen(uVar9);
      lVar11 = _objc_retainAutoreleasedReturnValue();
      if (lVar11 == 0) {
        objcMsg_mainScreen(&_OBJC_CLASS___UIScreen);
        uVar12 = _objc_retainAutoreleasedReturnValue();
      }
      else {
        uVar12 = _objc_retain(lVar11);
      }
      _objc_release(lVar11);
      objcMsg_fixedCoordinateSpace(uVar12);
      lVar11 = _objc_retainAutoreleasedReturnValue();
      objcMsg_bounds();
      dVar16 = in_d2;
      dVar17 = in_d3;
      uVar13 = _DIOrientationOfView(lVar8);
      puVar3 = PTR__CGRectZero_000500f8;
      bVar1 = false;
      uVar18 = *(undefined8 *)PTR__CGRectZero_000500f8;
      uStack_c0 = *(undefined8 *)(PTR__CGRectZero_000500f8 + 8);
      local_b8 = *(double *)(PTR__CGRectZero_000500f8 + 0x10);
      dStack_b0 = *(double *)(PTR__CGRectZero_000500f8 + 0x18);
      uVar19 = 0;
      if (((lVar8 == 0) || (lVar11 == 0)) || (in_d2 <= 0.0)) {
        uVar20 = 0;
      }
      else {
        uVar20 = 0;
        if (0.0 < in_d3) {
          objcMsg_bounds(lVar8);
          objcMsg_convertRect_toCoordinateSpace_(lVar8,extraout_x1,lVar11);
          uVar18 = _DIRectFromFixedToOriented(uVar13);
          objcMsg_superview(lVar8);
          uVar14 = _objc_retainAutoreleasedReturnValue();
          uStack_d8 = *(ulong *)(puVar3 + 8);
          local_e0 = *(undefined8 *)puVar3;
          local_c8 = *(undefined8 *)(puVar3 + 0x18);
          local_d0 = *(ulong *)(puVar3 + 0x10);
          iVar5 = FUN_000237d4(uVar14,&local_e0);
          if (iVar5 == 0) {
            uVar19 = _CGRectGetMidX(uVar18,in_d1,dVar16,dVar17);
            uVar20 = _CGRectGetMaxY(uVar18,in_d1,dVar16,dVar17);
            if (((uVar19 == 0xffffffffffffffff || (long)(uVar19 + 1) < 0 != SCARRY8(uVar19,1)) ||
                0x3fe < (uVar19 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35) &&
                0xffffffffffffe < uVar19 - 1) {
              uVar19 = 0;
            }
            bVar4 = (uVar20 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35 < 0x3ff;
            bVar2 = uVar20 - 1 < 0xfffffffffffff;
            bVar1 = bVar4 && -1 < (long)uVar20 || bVar2;
            if ((!bVar4 || -1 >= (long)uVar20) && !bVar2) {
              uVar20 = 0;
            }
          }
          else {
            uVar15 = _CGRectGetMidX(local_e0,uStack_d8,local_d0,local_c8);
            uVar20 = _CGRectGetMaxY(local_e0,uStack_d8,local_d0,local_c8);
            objcMsg_convertPoint_toCoordinateSpace_(uVar15,uVar14,extraout_x1_00,lVar11);
            uVar19 = _DIPointFromFixedToOriented(uVar13);
            if (((uVar19 == 0xffffffffffffffff || (long)(uVar19 + 1) < 0 != SCARRY8(uVar19,1)) ||
                0x3fe < (uVar19 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35) &&
                0xffffffffffffe < uVar19 - 1) {
              uVar19 = 0;
            }
            bVar4 = (uVar20 & 0x7fffffffffffffff) + 0xfff0000000000000 >> 0x35 < 0x3ff;
            bVar2 = uVar20 - 1 < 0xfffffffffffff;
            bVar1 = bVar4 && -1 < (long)uVar20 || bVar2;
            if ((!bVar4 || -1 >= (long)uVar20) && !bVar2) {
              uVar20 = 0;
            }
          }
          _objc_release(uVar14);
          uStack_c0 = in_d1;
          local_b8 = dVar16;
          dStack_b0 = dVar17;
        }
      }
      local_e0 = uVar13;
      uStack_d8 = uVar19;
      local_d0 = uVar20;
      local_c8 = uVar18;
      local_a8 = bVar1;
      (**(code **)(lVar7 + 0x10))(lVar7,uVar10,&local_e0);
      _objc_release(lVar11);
      _objc_release(uVar12);
      _objc_release(uVar10);
      _objc_release(uVar9);
      _objc_release(lVar8);
    }
    _objc_release(lVar7);
  }
  _objc_release(uVar6);
  return;
}

/* ---- 0x23b08  -_DIClockTapTarget_gestureRecognizer:shouldRecognizeSimultaneouslyWithGestureRecognizer:_ ---- */
/* Function Stack Size: 0x20 bytes */

bool DIClockTapTarget::
     __DIClockTapTarget_gestureRecognizer_shouldRecognizeSimultaneouslyWithGestureRecognizer__
               (ID param_1,SEL param_2,ID param_3,ID param_4)

{
  return 0;
}
