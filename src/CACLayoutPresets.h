//
//  CACLayoutPresets.h
//  CallAssistStatusBar v2 —— 每套预设格式「推荐整体布局」的单一来源
//
//  同时被两个目标引用：
//    · dylib（src/CACTimeHook.m）—— 切格式时把推荐布局写进偏好；
//    · 设置面板（prefs/CACCells.m、prefs/CACFormatEditor.m）——
//      用户手改布局时记进「本格式的布局记忆」、长按弹窗「恢复预设」时写回推荐值。
//
//  为什么必须有这个头文件（单一来源）：
//    布局键有 6 个（行距 / 位置上下 / 位置左右 / 宽度 / 高度 / 对齐），
//    两个二进制都要用。任何一边各自维护一份表，都会「改一处漏一处」，
//    过去已经吃过这个亏（同一条版本判断规则两份实现 → 平板永远拿不到系统版本）。
//
//  ── 布局的「覆盖 / 记忆」规则（v0.9.16 定案） ──
//    1) 只有**真的切换了格式**才动布局键；进程第一次加载只记录、绝不写入。
//       （旧版把「首次加载」也当成切换，于是每打开一次设置 App / 每注销一次，
//         用户的 时间整体行距 / 时间位置上下 / 左右 都被格式预设覆盖回去，
//         表现就是「改完不生效、过一会又变回格式十一默认」。）
//    2) 切到某格式时：优先用该格式的「布局记忆」（timeLayout_<idx>，用户手改过才有）；
//       没有记忆才写推荐值；推荐值也没有（hasLayout = NO）就完全不动。
//    3) 用户在任一布局键上按了 ±，设置面板会把「当前 6 个键的完整快照」记进
//       timeLayout_<idx> —— 于是切走再切回来，用户自己调好的值还在。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 一套预设格式推荐的整体布局。hasLayout = NO 表示「这套格式不覆盖用户布局」。
typedef struct {
    double spacing;      // timelineSpacing      时间整体行距
    double top;          // timeFrameOriginTop   时间位置上下
    double left;         // timeFrameOriginLeft  时间位置左右
    double width;        // timeFrameSizeWidth   时间整体宽度
    double height;       // timeFrameSizeHeight  时间整体高度
    long   align;        // timeAlignment        0 居左 1 居中 2 居右
    BOOL   hasLayout;    // 是否写入这 6 个键
} CACPresetLayout;

/// idx 0~13 = 格式一~十四，14 = 无格式（不覆盖），15 = 格式十五，16 = 格式十六。
/// 不做任何 IO，纯查表 —— 两边二进制共用，保证行为一致。
static inline CACPresetLayout CACPresetLayoutForIndex(long idx) {
    CACPresetLayout none = {0.0, 0.0, 0.0, 0.0, 0.0, 1, NO};
    switch (idx) {
        case 3:  { CACPresetLayout l = {1.0,  -11.0, 8.0, 113.0, 50.0, 1, YES}; return l; }  // 格式一
        case 4:  { CACPresetLayout l = {-8.0,  -8.0, 0.0, 90.0, 45.0, 1, YES}; return l; }  // 格式五
        case 5:  { CACPresetLayout l = {-1.0,  -11.0, -2.0, 113.0, 50.0, 1, YES}; return l; }  // 格式六
        case 6:  { CACPresetLayout l = {1.0,  -11.0, 8.0, 113.0, 50.0, 1, YES}; return l; }  // 格式七
        case 7:  { CACPresetLayout l = {-1.0, -10.0, 5.0, 100.0, 40.0, 2, YES}; return l; }  // 格式八
        case 8:  { CACPresetLayout l = {-9.5,  -8.0, 5.0,  90.0, 45.0, 1, YES}; return l; }  // 格式九
        case 9:  { CACPresetLayout l = {1.0,  -3.0, 2.0,  90.0, 45.0, 1, YES}; return l; }  // 格式十
        case 10: { CACPresetLayout l = {-9.0, 4.0, 2.0,  90.0,  4.0, 1, YES}; return l; }  // 格式十一
        case 11: { CACPresetLayout l = {-2.0,  -3.0,  5.0, 100.0, 34.0, 1, YES}; return l; }  // 格式十二
        case 12: { CACPresetLayout l = {-9.0, 12.0,  0.0,  90.0, 45.0, 1, YES}; return l; }  // 格式十三
        case 13: { CACPresetLayout l = {-9.0, 12.0,  0.0,  90.0, 45.0, 1, YES}; return l; }  // 格式十四
        // ★ v0.9.52 格式十五：复制格式十二的版式，**行距改 -1**（用户指定），其余沿用格式十二推荐值。
        case 15: { CACPresetLayout l = {-1.0,  -3.0,  5.0, 100.0, 34.0, 1, YES}; return l; }  // 格式十五
        // ★ v0.9.53 格式十六：复制格式十五（行距 -1），其余沿用格式十二推荐值。
        case 16: { CACPresetLayout l = {-1.0,  -3.0,  5.0, 100.0, 34.0, 1, YES}; return l; }  // 格式十六
        default: return none;   // 格式一~五 / 格式十 / 无格式：不覆盖
    }
}

/// 布局相关的 6 个偏好键（与 CACLayoutDictionary 的键一一对应）
static inline NSArray<NSString *> *CACLayoutKeys(void) {
    return @[ @"timelineSpacing", @"timeFrameOriginTop", @"timeFrameOriginLeft",
              @"timeFrameSizeWidth", @"timeFrameSizeHeight", @"timeAlignment" ];
}

/// 布局 → 偏好键值对（写盘 / 落记忆都用它，避免键名两边写不一致）
static inline NSDictionary<NSString *, id> *CACLayoutDictionary(CACPresetLayout l) {
    return @{ @"timelineSpacing":     @(l.spacing),
              @"timeFrameOriginTop":  @(l.top),
              @"timeFrameOriginLeft": @(l.left),
              @"timeFrameSizeWidth":  @(l.width),
              @"timeFrameSizeHeight": @(l.height),
              @"timeAlignment":       @(l.align) };
}

/// 某格式的「布局记忆」键名（值是一个 dict：6 个布局键的完整快照）
static inline NSString *CACLayoutMemoryKey(long idx) {
    return [NSString stringWithFormat:@"timeLayout_%ld", idx];
}

/// ★ 核心决策：切格式时**到底要写哪些布局值**。
///
/// 抽成纯函数（不做任何 IO）是为了可测 —— dylib 与设置面板都调它，
/// 模拟器里可以直接断言「首次加载不写」「有记忆用记忆」「没记忆用推荐值」。
///
///   realSwitch = NO（进程第一次读偏好 / 格式没变）→ 返回空字典，**什么都不写**
///   realSwitch = YES：
///     · 该格式有用户记忆（memory 非空）→ 用记忆（用户怎么调的就怎么留）
///     · 该格式有推荐布局            → 用推荐值
///     · 两者都没有                  → 空字典（不覆盖用户当前值）
static inline NSDictionary<NSString *, id> *CACLayoutPlanForSwitch(long idx,
                                                                   NSDictionary *memory,
                                                                   BOOL realSwitch) {
    if (!realSwitch) return @{};                 // ① 首次加载 / 非切换：绝不写
    if (memory.count > 0) return memory;         // ② 该格式的用户记忆优先
    CACPresetLayout p = CACPresetLayoutForIndex(idx);
    if (p.hasLayout) return CACLayoutDictionary(p);   // ③ 推荐布局
    return @{};                                  // ④ 不覆盖
}

NS_ASSUME_NONNULL_END
