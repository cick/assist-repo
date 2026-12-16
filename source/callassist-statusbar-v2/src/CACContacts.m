//
//  CACContacts.m
//

#import "CACContacts.h"

#pragma mark - 号码归一化

NSString *CACNormalizePhone(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return @"";

    NSMutableString *d = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        // 全角数字也收进来（通讯录里真有人这么存）
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
        else if (c >= 0xFF10 && c <= 0xFF19) [d appendFormat:@"%C", (unichar)(c - 0xFF10 + '0')];
    }

    NSString *s = d;
    // 国际前缀：0086 / +86 / 86（只在总长度比 11 位长时才去掉，避免把
    // 本来以 86 开头的 11 位号码误伤）
    if (s.length > 11 && [s hasPrefix:@"0086"])      s = [s substringFromIndex:4];
    else if (s.length > 11 && [s hasPrefix:@"86"])   s = [s substringFromIndex:2];
    return s;
}

#pragma mark - 查表

static NSDictionary *gCACContactsMap = nil;
static NSTimeInterval gCACContactsMTime = -1;

static void CACContactsEnsureLoaded(void) {
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:kCACContactsMapPath
                                                                          error:NULL];
    NSTimeInterval m = attr ? [attr[NSFileModificationDate] timeIntervalSince1970] : 0;
    if (gCACContactsMap && fabs(m - gCACContactsMTime) < 0.001) return;

    gCACContactsMTime = m;
    if (!attr) { gCACContactsMap = @{}; return; }

    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kCACContactsMapPath];
    gCACContactsMap = [d isKindOfClass:[NSDictionary class]] ? d : @{};
}

void CACContactsFlushCache(void) {
    gCACContactsMap = nil;
    gCACContactsMTime = -1;
}

NSString *CACContactNameForNumber(NSString *number) {
    @try {
        NSString *norm = CACNormalizePhone(number);
        if (norm.length < 3) return nil;

        CACContactsEnsureLoaded();
        if (gCACContactsMap.count == 0) return nil;

        id v = gCACContactsMap[norm];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;

        // 后 8 位兜底（区号 / 前缀差异）。daemon 导出时已把后 8 位也写成独立键，
        // 正常情况走不到这里；留这一层是防止表是旧版生成的。
        if (norm.length > 8) {
            NSString *tail = [norm substringFromIndex:norm.length - 8];
            v = gCACContactsMap[tail];
            if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
            for (NSString *k in gCACContactsMap) {
                if (k.length > 8 && [k hasSuffix:tail]) {
                    id n = gCACContactsMap[k];
                    if ([n isKindOfClass:[NSString class]] && [(NSString *)n length]) return n;
                }
            }
        }
    } @catch (NSException *e) {}
    return nil;
}
