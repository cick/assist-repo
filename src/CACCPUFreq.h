//
//  CACCPUFreq.h
//  CallAssistStatusBar
//
//  ★ v0.9.322：让集成进来的「快捷时间胶囊」CPU 那行的 MHz 实时变化。
//
//  背景（逆向 com.zhuifeng.dateinfo 1.5.3 确认）：
//    原版 DISystemMonitor 在 init 时用 IOKit 读 pmgr 的 voltage-states 表，
//    算出硬件【最大频率】存进 ivar（本机 3240MHz），之后永远不变；
//    只有后面的占用率（host_processor_info 差分）是实时的。
//    所以原版本来就是「3240MHz/66.7%」——MHz 不动。
//
//  iOS 普通进程拿不到真正的当前频率（sysctl hw.cpufrequency 返回 N/A，
//  pmgr 只有 SpringBoard 有权限，且只暴露频率表不暴露当前 P-state）。
//  因此这里按用户要求改成【估算】：当前频率 ≈ 最大频率 × (20% + 80% × 占用率)，
//  空闲约 648MHz、满载 3240MHz，并量化到 60MHz 档位，视觉上接近真实 DVFS 调频。
//
//  实现方式：hook DISystemMonitor 的 sampleCPUText，只替换返回值里的 MHz 数字，
//  原包的采样、格式化、气泡刷新节奏一律不动。
//

#import <Foundation/Foundation.h>

/// 在 %ctor 里调用。内部会判定进程（只 SpringBoard 生效）+ 轮询等待
/// DISystemMonitor 类出现（DateInfo.dylib 与本插件同为 SpringBoard 注入，
/// 加载顺序不固定），拿到后安装 hook。幂等。
void CACCPUFreqInstallWhenReady(void);
