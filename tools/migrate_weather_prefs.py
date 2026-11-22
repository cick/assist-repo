#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v0.9.36 设置面板重组：
1) 把天气相关条目从 CACStatusBarTimers.plist 移到新建的 CACStatusBarWeather.plist；
2) 在天气面板追加：仅在主屏幕显示 / 长按打开天气 App（系统/墨迹/第三方）；
3) 在「时间和网速」面板追加「悬浮时间窗」分组。
两个 plist 都是双格式（PreferenceSpecifiers + items），都要处理。
"""
import plistlib, sys, os

BASE = os.path.join(os.path.dirname(__file__), "..", "prefs", "Resources")
TIMERS = os.path.join(BASE, "CACStatusBarTimers.plist")
WEATHER = os.path.join(BASE, "CACStatusBarWeather.plist")

with open(TIMERS, "rb") as f:
    t = plistlib.load(f)

ps = t["PreferenceSpecifiers"]
items = t["items"]

# ---- 找天气分组的起始下标 ----
def find_start(arr, key, val):
    for i, d in enumerate(arr):
        if d.get(key) == val:
            return i
    return -1

i_ps = find_start(ps, "Title", "天气模块")
i_it = find_start(items, "label", "天气模块")
assert i_ps >= 0 and i_it >= 0, "未找到天气分组起点"

weather_ps = ps[i_ps:]
weather_items = items[i_it:]
new_ps = ps[:i_ps]
new_items = items[:i_it]

# ---- 天气面板追加的新条目 ----
weather_ps_extra = [
    {"FooterText": "天气默认只在桌面（SpringBoard）显示；关闭后也会在 App 内显示。",
     "Title": "显示与交互", "Type": "PSGroupSpecifier"},
    {"DefaultValue": True, "Key": "weatherHideInApp",
     "Title": "仅在主屏幕显示（App 内隐藏）", "Type": "PSToggleSwitchSpecifier"},
    {"FooterText": "长按天气悬浮窗可快捷打开天气 App：系统天气 / 墨迹天气 / 第三方（填 URL Scheme）。",
     "Title": "长按打开天气 App", "Type": "PSGroupSpecifier"},
    {"DefaultValue": "0", "Key": "weatherLongPressTarget", "Title": "长按打开目标",
     "Titles": ["系统天气", "墨迹天气", "第三方天气"],
     "Type": "PSMultiValueSpecifier",
     "Values": ["0", "1", "2"]},
    {"DefaultValue": "", "Key": "weatherLongPressScheme", "KeyboardType": "Default",
     "Placeholder": "如 mwxkj:// 或 weather://", "Title": "第三方天气 URL Scheme",
     "Type": "PSTextFieldSpecifier"},
]
weather_items_extra = [
    {"cell": "PSGroupCell",
     "footerText": "天气默认只在桌面（SpringBoard）显示；关闭后也会在 App 内显示。",
     "label": "显示与交互"},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSwitchCell",
     "cellClass": "CACSwitchCell", "default": True,
     "defaults": "com.dev.callassiststatusbar", "key": "weatherHideInApp",
     "label": "仅在主屏幕显示（App 内隐藏）",
     "subtitle": "关闭后天气也会在所有界面显示"},
    {"cell": "PSGroupCell",
     "footerText": "长按天气悬浮窗可快捷打开天气 App：系统天气 / 墨迹天气 / 第三方（填 URL Scheme）。",
     "label": "长按打开天气 App"},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSegmentCell",
     "cellClass": "CACSegmentCell", "default": 0,
     "defaults": "com.dev.callassiststatusbar", "key": "weatherLongPressTarget",
     "label": "长按打开目标",
     "validTitles": ["系统天气", "墨迹天气", "第三方天气"],
     "validValues": [0, 1, 2]},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSEditTextCell",
     "key": "weatherLongPressScheme", "label": "第三方天气 URL Scheme",
     "default": "", "placeholder": "如 mwxkj:// 或 weather://",
     "defaults": "com.dev.callassiststatusbar"},
]

weather_ps = weather_ps + weather_ps_extra
weather_items = weather_items + weather_items_extra

# ---- 写天气面板 ----
weather_plist = {
    "PreferenceSpecifiers": weather_ps,
    "items": weather_items,
    "Title": "天气",
}
with open(WEATHER, "wb") as f:
    plistlib.dump(weather_plist, f)

# ---- 时间和网速面板追加「悬浮时间窗」分组 ----
float_ps = [
    {"FooterText": "悬浮时间窗模式：开启后状态栏恢复原生时间，屏幕内显示可拖动的时间窗（复用时间格式）。",
     "Title": "悬浮时间窗", "Type": "PSGroupSpecifier"},
    {"DefaultValue": False, "Key": "isTimeFloatMode",
     "Title": "悬浮时间窗模式", "Type": "PSToggleSwitchSpecifier"},
    {"DefaultValue": False, "Key": "isTimeLock",
     "Title": "悬浮位置锁定", "Type": "PSToggleSwitchSpecifier"},
    {"DefaultValue": "16", "Key": "timeFloatFontSize", "KeyboardType": "Default",
     "Placeholder": "默认: 16", "Title": "时间字号", "Type": "PSTextFieldSpecifier"},
    {"DefaultValue": True, "Key": "timeFloatBg",
     "Title": "半透明背景", "Type": "PSToggleSwitchSpecifier"},
    {"DefaultValue": "8", "Key": "timeFloatRadius", "KeyboardType": "Default",
     "Placeholder": "默认: 8", "Title": "圆角", "Type": "PSTextFieldSpecifier"},
    {"DefaultValue": "1", "Key": "timeFloatPosH", "Title": "水平位置",
     "Titles": ["左侧", "居中", "右侧"], "Type": "PSMultiValueSpecifier",
     "Values": ["0", "1", "2"]},
    {"DefaultValue": "0", "Key": "timeFloatPosV", "Title": "垂直位置",
     "Titles": ["顶部", "居中", "底部"], "Type": "PSMultiValueSpecifier",
     "Values": ["0", "1", "2"]},
    {"DefaultValue": "12", "Key": "timeFloatMarginX", "KeyboardType": "Default",
     "Placeholder": "默认: 12", "Title": "水平边距", "Type": "PSTextFieldSpecifier"},
    {"DefaultValue": "60", "Key": "timeFloatMarginY", "KeyboardType": "Default",
     "Placeholder": "默认: 60", "Title": "垂直边距", "Type": "PSTextFieldSpecifier"},
    {"Action": "floatTimeResetOrigin", "Title": "恢复默认位置", "Type": "PSButtonCell"},
]
float_items = [
    {"cell": "PSGroupCell",
     "footerText": "悬浮时间窗模式：开启后状态栏恢复原生时间，屏幕内显示可拖动的时间窗（复用时间格式）。",
     "label": "悬浮时间窗"},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSwitchCell",
     "cellClass": "CACSwitchCell", "default": False,
     "defaults": "com.dev.callassiststatusbar", "key": "isTimeFloatMode",
     "label": "悬浮时间窗模式",
     "subtitle": "开启后状态栏恢复原生时间，改为屏幕内悬浮时间窗"},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSwitchCell",
     "cellClass": "CACSwitchCell", "default": False,
     "defaults": "com.dev.callassiststatusbar", "key": "isTimeLock",
     "label": "悬浮位置锁定",
     "subtitle": "调整完毕后打开此开关锁定位置"},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSEditTextCell",
     "cellClass": "CACStepperCell", "default": 16, "max": 64, "min": 6,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatFontSize",
     "label": "时间字号", "placeholder": "默认: 16", "stepValue": 1},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSwitchCell",
     "cellClass": "CACSwitchCell", "default": True,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatBg",
     "label": "半透明背景"},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSEditTextCell",
     "cellClass": "CACStepperCell", "default": 8, "max": 60, "min": 0,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatRadius",
     "label": "圆角", "placeholder": "默认: 8", "stepValue": 1},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSegmentCell",
     "cellClass": "CACSegmentCell", "default": 1,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatPosH",
     "label": "水平位置", "validTitles": ["左侧", "居中", "右侧"], "validValues": [0, 1, 2]},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSSegmentCell",
     "cellClass": "CACSegmentCell", "default": 0,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatPosV",
     "label": "垂直位置", "validTitles": ["顶部", "居中", "底部"], "validValues": [0, 1, 2]},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSEditTextCell",
     "cellClass": "CACStepperCell", "default": 12, "max": 414, "min": 0,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatMarginX",
     "label": "水平边距", "placeholder": "默认: 12", "stepValue": 1},
    {"PostNotification": "com.dev.callassiststatusbar/prefs", "cell": "PSEditTextCell",
     "cellClass": "CACStepperCell", "default": 60, "max": 900, "min": 0,
     "defaults": "com.dev.callassiststatusbar", "key": "timeFloatMarginY",
     "label": "垂直边距", "placeholder": "默认: 60", "stepValue": 1},
    {"action": "floatTimeResetOrigin", "alignment": 2, "cell": "PSButtonCell",
     "label": "恢复默认位置"},
]

new_ps = new_ps + float_ps
new_items = new_items + float_items

t["PreferenceSpecifiers"] = new_ps
t["items"] = new_items
with open(TIMERS, "wb") as f:
    plistlib.dump(t, f)

print("OK: weather moved -> CACStatusBarWeather.plist; float-time group appended to timers.")
