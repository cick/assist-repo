#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
mkplists.py —— 按原版电话助手 CallAssistSetting.bundle 的 plist 格式，
生成 CallAssistStatusBar v2 设置面板的 5 个页面 plist。

原版格式（每个页面一个 plist）：

    <dict>
      <key>items</key><array>
        <dict>
          <key>cell</key><string>PSSwitchCell</string>        <!-- 框架 cell 类型 -->
          <key>cellClass</key><string>CACSwitchCell</string>  <!-- 自定义渲染类 -->
          <key>label</key><string>时间格式总开</string>
          <key>subtitle</key><string>多行灰色副标题</string>
          <key>key</key><string>ShowTime</string>
          <key>default</key><true/>
          <key>defaults</key><string>com.dev.callassiststatusbar</string>
          <key>PostNotification</key><string>...</string>
        </dict>
      </array>
      <key>title</key><string>时间和网速</string>
    </dict>

文案：优先从原版 zh_CN.lproj/*.strings 里取（保证与原版一字不差）。
"""

import os
import re
import plistlib

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
OUT = os.path.join(PROJ, "prefs", "Resources")

ARTIFACT_STRINGS = (
    "/Users/mac/WorkBuddy/2026-09-12-23-25-18/callassist-reverse/artifacts/data/"
    "Library/PreferenceBundles/CallAssistSetting.bundle/zh_CN.lproj"
)

DOMAIN = "com.dev.callassiststatusbar"
NOTIFY = "com.dev.callassiststatusbar/prefs"

SW, SL, SB = "CACSwitchCell", "CACSliderCell", "CACStepperCell"
ED = "CACEditorCell"


# ─────────────────────────────────────────── 原版本地化表

def load_strings():
    """解析原版 zh_CN.lproj/*.strings（旧式 OpenStep 格式，非 XML plist）"""
    cache = {}

    def unescape(s):
        out, i = [], 0
        while i < len(s):
            c = s[i]
            if c == "\\" and i + 1 < len(s):
                n = s[i + 1]
                if n == "n":
                    out.append("\n"); i += 2; continue
                if n == "t":
                    out.append("\t"); i += 2; continue
                if n == "r":
                    out.append("\r"); i += 2; continue
                if n in ('"', "\\", "'"):
                    out.append(n); i += 2; continue
                if n == "U" and i + 5 < len(s):
                    try:
                        out.append(chr(int(s[i + 2:i + 6], 16))); i += 6; continue
                    except ValueError:
                        pass
                out.append(n); i += 2; continue
            out.append(c); i += 1
        return "".join(out)

    def one(name):
        path = os.path.join(ARTIFACT_STRINGS, name)
        if not os.path.exists(path):
            return {}
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            text = f.read()
        text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)          # 块注释
        text = re.sub(r"(?m)^\s*//[^\n]*$", "", text)              # 行注释
        out = {}
        for m in re.finditer(r'"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;',
                             text, flags=re.S):
            out[unescape(m.group(1))] = unescape(m.group(2))
        return out

    for n in ("CallAssistStatusBar.strings", "CallAssistStatusBarTimers.strings",
              "CallAssistStatusBarBattery.strings", "CallAssistStatusBarIcon.strings",
              "CallAssistStatusBarCommon.strings", "CallAssistSetting.strings"):
        try:
            got = one(n)
            cache.update(got)
            print("  · %-34s %d 条" % (n, len(got)))
        except Exception as e:
            print("  ! 读取 %s 失败: %s" % (n, e))
    return cache


S_ = load_strings()


def T(key, fallback=None):
    """取原版文案；取不到就用 fallback / key 本身。"""
    v = S_.get(key)
    if isinstance(v, str) and v.strip():
        return v
    return fallback if fallback is not None else key


# ─────────────────────────────────────────── item 构造器

def group(label=None, footer=None):
    d = {"cell": "PSGroupCell"}
    if label:
        d["label"] = label
    if footer:
        d["footerText"] = footer
    return d


def link(label, detail, icon=None):
    d = {"cell": "PSLinkCell", "label": label, "detail": detail, "isController": True}
    if icon:
        d["icon"] = icon
    return d


