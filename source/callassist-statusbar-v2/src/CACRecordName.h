//
//  CACRecordName.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.296：录音文件统一命名规则（纯 Foundation 头文件，daemon 与 tweak 共用）
//
//  格式（用户 2026-12-01 定的规则）：
//      【主号|副号|微信音频】-【来电|去电】-【联系人】-【电话】_yyyyMMdd-HHmmss
//  例：
//      主号-来电-张三-13800138000_20261201-113500.m4a
//      副号-去电-10086-10086_20261201-113500.m4a
//      微信音频-来电-媳妇-微信_20261201-113500.m4a
//
//  · 联系人：通讯录里的名字；不在通讯录就用号码；微信通话用微信昵称。
//  · 电话　：真实号码；微信通话没有号码，能拿到微信号就写微信号，否则写「微信」。
//  · 微信通话的「卡」段仍是「微信音频」，方向段仍按来电/去电 —— 与旧规则一致，
//    这样历史文件解析不破。
//
//  ⚠️ 关键兼容点：末尾必须保留 `_yyyyMMdd-HHmmss`（15 位）。
//     文件名解析（RBStampDate / RBStampTextOfPath / daemon CACRenameOne）
//     都是用「最后一个下划线的尾巴」当时间戳；格式变了整条播放关联就断。
//     所以日期固定放在最后一个下划线之后，前面的字段用 `-` 连接。
//

#import <Foundation/Foundation.h>
#import <math.h>

/// provider 是否是微信（com.tencent.xin / com.tencent.xinWeChat / 任何含 wechat、weixin 的串）。
/// ★ v0.9.297：以前只判 `isEqualToString:@"com.tencent.xin"`，真机里微信还报过
///   `com.tencent.xinWeChat` 这类后缀，判不出来就会把微信通话当电话通话，卡段写成「电话」。
static inline BOOL CACRNProviderIsWX(NSString *provider) {
    if (![provider isKindOfClass:[NSString class]] || !provider.length) return NO;
    NSString *s = provider.lowercaseString;
    return [s containsString:@"tencent.xin"] || [s containsString:@"wechat"] ||
           [s containsString:@"weixin"];
}

/// 微信通话常见的「泛称」，不能当联系人名字用。
static inline BOOL CACRNIsGenericWXName(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return YES;
    static NSArray<NSString *> *gen = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gen = @[ @"微信", @"微信通话", @"微信联系人", @"微信音视频", @"微信语音", @"微信视频",
                 @"未知号码", @"未知", @"无号码", @"-" ];
    });
    return [gen containsObject:s];
}

/// 看起来像「名字」而不是号码/微信号：含中文且没有 ASCII 字母数字。
/// 微信文件里「电话」段被写成名字时用它挪到「联系人」段。
static inline BOOL CACRNLooksLikeName(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return NO;
    BOOL cjk = NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) return NO;
        if (c >= 0x3400 && c <= 0x9FFF) cjk = YES;
    }
    return cjk;
}

/// 号码归一化：只留数字（含全角），去掉 0086 / 86 国际前缀。
/// 与 daemon `CACNormalizePhone` 完全一致，保证两个进程查同一张表结果相同。
static inline NSString *CACRNNormalizePhone(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]] || !raw.length) return @"";
    NSMutableString *d = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
        else if (c >= 0xFF10 && c <= 0xFF19) [d appendFormat:@"%C", (unichar)(c - 0xFF10 + '0')];
    }
    NSString *s = d;
    if (s.length > 11 && [s hasPrefix:@"0086"])      s = [s substringFromIndex:4];
    else if (s.length > 11 && [s hasPrefix:@"86"])   s = [s substringFromIndex:2];
    return s;
}

/// 这一串是不是「纯号码」（允许空格 / 横线 / 下划线 / 括号 / 加号）。
/// ★ v0.9.298：用来判断联系人段是不是退化成了号码 —— 是的话要回通讯录再查一次名字。
static inline BOOL CACRNLooksLikePhone(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return NO;
    NSUInteger digits = 0;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= '0' && c <= '9') || (c >= 0xFF10 && c <= 0xFF19)) { digits++; continue; }
        if (c == ' ' || c == '-' || c == '_' || c == '+' || c == '(' || c == ')') continue;
        return NO;
    }
    return digits >= 5;
}

