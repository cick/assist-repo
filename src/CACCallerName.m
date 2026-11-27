//
//  CACCallerName.m
//  来电 / 去电 / 通话记录：通讯录名字优先
//
//  思路：不动各界面上的 label（每个版本控件层级都不一样，改一处漏三处），
//  而是把**数据源**的名字 getter 换掉：
//    · TUCall.displayName        → 通话界面顶部 / 来电横幅
//    · CHRecentCall.displayName  → 电话 App「最近通话」列表
//  系统拿到的就是通讯录名字，画到哪儿都对。
//
//  名字来自 CACContacts（daemon 用 root 读 AddressBook 导出的表），
//  所以不依赖本进程的通讯录授权。
//

#import "CACCallerName.h"
#import "CACContacts.h"
#import <objc/runtime.h>

#pragma mark - 日志（沙盒友好：先写自己的 tmp）

static void CNLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);

        static NSDateFormatter *df = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            df = [[NSDateFormatter alloc] init];
            df.dateFormat = @"HH:mm:ss";
        });
        NSString *line = [NSString stringWithFormat:@"%@ [%@] %@\n",
                          [df stringFromDate:[NSDate date]],
                          [[NSProcessInfo processInfo] processName], msg];

        NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-caller.log"];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        if (fh) { [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile]; }
        else [d writeToFile:p atomically:YES];
    } @catch (NSException *e) {}
}

#pragma mark - 号码判断

/// 看起来像电话号码：只含数字和常见分隔符，且至少有 3 位数字
static BOOL CNLooksLikeNumber(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return NO;
    NSCharacterSet *ok = [NSCharacterSet characterSetWithCharactersInString:@"0123456789+-() "];
    NSInteger digits = 0;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (![ok characterIsMember:c]) return NO;
        if (c >= '0' && c <= '9') digits++;
    }
    return digits >= 3;
}

/// 从 TUCall / CHRecentCall 一类对象里挖号码（不碰 displayName，避免递归）
static NSString *CNNumberFromObject(id obj) {
    if (!obj) return nil;

    for (NSString *k in @[ @"callerID", @"destinationID", @"callerId", @"destinationId",
                           @"address", @"number" ]) {
        @try {
            id v = [obj valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && CNLooksLikeNumber(v)) return v;
        } @catch (NSException *e) {}
    }

    @try {
        id handles = [obj valueForKey:@"remoteParticipantHandles"];
        NSArray *list = nil;
        if ([handles isKindOfClass:[NSSet class]])      list = [(NSSet *)handles allObjects];
        else if ([handles isKindOfClass:[NSArray class]]) list = handles;
        for (id h in list) {
            for (NSString *k in @[ @"value", @"normalizedValue" ]) {
                @try {
                    id v = [h valueForKey:k];
                    if ([v isKindOfClass:[NSString class]] && CNLooksLikeNumber(v)) return v;
                } @catch (NSException *e) {}
            }
        }
    } @catch (NSException *e) {}
    return nil;
}

#pragma mark - 通用替换

static void CNSwizzle(Class cls, SEL sel, IMP newImp, void **outOrig) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    if (outOrig) *outOrig = method_getImplementation(m);
    method_setImplementation(m, newImp);
}

#pragma mark - TUCall.displayName

static NSString *(*gTUOrigDisplayName)(id, SEL) = NULL;

static NSString *CNTUCallDisplayName(id self, SEL _cmd) {
    NSString *orig = gTUOrigDisplayName ? gTUOrigDisplayName(self, _cmd) : nil;
    @try {
        // 系统已经给了解析好的名字 → 原样返回，绝不覆盖
        if (orig.length && !CNLooksLikeNumber(orig)) return orig;

        NSString *num = CNNumberFromObject(self);
        NSString *name = CACContactNameForNumber(num);
        if (name.length) {
            CNLog(@"TUCall 名字补齐 num=%@ -> %@", num, name);
            return name;
        }
    } @catch (NSException *e) {}
    return orig;
}

#pragma mark - CHRecentCall 的显示名

static NSString *(*gCHOrigDisplayName)(id, SEL) = NULL;
static NSString *(*gCHOrigName)(id, SEL) = NULL;

static NSString *CNRecentCallResolve(id self, IMP origImp, SEL _cmd) {
    NSString *orig = origImp ? ((NSString *(*)(id, SEL))origImp)(self, _cmd) : nil;
    @try {
        if (orig.length && !CNLooksLikeNumber(orig)) return orig;

        NSString *num = CNNumberFromObject(self);
        NSString *name = CACContactNameForNumber(num);
        if (name.length) {
            CNLog(@"最近通话 名字补齐 num=%@ -> %@", num, name);
            return name;
        }
    } @catch (NSException *e) {}
    return orig;
}

static NSString *CNRecentCallDisplayName(id self, SEL _cmd) {
    return CNRecentCallResolve(self, (IMP)gCHOrigDisplayName, _cmd);
}

static NSString *CNRecentCallName(id self, SEL _cmd) {
    return CNRecentCallResolve(self, (IMP)gCHOrigName, _cmd);
}

#pragma mark - 安装

void CACCallerNameInstall(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;

    Class tu = NSClassFromString(@"TUCall");
    if (tu) {
        CNSwizzle(tu, @selector(displayName), (IMP)CNTUCallDisplayName, (void **)&gTUOrigDisplayName);
        CNLog(@"已接管 TUCall.displayName");
    }

    Class ch = NSClassFromString(@"CHRecentCall");
    if (ch) {
        // 两个都接管：不同版本系统「最近通话」取的是不同那一个。
        // 已解析出名字的一侧原样返回，不会互相覆盖。
        if (class_getInstanceMethod(ch, @selector(displayName))) {
            CNSwizzle(ch, @selector(displayName), (IMP)CNRecentCallDisplayName, (void **)&gCHOrigDisplayName);
            CNLog(@"已接管 CHRecentCall.displayName");
        }
        if (class_getInstanceMethod(ch, @selector(name))) {
            CNSwizzle(ch, @selector(name), (IMP)CNRecentCallName, (void **)&gCHOrigName);
            CNLog(@"已接管 CHRecentCall.name");
        }
    }
}
