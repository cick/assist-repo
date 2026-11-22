#!/usr/bin/env python3
# verify_deploy.py — 把 v0.9.133 装到真机，并用 t9set 模拟「总开关」开/关，
# 读 cac-t9.log 证明：关 → 拨号盘完全原生（master=0）；开 → T9 生效（master=1）。
#
# 前置：本机已用 `pymobiledevice3 usbmux forward <LPORT> 22` 把设备 SSH 转到本地 <LPORT>，
#       且设备已解锁（SSH 可连）。本脚本只负责连 127.0.0.1:<LPORT>。
import paramiko, sys, time

LPORT   = int(sys.argv[1]) if len(sys.argv) > 1 else 2226
PKG     = "/Users/mac/WorkBuddy/2026-09-12-23-25-18/callassist-reverse/callassist-statusbar-v2"
DEB     = f"{PKG}/packages/com.dev.callassiststatusbar_0.9.133_iphoneos-arm64.deb"
T9SET   = f"{PKG}/tools/t9set"

def sh(ssh, cmd, timeout=30):
    stdin, out, err = ssh.exec_command(cmd, timeout=timeout)
    return out.read().decode('utf-8','replace'), err.read().decode('utf-8','replace')

def latest_log(ssh):
    o,_ = sh(ssh, "ls -dt /var/mobile/Containers/Data/Application/*/tmp/cac-t9.log 2>/dev/null | head -1")
    p = o.strip()
    return p

def tail_log(ssh, n=50):
    p = latest_log(ssh)
    if not p: return "(no cac-t9.log found)"
    o,_ = sh(ssh, f"tail -n {n} '{p}'")
    return o

def set_switch(ssh, val):
    o,e = sh(ssh, f"/tmp/t9set {val}")
    return o.strip() + (" | " + e.strip() if e.strip() else "")

def relaunch_mobilephone(ssh):
    sh(ssh, "killall -9 MobilePhone 2>/dev/null; sleep 1; (open com.apple.mobilephone >/dev/null 2>&1 &) ; sleep 3; echo launched")
    # 给进程起一点时间写日志
    time.sleep(2)

def main():
    ssh = paramiko.SSHClient()
    ssh.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    print(f"[*] connecting 127.0.0.1:{LPORT} (root/alpine) ...")
    ssh.connect('127.0.0.1', port=LPORT, username='root', password='alpine',
                timeout=20, banner_timeout=25, auth_timeout=25)
    print("[+] connected")

    # 1) 上传 deb + t9set
    sftp = ssh.open_sftp()
    print("[*] uploading deb + t9set ...")
    sftp.put(DEB, "/tmp/cac_133.deb")
    sftp.put(T9SET, "/tmp/t9set")
    sftp.chmod("/tmp/t9set", 0o755)
    sftp.close()
    o,e = sh(ssh, "ls -la /tmp/cac_133.deb /tmp/t9set")
    print(o); 
    if e.strip(): print("ERR", e)

    # 2) 安装
    print("[*] dpkg -i ...")
    o,e = sh(ssh, "dpkg -i /tmp/cac_133.deb 2>&1 | tail -15")
    print(o)
    if e.strip(): print("ERR", e)

    # 3) 实时测试（不杀进程）：关 → 应看到 [master] CACT9SetMaster -> 0
    print("\n===== 实时测试：总开关 = 关 =====")
    print("t9set:", set_switch(ssh, 0))
    time.sleep(1.5)
    print("--- 日志尾部（应含 [master] CACT9SetMaster -> 0）---")
    print(tail_log(ssh))

    # 4) 冷启动测试：关 → 杀 MobilePhone → 重开 → [diag]/[install] 应 master=0
    print("\n===== 冷启动测试：总开关 = 关（杀进程重开）=====")
    relaunch_mobilephone(ssh)
    print("--- 日志尾部（应含 [diag] ... => master=0 或 [install] enabled=0）---")
    print(tail_log(ssh))

    # 5) 实时测试：开
    print("\n===== 实时测试：总开关 = 开 =====")
    print("t9set:", set_switch(ssh, 1))
    time.sleep(1.5)
    print("--- 日志尾部（应含 [master] CACT9SetMaster -> 1）---")
    print(tail_log(ssh))

    # 6) 冷启动测试：开
    print("\n===== 冷启动测试：总开关 = 开（杀进程重开）=====")
    relaunch_mobilephone(ssh)
    print("--- 日志尾部（应含 [diag] ... => master=1 或 [install] enabled=1）---")
    print(tail_log(ssh))

    print("\n[*] plist 当前值：")
    o,_ = sh(ssh, "grep -a -o 't9Enable</key>[^<]*<[^>]*>[^<]*' /var/mobile/Library/Preferences/com.dev.callassiststatusbar.plist 2>/dev/null | head")
    print(o or "(key 不存在 → 默认 ON)")
    ssh.close()
    print("[*] done.")

if __name__ == "__main__":
    main()