/// 从 daemon 导出的通讯录表（/var/jb/usr/share/callassist/contacts.plist）里按号码取姓名。
/// 表是按 mtime 热加载的，通讯录改了会自动重读。取不到返回 nil。
/// ★ 这里直接读表、不调 CACContacts，是为了让 dylib / 设置包 / daemon 三处都能用同一套逻辑。
static inline NSString *CACRNContactNameForNumber(NSString *number) {
    NSString *norm = CACRNNormalizePhone(number);
    if (norm.length < 3) return nil;

    static NSDictionary *map = nil;
    static NSTimeInterval mapMTime = -1;
    NSString *path = @"/var/jb/usr/share/callassist/contacts.plist";
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    NSTimeInterval m = attr ? [attr[NSFileModificationDate] timeIntervalSince1970] : 0;
    if (!map || fabs(m - mapMTime) > 0.001) {
        mapMTime = m;
        NSDictionary *d = attr ? [NSDictionary dictionaryWithContentsOfFile:path] : nil;
        map = [d isKindOfClass:[NSDictionary class]] ? d : @{};
    }
    if (!map.count) return nil;

    id v = map[norm];
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    if (norm.length > 8) {                      // 后 8 位兜底（区号 / 前缀差异）
        NSString *tail = [norm substringFromIndex:norm.length - 8];
        v = map[tail];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    }
    return nil;
}

/// 联系人段修正：是纯号码就去通讯录找名字，找到用名字、找不到保持号码。
static inline NSString *CACRNResolveContact(NSString *contact, NSString *phone) {
    NSString *c = [contact isKindOfClass:[NSString class]] ? contact : @"";
    NSString *ph = [phone isKindOfClass:[NSString class]] ? phone : @"";
    if (!CACRNLooksLikePhone(c)) return c;
    NSString *n = CACRNContactNameForNumber(c);
    if (!n.length && ph.length && ![ph isEqualToString:c]) n = CACRNContactNameForNumber(ph);
    return n.length ? n : c;
}

/// 卡槽标签。传 nil 时用兜底「电话」。
static inline NSString *CACRNCardLabel(NSString *label) {
    if (![label isKindOfClass:[NSString class]] || !label.length) return @"电话";
    if ([label isEqualToString:@"主号"] || [label isEqualToString:@"副号"] ||
        [label isEqualToString:@"微信音频"] || [label isEqualToString:@"电话"]) {
        return label;
    }
    return label;
}

/// 方向归一：接受「呼入/呼出/来电/去电/微信语音/微信视频」，统一输出「来电/去电」。
/// 微信走 cardLabel=微信音频，方向仍按接通方向给出「来电/去电」。
static inline NSString *CACRNDirection(NSString *dir) {
    if (![dir isKindOfClass:[NSString class]]) return @"来电";
    if ([dir isEqualToString:@"呼出"] || [dir isEqualToString:@"去电"] ||
        [dir containsString:@"去电"] || [dir isEqualToString:@"outgoing"]) return @"去电";
    return @"来电";
}

/// 清洗文件名里的非法字符，并压掉会破坏「最后下划线」解析的空白。
static inline NSString *CACRNSafeToken(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return @"";
    NSString *t = [s stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:
                           @"/\\:?%*|\"<>\n\r\t"];
    t = [[t componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"_"];
    // 名字可能带 '-'，和字段分隔符冲突，换成 '_'（不影响时间戳解析）
    t = [t stringByReplacingOccurrencesOfString:@"-" withString:@"_"];
    while ([t containsString:@"__"]) t = [t stringByReplacingOccurrencesOfString:@"__" withString:@"_"];
    if (t.length > 40) t = [t substringToIndex:40];
    return t.length ? t : @"未知";
}

static inline NSString *CACRNStamp(NSDate *date) {
    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        df.timeZone = [NSTimeZone localTimeZone];
    });
    return [df stringFromDate:(date ?: [NSDate date])] ?: @"19700101-000000";
}

/// 生成录音文件名（不含扩展名）：
///   主号-来电-张三-13800138000_20261201-113500
/// contact 传联系人名（拿不到就传号码）；phone 传号码（微信传微信号或「微信」）。
static inline NSString *CACRNBaseNameFull(NSString *cardLabel, NSString *direction,
                                          NSString *contact, NSString *phone, NSDate *date) {
    NSString *card = CACRNCardLabel(cardLabel);
    NSString *dir  = CACRNDirection(direction);
    NSString *who  = CACRNSafeToken(contact);
    NSString *tel  = phone.length ? CACRNSafeToken(phone) : @"";
    if (!tel.length || [tel isEqualToString:@"未知"]) tel = @"无号码";
    return [NSString stringWithFormat:@"%@-%@-%@-%@_%@", card, dir, who, tel, CACRNStamp(date)];
}