def sw(key, label, subtitle=None, default=False):
    """开关 + 多行副标题（对应原版 ZSPSSwitchCell）"""
    d = {
        "cell": "PSSwitchCell",
        "cellClass": SW,
        "label": label,
        "key": key,
        "default": bool(default),
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if subtitle:
        d["subtitle"] = subtitle
    return d


def slider(key, label, default, lo, hi, step=0.01):
    """标题 − ──滑块── ＋ 数值（对应原版 ZSSliderCell）"""
    return {
        "cell": "PSSliderCell",
        "cellClass": SL,
        "label": label,
        "key": key,
        "default": round(float(default), 2),
        "min": round(float(lo), 2),
        "max": round(float(hi), 2),
        "stepValue": step,
        "showValue": True,
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }


def stepper(key, label, default, lo, hi, step=1, subtitle=None):
    """标题/副标题 + 数值 − ＋（对应原版 ZSEditTextCell）"""
    d = {
        "cell": "PSEditTextCell",
        "cellClass": SB,
        "label": label,
        "key": key,
        "default": int(default),
        "min": int(lo),
        "max": int(hi),
        "stepValue": step,
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if subtitle:
        d["subtitle"] = subtitle
    return d


def seg(key, titles, values, default, label=None):
    d = {
        "cell": "PSSegmentCell",
        "key": key,
        "default": int(default),
        "validTitles": list(titles),
        "validValues": [int(v) for v in values],
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if label:
        d["label"] = label
    return d


def edit(key, label, default="", placeholder=None, height=None):
    """普通单行输入（框架原生 PSEditTextCell）"""
    d = {
        "cell": "PSEditTextCell",
        "label": label,
        "key": key,
        "default": default,
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if placeholder:
        d["placeholder"] = placeholder
    if height:
        d["height"] = str(height)
    return d


def editor(key, default, placeholder=None, height=180):
    """深色多行编辑框（对应原版 ZSCallAssistCell）"""
    d = {
        "cellClass": ED,
        "key": key,
        "default": default,
        "height": str(height),
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if placeholder:
        d["placeholder"] = placeholder
    return d


def page(title, items):
    return {"items": items, "title": title}


def groupml(tkey, fallback=None):
    """原版有些分组标题是多行的：首行当 label，其余当 footer（多行 label 会被裁）"""
    full = T(tkey, fallback)
    lines = full.split("\n")
    return group(lines[0] if lines and lines[0].strip() else None,
                 "\n".join(lines[1:]).strip() or None)


def btn(label, action, height=None):
    """PSButtonCell：点击后把 selector 发给控制器"""
    d = {"cell": "PSButtonCell", "label": label, "action": action, "alignment": 2}
    if height:
        d["height"] = str(height)
    return d


def stepperf(key, label, default, lo, hi, step, subtitle=None, placeholder=None):
    """支持小数的 ± 步进器（default 给字符串 → 单元格按浮点显示/写入）"""
    d = {
        "cell": "PSEditTextCell",
        "cellClass": SB,
        "label": label,
        "key": key,
        "default": str(default),
        "min": lo,
        "max": hi,
        "stepValue": step,
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if subtitle:
        d["subtitle"] = subtitle
    if placeholder:
        d["placeholder"] = placeholder
    return d


def stepperp(key, label, default, lo, hi, step=1, placeholder=None):
    """只有 placeholder 没有 subtitle 的步进器（原版大量使用这种）"""
    d = {
        "cell": "PSEditTextCell",
        "cellClass": SB,
        "label": label,
        "key": key,
        "default": int(default),
        "min": int(lo),
        "max": int(hi),
        "stepValue": step,
        "defaults": DOMAIN,
        "PostNotification": NOTIFY,
    }
    if placeholder:
        d["placeholder"] = placeholder
    return d


# ─────────────────────────────────────────── 页面 1：状态栏和图标（根页）

root = page("状态栏和图标", [
    group("CallAssist 状态栏与图标",
          "打开「启用」后注销（Respring）生效。下面四组对应原版「状态栏和图标」的子功能。"),
    sw("Enabled", "启用",
       "总开关。关闭后叠加层不显示，状态栏保持原生外观。", False),

    group(),
    link("时间和网速", "CACStatusBarTimers"),
    group(),
    link("状态栏电池", "CACStatusBarBattery"),
    group(),
    link("状态栏图标", "CACStatusBarIcon"),
    group(),
    link("状态栏通用", "CACStatusBarCommon"),

    group(footer="学习/研究用途，仿写原版状态栏与图标模块，不含任何激活或授权逻辑。"
                 "右上角「注销」可随时重启桌面使设置生效。"),
])


# ─────────────────────────────────────────── 页面 2：时间和网速（与原版 1:1）

# 说明：本页 block 的键名 / 文案 / 默认值 / 取值 / cell 类型
# 全部照原版 CallAssistStatusBarTimers.plist 逐项还原（原版 66 项，
# 我们只额外加了一行「隐藏原机时间」，用于在极端情况下兜底）。

_BTN_COLOR   = "pickerColorWell"
_BTN_STYLE   = "getTimeStyle"
_BTN_HELP    = "cacFormatHelp"
_BTN_RESET   = "reSetOrigin"

timers = page(T("TIME_AND_INTERNET_SPEED", "时间和网速"), [
    groupml("FOR_BANGS_MODELS_MASTER_SWITCH",
            "刘海/灵动岛机型专用(总开关)"),

    # ── 时间 ──
    # ★ v0.7.0：时间已改成「接管系统自己的时间标签」（CACTimeHook），
    #   不再需要「隐藏原机时间」这个补丁开关 —— 结构上就不可能出现两个时间。
    #   这里删掉该项，页面条目数回到与原版完全一致的 66 项。
    sw("isShowTimeText", T("IS_NOSHOW_TIMETEXT", "时间格式总开"),
       T("IS_NOSHOW_TIMETEXT_SUBTITLE"), False),
    sw("isShowTimeEnglish", T("TIME_ENGLISH_LANGUAGE", "时间英文语言"),
       T("TIME_ENGLISH_LANGUAGE_SUBTITLE"), False),
    seg("timeFormat",
        [T("Format1", "格式一"), T("Format2", "格式二"), T("Format3", "格式三"),
         T("Format4", "格式四"), T("Format5", "格式五"), T("NOFormat", "无格式")],
        [0, 1, 2, 3, 4, 5], 4),
    sw("isTimeFormatSwitch", T("CUSTOM_FORMAT_SWITCH", "自定格式开关"),
       T("CUSTOM_FORMAT_SWITCH_SUBTITLE"), False),
    sw("TimeFrameSet", T("TIME_MODULE", "时间独立模块"),
       T("TIME_MODULE_SUBTITLE"), False),
    sw("isFollowSmartIsland", T("模块跟随灵动", "模块跟随灵动"),
       T("开启后,时间左右位置将不参与调整,会自动调整与灵动岛的间距\n"
         "注意:非灵动岛机型,请不要打开此开关"), False),
    sw("isLockScreenShowTime", T("TIME_LOCK_SCREEN_DISPLAY", "时间锁屏显示"),
       T("TIME_LOCK_SCREEN_DISPLAY_SUBTITLE"), False),
    sw("isShowTimeLableBorder", T("SHOW_DEBUG_BORDER", "显示调试边框"),
       T("SHOW_DEBUG_BORDER_SUBTITLE"), False),
    slider("timeFrameScaling", "时间整体缩放", 1.0, 0.2, 1.0, 0.01),
    stepper("timelineSpacing", T("TIME_OVERALL_LINE_SPACING", "时间整体行距"),
            0, -100, 100, 1, T("可以是负数, 正值扩大,负值缩小")),
    stepper("timeFrameOriginTop", T("TIME_OVERALL_POSITION_TOP", "时间位置上下"),
            0, -9999, 9999, 1, T("可以是负数, 数值越大向下,数值越小向下")),
    stepper("timeFrameOriginLeft", T("TIME_OVERALL_POSITION_LEFT", "时间位置左右"),
            0, -9999, 9999, 1, T("可以是负数, 数值越大向右,数值越小向左")),
    stepper("timeFrameSizeWidth", T("OVERALL_SIZE_OF_TIME_WIDTH", "时间整体宽度"),
            100, 80, 9999, 1, T("可以是负数, 数值越大向右,数值越小向左")),
    stepper("timeFrameSizeHeight", T("OVERALL_SIZE_OF_TIME_HEIGHT", "时间整体高度"),
            60, 35, 796, 1, T("可以是负数, 数值越大向右,数值越小向左")),
    edit("timeAlignment", T("TIME_ALIGNMENT", "时间对齐方式"),
         "1", T("TIME_ALIGNMENT_TIPS", "0居左,1居中,2居右")),
    editor("timeFormatParma", "{格式=HH:mm,大小=16,加粗=1}"),
    btn(T("拾取参考颜色", "拾取参考颜色"), _BTN_COLOR),
    btn(T("ONLINE_FORMAT_STYLE", "在线格式样式"), _BTN_STYLE),
    btn(T("TIME_FORMAT_DESCRIPTION", "时间格式说明"), _BTN_HELP, height=45),

    group(),

    # ── 网速 ──
    sw("isStateSpeed", T("INTERNET_SPEED_IN_THE_STATUS_BAR", "状态栏显网速"),
       T("INTERNET_SPEED_IN_THE_STATUS_BAR_SUBTITLE"), False),
    sw("isNoShowLockSpeed", T("LOCK_SCREEN_HIDE_DISPLAY", "锁屏隐藏显示"),
       T("LOCK_SCREEN_HIDE_DISPLAY_SUBTITLE"), False),
    sw("isShowSpeedLableBorder", T("SHOW_DEBUG_BORDER", "显示调试边框"),
       T("SHOW_DEBUG_BORDER_SUBTITLE"), False),
    sw("isNoSpeedHidden", T("HIDE_WHEN_THERE_IS_NO_SPEED", "无网速时隐藏"),
       T("HIDE_WHEN_THERE_IS_NO_SPEED_SUBTITLE"), False),
    sw("isShowUpSpeed", T("SHOW_UPLOAD_SPEED", "显示上传网速"),
       T("SHOW_UPLOAD_SPEED_SUBTITLE"), False),
    sw("isSpeedSwipeUpDown", T("交换显示位置", "交换显示位置"),
       "交换上传和下载的前后显示位置", False),
    sw("isSpeedNumberOfLines", T("双行显示网速", "双行显示网速"),
       "注意: 双行显示网速,是在显示上传网速时有效!\n"
       "可调整行距,负数为减小,正数为加大\n"
       "小技巧: 负数过多可以交换网速上传下载位置(如:-22)", False),
    stepper("SpeedLinesSize", T("网速文本行距", "网速文本行距"),
            0, -100, 100, 1, None),
    seg("SpeedTextAlignment",
        [T("ALIGNMENT_LEFT", "靠左排列"), T("ALIGNMENT_CENTER", "居中排列"),
         T("ALIGNMENT_RIGHT", "靠右排列")], [0, 1, 2], 0),
    sw("isShowSpeedBold", T("网速字体粗体", "网速字体粗体"),
       "状态栏网速标签字体以粗体显示", False),
    stepperf("speedTextFontWeight", T("SPEED_PREFIX_FONTWEIGHT", "网速字体粗细"),
             "0.5", 0, 1, 0.1, None, "支持小数如:-0.5 或 0.5"),
    seg("SpeedTextFormat", ["0.0K", "0.0K/s"], [1, 2], 2),
    edit("SpeedTextPrefix", T("SPEED_PREFIX_IDENTIFICATION", "网速前缀标识"),
         "", T("SPEED_PREFIX_IDENTIFICATION_TIPS", "标识以英文下的 , 进行分割")),
    stepper("SpeedSize", T("SPEED_FONT_SIZE", "网速字体大小"),
            10, 1, 48, 1, None),
    stepper("SpeedFremaWidth", T("网速整体宽度", "网速整体宽度"),
            200, -999, 999, 1, None),
    stepper("SpeedFremaHeight", T("网速整体高度", "网速整体高度"),
            14, -999, 999, 1, None),
    stepper("SpeedOriginY", T("SPEED_UP_AND_DOWN", "网速上下位置"),
            2, -796, 796, 1, None),
    stepper("SpeedOriginX", T("SPEED_LEFT_AND_RIGHT", "网速左右位置"),
            220, -9999, 9999, 1, None),

    group(),

    # ── 自定义运营商 / 数据标识 ──
    edit("CarrierName", T("CUSTOM_CARRIER_TEXT", "自定义运营商"),
         "", T("CUSTOM_CARRIER_TEXT_TIPS", "卡1自定义文本|留空不修改")),
    edit("CarrierName2", T("CUSTOM_CARRIER_TEXT", "自定义运营商"),
         "", T("CUSTOM_CARRIER_TEXT_TIPS2", "卡2自定义文本|留空不修改")),
    sw("isRep4GText", T("MODIFY_DATA_IDENTIFICATION", "修改数据标识"),
       T("MODIFY_DATA_IDENTIFICATION_SUBTITLE"), False),
    edit("SignalText", T("DATA_IDENTIFICATION_TEXT", "数据标识文本"),
         "", T("DATA_IDENTIFICATION_TEXT_TIPS", "如: 5G 或其他字符")),

    groupml("STATUS_BAR_SPEED_FOR_NON_BANGS_MODELS",
            "非刘海/灵动岛机型自定义格式和状态栏网速"),

    # ── 非刘海机型（刘海机无效，保留原版结构）──
    sw("isShowLHTimeText", T("IS_NOSHOW_TIMETEXT", "时间格式总开"),
       T("IS_NOSHOW_TIMETEXT_FEI_SUBTITLE"), False),
    edit("TimeString", T("TIMESTRING_TEXT", "自定时间格式"), "",
         T("TIMESTRING_TEXT_TIPS", "时间格式")),
    sw("isShowNetSpeedSta", T("STATUS_BAR_DISPLAY_SPEED", "状态栏显网速"),
       T("STATUS_BAR_DISPLAY_SPEED_SUBTITLE"), False),
    edit("CarrierName", T("CUSTOM_CARRIER_TEXT", "自定义运营商"),
         "", T("CUSTOM_CARRIER_TEXT_TIPS", "卡1自定义文本|留空不修改")),

    groupml("FLOATING_WINDOW_SPEED_SETTING",
            "悬浮窗网速设置(支持全设备)\n建议:开启悬浮窗网速后建议关闭状态栏网速"),

    # ── 悬浮窗网速 ──
    sw("isSpeedWin", T("FLOATING_SPEED_DISPLA", "悬浮网速显示"),
       T("FLOATING_SPEED_DISPLA_SUBTITLE"), False),
    stepperp("WinSpeedSizeWidth", T("悬浮窗口宽度", "悬浮窗口宽度"), 63, -414, 414, 1, "默认: 63"),
    stepperp("WinSpeedSizeHeight", T("悬浮窗口高度", "悬浮窗口高度"), 13, -796, 796, 1, "默认: 13"),
    stepperp("WinSpeedRadius", T("悬浮窗口圆角", "悬浮窗口圆角"), 6, 0, 100, 1, "默认:6"),
    stepperp("WinSpeedTextFontSize", T("悬浮字体大小", "悬浮字体大小"), 10, 1, 48, 1, "默认: 10"),
    sw("isSpeedTextColor", T("INTERNET_SPEED_TEXT_COLOR", "网速字体颜色"),
       T("INTERNET_SPEED_TEXT_COLOR_SUBTITLE"), False),
    edit("FloatingSpeedTextColor", T("FLOATING_SPEED_TEXT_COLOR_VALUE", "速度文字颜色"),
         "#ffffff", T("FLOATING_SPEED_TEXT_COLOR_VALUE_TIPS", "默认: #ffffff")),
    edit("FloatingSpeedTextBorderColor", T("FLOATING_SPEED_TEXTBORDER_COLOR_VALUE", "文字边框颜色"),
         "#000000", T("FLOATING_SPEED_TEXTBORDER_COLOR_VALUE_TIPS", "默认: #000000")),
    seg("SpeedWinTextFormat", ["0.0K", "0.0K/s"], [1, 2], 2),
    sw("isSpeedWinUpSpeed", T("显示上传网速", "显示上传网速"),
       "显示上传网速后,建议再调整悬浮窗的宽度,以显示完整", False),
    sw("isSpeedWinDubleSpeed", T("双行显示网速", "双行显示网速"),
       "设置双行显示网速后,建议同时调整悬浮窗口高度,以显示完整", False),
    sw("isBackgroundColor", T("TRANSPARENT_FLOATING_BACKGROUND", "悬浮背景透明"),
       T("TRANSPARENT_FLOATING_BACKGROUND_SUBTITLE"), False),
    sw("isSpeedWinHidden", T("HOVERING_HORIZONTAL_SCREEN_HIDE", "悬浮横屏隐藏"),
       T("HOVERING_HORIZONTAL_SCREEN_HIDE_SUBTITLE"), False),
    seg("speedShowStyle",
        [T("横屏靠左显示", "横屏靠左显示"), T("横屏居中显示", "横屏居中显示"),
         T("横屏靠右显示", "横屏靠右显示")], [1, 2, 3], 2),
    sw("isSpeedLock", T("FLOATING_POSITION_LOCK", "悬浮位置锁定"),
       T("FLOATING_POSITION_LOCK_SUBTITLE"), False),
    btn(T("RESTORE_DEFAULT", "恢复默认位置"), _BTN_RESET),
])


# ─────────────────────────────────────────── 页面 3：状态栏电池

battery = page(T("STATUS_BAR_BATTERY", "状态栏电池"), [
    group("状态栏电池数字"),
    sw("ShowBattery", "显示电池数字",
       "在状态栏显示实时电池电量数字", False),
    sw("BatteryPercentSign", "显示百分号",
       "电量数字后面显示 %", True),
    sw("BatteryBold", "电池数字加粗",
       "电池数字以粗体显示", False),
    seg("BatteryPosition", [T("ALIGNMENT_LEFT", "靠左排列"), T("ALIGNMENT_CENTER", "居中排列"),
                            T("ALIGNMENT_RIGHT", "靠右排列")], [0, 1, 2], 2),
    stepper("BatteryFontSize", "电池字体大小", 14, 1, 48, 1, "默认:14"),
    stepper("BatteryOffsetX", "电池文字左右位置", 0, -9999, 9999, 1,
            "可以是负数, 数值越大向右,数值越小向左"),
    stepper("BatteryOffsetY", "电池文字上下位置", 0, -9999, 9999, 1,
            "可以是负数, 数值越大向下,数值越小向下"),

    group("电池电流 / 温度 / 功率"),
    sw("ShowBatteryTemp", T("BATTERY_TEMPERATURE_DISPLAY", "显示电池温度"),
       "显示当前电池温度（单位 ℃）", False),
    sw("ShowBatteryCurrent", T("BATTERY_CURRENT_DISPLAY", "显示电池电流"),
       "显示当前电池充放电电流（单位 mA）", False),
    sw("ShowBatteryPower", T("CHARGING_WATTAGE_DISPLAY", "显示充电功率"),
       "显示当前充电功率（单位 W）", False),

    group("低电量提醒"),
    sw("BatteryLowColor", "低电量变色",
       "电量低于阈值时，数字变成下面的颜色", True),
    stepper("BatteryLowThreshold", "低电量阈值", 20, 1, 99, 1,
            "电量低于该值时变色"),
    edit("BatteryLowColorHex", "低电量颜色", "#FF3B30", "#RRGGBB，如 #FF3B30"),

    group(footer="电流 / 温度 / 功率来自 IOKit 的 AppleSmartBattery 节点，"
                 "部分机型或系统版本可能取不到值，取不到时不显示。"),
])


# ─────────────────────────────────────────── 页面 4：状态栏图标

icons = page(T("STATUS_BAR_ICON", "状态栏图标"), [
    group("隐藏状态栏系统图标",
          "打开即隐藏对应图标，关闭即恢复。这些都只是「隐藏」，不会改动系统设置本身。"),

    # ★ v0.9.16：这一组的开关「开 = 隐藏」。以前复用原版文案 T("SHOW_*_ICON")
    #   拿到的是「显示定位图标」这种反义标签（那是原版另一组「系统图标开关」的文案），
    #   用户根本判断不出开到底是显示还是隐藏 → 全部改成明确的「隐藏 X 图标」。
    sw("HideLocationIcon", "隐藏定位图标", "打开后隐藏状态栏左上角的定位指示器", False),
    sw("HideBluetoothIcon", "隐藏蓝牙图标", "打开后隐藏蓝牙图标", False),
    sw("HideAlarmIcon", "隐藏闹钟图标", "打开后隐藏闹钟图标", False),
    sw("HideMuteIcon", "隐藏静音图标", "打开后隐藏静音图标", False),
    sw("HideVPNIcon", "隐藏 VPN 图标", "打开后隐藏 VPN 图标", False),
    sw("HideFocusIcon", "隐藏专注（勿扰）图标", "打开后隐藏专注模式图标", False),
    sw("HideHeadphoneIcon", "隐藏耳机图标", "打开后隐藏耳机图标", False),
    sw("HideRotationLockIcon", "隐藏方向锁图标", "打开后隐藏方向锁定图标", False),
    sw("HideScreenRecordingIcon", "隐藏录屏图标", "打开后隐藏屏幕录制指示", False),
    sw("HideBatteryIcon", "隐藏系统电量图标", "打开后隐藏系统电量图标", False),

    group(footer="不同机型 / 系统版本的状态栏 item 标识可能不同。"
                 "哪个开关没反应请反馈，以便补充关键字匹配。"),
])


# ─────────────────────────────────────────── 页面 5：状态栏通用

common = page(T("GENERAL_STATUS_BAR", "状态栏通用"), [
    group("外观"),
    sw("FollowDarkMode", "跟随深色模式",
       "文字颜色自动跟随系统深色 / 浅色模式", True),
    sw("TextBorder", "文字描边",
       "给叠加文字加一圈描边，浅色壁纸上更清晰", False),

    group("全局调整"),
    edit("GlobalTextColor", "全局文字颜色", "", "留空跟随系统，如 #FFFFFF"),
    stepper("GlobalFontSize", "全局字号偏移", 0, -10, 20, 1,
            "在所有字号基础上统一加减"),
    stepper("ContentOffsetY", "内容上下偏移", 0, -40, 40, 1,
            "整体上移 / 下移"),

    group("调试"),
    sw("DebugBorder", "显示调试边框",
       T("SHOW_DEBUG_BORDER_SUBTITLE", "打开后叠加层显示红色边框，便于确认是否挂载成功"), False),
    stepper("RefreshInterval", "刷新间隔(秒)", 1, 1, 10, 1,
            "叠加层刷新周期，默认 1 秒"),
])


# ─────────────────────────────────────────── 写盘

# ★★ 防「静默截断」护栏（2026-09-16 加）★★
#   本脚本的 icons 页只声明 12 项，但 prefs/Resources/CACStatusBarIcon.plist 实际是
#   **76 项** —— 多出来的 8 个分组（主题设置 / 系统图标开关 / 图标整体布局 /
#   信号图标（主卡）/ 副卡信号 / 数据图标 / WiFi 图标 / 电池图标）是从原版电话助手
#   plist 导入的，脚本里根本没有。直接重跑本脚本会把图标页从 76 项截断到 12 项，
#   而且 plist 是合法文件、不报错，属于「静默丢功能」。
#   规则：生成结果比现有文件短 → 不覆盖，把新内容另存到 tools/_plist_backup/ 并报警。
#   （备份刻意放在 tools/ 下，**不放 Resources/**：资源目录里的 .bak 会被 Makefile
#     一起打进 bundle，见 §"备份别放资源目录"。）
BACKUP_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_plist_backup")


def write(name, obj):
    path = os.path.join(OUT, name)
    new_n = len(obj["items"])

    if os.path.exists(path):
        try:
            with open(path, "rb") as f:
                old_n = len(plistlib.load(f).get("items", []))
        except Exception:
            old_n = -1
        if old_n > new_n:
            os.makedirs(BACKUP_DIR, exist_ok=True)
            tmp = os.path.join(BACKUP_DIR, name + ".new")
            with open(tmp, "wb") as f:
                plistlib.dump(obj, f, sort_keys=False)
            print("  %-32s ★跳过（现有 %d 项 > 生成 %d 项，防截断）；"
                  "新内容另存 %s" % (name, old_n, new_n, tmp))
            return

    with open(path, "wb") as f:
        plistlib.dump(obj, f, sort_keys=False)
    print("  %-32s %2d 项" % (name, new_n))


def main():
    os.makedirs(OUT, exist_ok=True)
    print("写出设置面板 plist ->", OUT)
    write("Root.plist", root)
    write("CACStatusBarTimers.plist", timers)
    write("CACStatusBarBattery.plist", battery)
    write("CACStatusBarIcon.plist", icons)
    write("CACStatusBarCommon.plist", common)


if __name__ == "__main__":
    main()
