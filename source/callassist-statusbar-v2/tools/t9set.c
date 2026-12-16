// t9set.c — 在设备端复现「设置面板切换总开关」的写入路径。
// 与 prefs/CACCells.m 的 CACCellWriteValue 完全等价：
//   1) CFPreferencesSetAppValue + Synchronize（落盘 plist）
//   2) ★ v0.9.134：notify_set_state 写 notifyd state（dylib 实际读取的真值通道；
//      Darwin 通知的 userInfo 不跨进程，接收方恒为 NULL —— v0.9.131~133 的教训）
//   3) 发 Darwin 通知，触发 dylib 同步缓存并重排拨号盘
// 用法：./t9set 0   关（恢复 iOS 原生拨号盘）；  ./t9set 1   开（T9 生效）
#include <CoreFoundation/CoreFoundation.h>
#include <notify.h>

int main(int argc, char **argv) {
    int on = (argc > 1 && (argv[1][0] == '1' || argv[1][0] == 'Y' || argv[1][0] == 'y')) ? 1 : 0;

    CFStringRef key    = CFSTR("t9Enable");
    CFStringRef domain = CFSTR("com.dev.callassiststatusbar");
    CFBooleanRef value = on ? kCFBooleanTrue : kCFBooleanFalse;

    // 1) 写入偏好（与设置面板一致）
    CFPreferencesSetAppValue(key, value, domain);
    Boolean synced = CFPreferencesAppSynchronize(domain);

    // 2) ★ v0.9.134：写 notifyd state（魔数须与 CACT9.m 的 CAC_T9_STATE_MAGIC 一致）
    int token = 0;
    int st = notify_register_check("com.dev.callassiststatusbar.t9state", &token);
    if (st == NOTIFY_STATUS_OK) {
        notify_set_state(token, (0xCAC91334ULL << 32) | (uint64_t)(on ? 1u : 0u));
        notify_cancel(token);
    }

    // 3) 发 Darwin 通知（触发 dylib 的 CACPrefsChangedCallback）
    CFStringRef note = CFSTR("com.dev.callassiststatusbar/prefs");
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(), note, NULL, NULL, TRUE);

    fprintf(stderr, "t9set: wrote t9Enable=%s (synchronize=%s notify_state=%s)\n",
            on ? "YES" : "NO", synced ? "ok" : "fail",
            st == NOTIFY_STATUS_OK ? "ok" : "fail");
    return 0;
}