/// 兼容旧调用：只有「名称或号码」一个字段时，联系人=电话=同一个值。
static inline NSString *CACRNBaseName(NSString *cardLabel, NSString *direction,
                                      NSString *who, NSDate *date) {
    return CACRNBaseNameFull(cardLabel, direction, who, who, date);
}

/// 从文件名里取时间戳文本（yyyyMMdd-HHmmss）。取不到返回 nil。
/// 与 RBStampDate 一致：认最后一个下划线的尾巴。
static inline NSString *CACRNStampFromName(NSString *fileName) {
    NSString *stem = [fileName stringByDeletingPathExtension];
    NSRange r = [stem rangeOfString:@"_" options:NSBackwardsSearch];
    if (r.location == NSNotFound) return nil;
    NSString *tail = [stem substringFromIndex:r.location + 1];
    if (tail.length != 15) return nil;
    return tail;
}

/// 解析文件名 → card / dir / contact / phone / stamp / isFull。
/// isFull=YES 表示是 4 段新格式（联系人、电话都有值）。
static inline NSDictionary *CACRNParse(NSString *fileName) {
    NSString *stem = [fileName stringByDeletingPathExtension];
    NSString *stamp = CACRNStampFromName(stem);
    NSString *head = stamp.length ? [stem substringToIndex:stem.length - stamp.length - 1] : stem;
    NSArray<NSString *> *parts = [head componentsSeparatedByString:@"-"];

    NSString *card = parts.count ? parts[0] : @"";
    BOOL knownCard = [card isEqualToString:@"主号"] || [card isEqualToString:@"副号"] ||
                     [card isEqualToString:@"微信音频"] || [card isEqualToString:@"电话"] ||
                     [card isEqualToString:@"呼出"] || [card isEqualToString:@"呼入"];
    NSString *dir = parts.count > 1 ? parts[1] : @"";
    BOOL knownDir = [dir isEqualToString:@"来电"] || [dir isEqualToString:@"去电"] ||
                    [dir isEqualToString:@"呼入"] || [dir isEqualToString:@"呼出"];

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"stamp"] = stamp ?: @"";

    // 更早的格式：`呼出-杨磊_20261121-223454`（方向直接当第一段）
    if ([card isEqualToString:@"呼出"] || [card isEqualToString:@"呼入"]) {
        out[@"card"] = @"电话";
        out[@"dir"] = [card isEqualToString:@"呼出"] ? @"去电" : @"来电";
        out[@"contact"] = parts.count > 1
            ? [[parts subarrayWithRange:NSMakeRange(1, parts.count - 1)]
               componentsJoinedByString:@"-"]
            : @"未知号码";
        out[@"phone"] = @"";
        out[@"isFull"] = @NO;
        return out;
    }

    if (!knownCard || !knownDir) {
        out[@"card"] = @"电话";
        out[@"dir"] = @"";
        out[@"contact"] = head.length ? head : @"未知号码";
        out[@"phone"] = @"";
        out[@"isFull"] = @NO;
        return out;
    }
    out[@"card"] = card;
    out[@"dir"] = ([dir isEqualToString:@"呼出"] || [dir isEqualToString:@"去电"]) ? @"去电" : @"来电";

    if (parts.count >= 4) {
        out[@"contact"] = parts[2];
        out[@"phone"] = [[parts subarrayWithRange:NSMakeRange(3, parts.count - 3)]
                         componentsJoinedByString:@"-"];
        out[@"isFull"] = @YES;
    } else {
        // 旧 3 段格式：只有一个「名称或号码」字段
        out[@"contact"] = parts.count > 2 ? parts[2] : @"未知号码";
        out[@"phone"] = @"";
        out[@"isFull"] = @NO;
    }
    // ★ v0.9.297：卡段被错写成「电话」的微信录音（历史文件：
    //   电话-来电-微信联系人-个人资料）在显示/分享前先归到「微信音频」。
    //   daemon 改名时还会按通话记录库里的 provider 再纠正一次。
    if (out[@"card"] && ![out[@"card"] isEqualToString:@"微信音频"]) {
        NSString *ct = out[@"contact"] ?: @"";
        NSString *ph = out[@"phone"] ?: @"";
        if ([ct containsString:@"微信"] || [ph containsString:@"微信"])
            out[@"card"] = @"微信音频";
    }
    return out;
}
