//
//  DISystemMonitor.m
//  由 DateInfo.dylib 反编译重建
//
//  这个类负责把「充电 / 电池 / 蓝牙 / CPU / 内存 / 存储 / 温控 / IP / 步数 / 运行时长」
//  采集成一个 DISystemSnapshot 交给气泡去画。
//
//  mask 位含义（从 startWithMask: / populatePowerSourceInto:mask: 里逐位对出来的）：
//      bit2  充电      bit3  电池      bit4  蓝牙     bit5  CPU
//      bit6  内存      bit7  存储      bit8  温控     bit9  IP
//      bit10 运行时长  bit11 步数
//

#import "DISystemMonitor.h"
#import "DISystemSnapshot.h"
#import "DIBluetoothBatteryItem.h"

#import <IOKit/IOKitLib.h>
#import <mach/mach.h>
#import <mach/host_info.h>
#import <sys/sysctl.h>
#import <ifaddrs.h>
#import <arpa/inet.h>
#import <net/if.h>
#import <dlfcn.h>
#import <spawn.h>
#import <objc/message.h>
#import <unistd.h>

// 原二进制里是独立的 C 函数 _DIWeatherLog，这里用 NSLog 顶上
static void DIWeatherLog(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    NSLog(@"[DateInfo] %@", msg);
}

#pragma mark - CPU 主频（原二进制 FUN_000179a0）

// 原实现走 IORegistry 的 AppleARMIODevice / "pmgr" 节点读电压档位表取最高频；
// 这里用等价的 sysctl，取不到就返回 0（上层会退化成只显示占用率）。
static unsigned int DIMaxCPUMHz(void)
{
    static unsigned int cached = 0;
    static BOOL resolved = NO;
    if (resolved) {
        return cached;
    }
    resolved = YES;
    uint64_t freq = 0;
    size_t size = sizeof(freq);
    if (sysctlbyname("hw.cpufrequency_max", &freq, &size, NULL, 0) == 0 && freq > 0) {
        cached = (unsigned int)(freq / 1000000ULL);
    }
    return cached;
}

#pragma mark - 当天 key（原二进制 FUN_00019bb4）

// yyyyMMdd，用来判断步数缓存是不是今天的
static long long DIDayKey(void)
{
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                 fromDate:[NSDate date]];
    return (long long)c.year * 10000 + (long long)c.month * 100 + (long long)c.day;
}

#pragma mark - 步数助手程序（原二进制 FUN_00019c68）

// 在原二进制所在目录的上一级找 /usr/libexec/dateinfo-steps
static NSString *DIStepsHelperPath(void)
{
    static NSString *cached = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Dl_info info;
        if (dladdr((void *)DIStepsHelperPath, &info) == 0 || !info.dli_fname) {
            return;
        }
        NSString *selfPath = [NSString stringWithUTF8String:info.dli_fname];
        NSArray<NSString *> *markers = @[ @"/Library/MobileSubstrate/DynamicLibraries/",
                                          @"/usr/lib/",
                                          @"/var/jb/" ];
        for (NSString *marker in markers) {
            NSRange r = [selfPath rangeOfString:marker];
            if (r.location == NSNotFound) {
                continue;
            }
            NSString *dir = [selfPath substringToIndex:r.location];
            NSString *candidate = [dir stringByAppendingString:@"/usr/libexec/dateinfo-steps"];
            if (access(candidate.UTF8String, X_OK) == 0) {
                cached = candidate;
                return;
            }
        }
    });
    return cached;
}

// 跑一次助手程序，读回它的标准输出
static NSString *DIRunStepsHelper(NSString *path)
{
    if (path.length == 0) {
        return nil;
    }
    int fds[2];
    if (pipe(fds) != 0) {
        return nil;
    }
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, fds[1], STDOUT_FILENO);
    posix_spawn_file_actions_addclose(&actions, fds[0]);

    const char *argv[] = { path.UTF8String, NULL };
    pid_t pid = 0;
    int rc = posix_spawn(&pid, path.UTF8String, &actions, NULL, (char *const *)argv, NULL);
    posix_spawn_file_actions_destroy(&actions);
    close(fds[1]);
    if (rc != 0) {
        close(fds[0]);
        return nil;
    }

    NSMutableData *data = [NSMutableData data];
    char buf[256];
    ssize_t n = 0;
    while ((n = read(fds[0], buf, sizeof(buf))) > 0) {
        [data appendBytes:buf length:(NSUInteger)n];
    }
    close(fds[0]);
    int status = 0;
    waitpid(pid, &status, 0);
    if (data.length == 0) {
        return nil;
    }
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

#pragma mark - 存储容量文案

// 原二进制里有一张 {16,32,64,128,256,512} 的档位表，实际容量落在 ±6% 内就按整数标
static NSString *DIStorageTotalText(double totalGB)
{
    if (totalGB <= 0.0) {
        return @"";
    }
    if (totalGB >= 900.0 && totalGB <= 1100.0) {
        return @"1TB";
    }
    if (totalGB >= 1800.0 && totalGB <= 2200.0) {
        return @"2TB";
    }
    static const int nominal[] = { 16, 32, 64, 128, 256, 512 };
    for (size_t i = 0; i < sizeof(nominal) / sizeof(nominal[0]); i++) {
        if (fabs(totalGB - (double)nominal[i]) <= (double)nominal[i] * 0.06) {
            return [NSString stringWithFormat:@"%dGB", nominal[i]];
        }
    }
    return [NSString stringWithFormat:@"%.0fGB", totalGB];
}

#pragma mark - DISystemMonitor

@implementation DISystemMonitor

@synthesize lastCPUUsagePercent = _lastCPUUsagePercent;
@synthesize generation = _generation;
@synthesize cachedStepsUpdatedAt = _cachedStepsUpdatedAt;
@synthesize hasPrevCPUTicks = _hasPrevCPUTicks;
@synthesize cachedStepsText = _cachedStepsText;
@synthesize activeMask = _activeMask;
@synthesize cachedNetworkIPText = _cachedNetworkIPText;
@synthesize cachedStepsDayKey = _cachedStepsDayKey;
@synthesize cachedHasValidIP = _cachedHasValidIP;
@synthesize maxCPUMHz = _maxCPUMHz;
@synthesize prevCPUTotal = _prevCPUTotal;
@synthesize prevCPUActive = _prevCPUActive;
@synthesize stepsFetching = _stepsFetching;
@synthesize started = _started;
@synthesize onAsyncUpdate = _onAsyncUpdate;
@synthesize cachedStorageText = _cachedStorageText;

#pragma mark - init
- (id)init
{
    self = [super init];
    if (self) {
        _maxCPUMHz = DIMaxCPUMHz();
        _lastCPUUsagePercent = -1.0;
    }
    return self;
}

#pragma mark - dealloc
- (void)dealloc
{
    [self stop];
}

#pragma mark - startWithMask:
- (void)startWithMask:(unsigned long long)arg1
{
    self.activeMask = arg1;
    self.started = YES;
    self.hasPrevCPUTicks = NO;
    self.lastCPUUsagePercent = -1.0;

    unsigned long long gen = self.generation + 1;
    self.generation = gen;

    if ((arg1 >> 5) & 1) {              // CPU
        [self sampleCPUUsagePercent];
        // 250ms 后再采一次，才有两次采样可以算占用率
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(250 * NSEC_PER_MSEC)),
                       dispatch_get_main_queue(), ^{
            typeof(self) self_ = weakSelf;
            if (!self_ || self_.generation != gen) {
                return;
            }
            [self_ sampleCPUUsagePercent];
            if (self_.onAsyncUpdate) {
                self_.onAsyncUpdate();
            }
        });
    }
    if ((arg1 >> 11) & 1) {             // 步数
        [self triggerStepsFetchIfNeededWithGeneration:gen];
    }
}

#pragma mark - updateMask:
- (void)updateMask:(unsigned long long)arg1
{
    unsigned long long before = self.activeMask;
    self.activeMask = arg1;
    if (!self.started) {
        return;
    }
    // 新开了 CPU，需要重新走一遍启动流程（重置采样基线）
    if (((arg1 >> 5) & 1) && !((before >> 5) & 1)) {
        [self startWithMask:arg1];
        return;
    }
    // 新开了步数，立刻补一次
    if (((arg1 >> 11) & 1) && !((before >> 11) & 1)) {
        [self triggerStepsFetchIfNeededWithGeneration:self.generation];
    }
}

#pragma mark - stop
- (void)stop
{
    self.started = NO;
    self.generation = self.generation + 1;
    self.activeMask = 0;
    self.hasPrevCPUTicks = NO;
    self.lastCPUUsagePercent = -1.0;
}

#pragma mark - populatePowerSourceInto:mask:
- (void)populatePowerSourceInto:(id)arg1 mask:(unsigned long long)arg2
{
    DISystemSnapshot *snap = (DISystemSnapshot *)arg1;
    unsigned int mask = (unsigned int)arg2;

    // iOS 上没有 kIOMasterPortDefault，主端口就是 0
    io_service_t service = IOServiceGetMatchingService((mach_port_t)0,
                                                       IOServiceMatching("IOPMPowerSource"));
    NSDictionary *d = nil;
    if (service) {
        CFMutableDictionaryRef props = NULL;
        kern_return_t kr = IORegistryEntryCreateCFProperties(service, &props,
                                                             kCFAllocatorDefault, 0);
        IOObjectRelease(service);
        if (kr == 0 && props) {
            d = (__bridge_transfer NSDictionary *)props;
        }
    }
    if (!d) {
        if ((mask >> 2) & 1) {
            snap.chargingText = @"未充电";
        }
        return;
    }

    BOOL external = [d[@"ExternalConnected"] boolValue];
    BOOL charging = [d[@"IsCharging"] boolValue];
    long long capacity = [d[@"CurrentCapacity"] integerValue];
    long long voltage = [d[@"Voltage"] longLongValue];

    long long amperage = 0;
    NSNumber *amp = d[@"InstantAmperage"];
    if (!amp) {
        amp = d[@"Amperage"];
    }
    if (amp) {
        amperage = [amp longLongValue];
    }

    if ((mask >> 2) & 1) {              // 充电
        snap.isExternalConnected = external;
        snap.isCharging = external && charging;

        if (!external) {
            snap.chargingText = @"未充电";
            snap.chargingModeText = @"无";
            snap.chargingActualWattsText = nil;
            snap.chargingVoltageText = nil;
        } else {
            NSDictionary *adapter = [d[@"AdapterDetails"] isKindOfClass:[NSDictionary class]]
                                  ? d[@"AdapterDetails"] : nil;

            NSString *desc = [adapter[@"Description"] isKindOfClass:[NSString class]]
                           ? [adapter[@"Description"] stringByTrimmingCharactersInSet:
                              [NSCharacterSet whitespaceAndNewlineCharacterSet]]
                           : nil;
            if (desc.length == 0) {
                snap.chargingModeText = [adapter[@"IsWireless"] boolValue] ? @"无线充电" : @"有线充电";
            } else {
                snap.chargingModeText = desc;
            }

            // 实测功率：优先适配器自报的 Watts，其次 V*I，最后用电池的电压电流反推
            double watts = [adapter[@"Watts"] doubleValue];
            if (watts <= 0.0 && adapter) {
                double v = [adapter[@"Voltage"] doubleValue];
                double c = [adapter[@"Current"] doubleValue];
                if (v > 0.0 && c > 0.0) {
                    watts = (v / 1000.0) * (c / 1000.0);
                }
            }
            if (watts <= 0.0) {
                watts = fabs((voltage / 1000.0) * (amperage / 1000.0));
            }
            snap.chargingActualWattsText = [NSString stringWithFormat:@"%.1fW", watts];

            snap.chargingVoltageText = (voltage >= 1)
                                     ? [NSString stringWithFormat:@"%.2fV", voltage / 1000.0]
                                     : @"--";

            // 充满判定：没在充电且电量 >= 100
            BOOL full = !charging && capacity >= 100;
            if (full) {
                snap.chargingText = @"已充满";
            } else if (watts < 0.05) {
                snap.chargingText = charging ? @"充电中" : @"已连接";
            } else {
                BOOL fractional = fabs(watts - (double)(long long)watts) >= 0.05;
                snap.chargingText = [NSString stringWithFormat:(fractional ? @"%.1fW" : @"%.0fW"), watts];
            }
        }
    }

    if ((mask >> 3) & 1) {              // 电池
        snap.batteryLevelPercent = capacity;

        double temp = [d[@"Temperature"] doubleValue] / 100.0;
        long long rawMax = [d[@"AppleRawMaxCapacity"] integerValue];
        long long nominal = [d[@"NominalChargeCapacity"] integerValue];
        long long design = [d[@"DesignCapacity"] integerValue];
        long long cycles = [d[@"CycleCount"] integerValue];
        if (nominal < 1) {
            nominal = rawMax;
        }

        double health;
        if (design < 1 || nominal < 1) {
            health = [d[@"MaximumCapacityPercent"] doubleValue];
        } else {
            health = ((double)nominal / (double)design) * 100.0;
        }
        if (health > 100.0) {
            health = 100.0;
        }

        snap.batteryLevelText = [NSString stringWithFormat:@"%lld%%", capacity];
        if (health >= 99.95) {
            snap.batteryHealthText = @"100%";
        } else if (health <= 0.0) {
            snap.batteryHealthText = @"--";
        } else {
            snap.batteryHealthText = [NSString stringWithFormat:@"%.1f%%", health];
        }

        snap.batteryTempText = (temp > 0.0) ? [NSString stringWithFormat:@"%.1f°", temp] : @"--";
        snap.batteryCycleText = (cycles >= 1) ? [NSString stringWithFormat:@"%lld次", cycles] : @"--";
        snap.batteryCurrentText = [NSString stringWithFormat:(amperage > 0 ? @"+%lldmA" : @"%lldmA"),
                                   amperage];
        snap.batteryRemainText = (nominal >= 1) ? [NSString stringWithFormat:@"%lldmAh", nominal] : @"--";
    }
}

#pragma mark - sampleCPUUsagePercent
- (double)sampleCPUUsagePercent
{
    natural_t cpuCount = 0;
    processor_info_array_t info = NULL;
    mach_msg_type_number_t infoCount = 0;

    host_t host = mach_host_self();
    kern_return_t kr = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO,
                                           &cpuCount, &info, &infoCount);
    if (kr != KERN_SUCCESS || !info) {
        return self.lastCPUUsagePercent;
    }

    uint64_t total = 0;
    uint64_t active = 0;
    for (natural_t i = 0; i < cpuCount; i++) {
        // 每个 CPU 4 个计数：user / system / idle / nice
        uint64_t user   = info[i * CPU_STATE_MAX + CPU_STATE_USER];
        uint64_t system = info[i * CPU_STATE_MAX + CPU_STATE_SYSTEM];
        uint64_t idle   = info[i * CPU_STATE_MAX + CPU_STATE_IDLE];
        uint64_t nice   = info[i * CPU_STATE_MAX + CPU_STATE_NICE];
        uint64_t busy = user + system + nice;
        active += busy;
        total += busy + idle;
    }
    vm_deallocate(mach_task_self(), (vm_address_t)info, infoCount * sizeof(integer_t));

    if (self.hasPrevCPUTicks && self.prevCPUTotal < total) {
        uint64_t dActive = (active >= self.prevCPUActive) ? (active - self.prevCPUActive) : 0;
        uint64_t dTotal = total - self.prevCPUTotal;
        double pct = ((double)dActive / (double)dTotal) * 100.0;
        if (pct < 0.0) {
            pct = 0.0;
        }
        if (pct > 100.0) {
            pct = 100.0;
        }
        self.lastCPUUsagePercent = pct;
    }
    self.prevCPUActive = active;
    self.prevCPUTotal = total;
    self.hasPrevCPUTicks = YES;

    return self.lastCPUUsagePercent;
}

#pragma mark - sampleCPUText
- (id)sampleCPUText
{
    unsigned int mhz = self.maxCPUMHz;
    if (mhz == 0) {
        mhz = DIMaxCPUMHz();
    }
    double pct = [self sampleCPUUsagePercent];

    if (mhz == 0 || pct < 0.0) {
        if (mhz == 0) {
            if (pct < 0.0) {
                return @"--";
            }
            return [NSString stringWithFormat:@"%.1f%%", pct];
        }
        return [NSString stringWithFormat:@"%uMHz/--%%", mhz];
    }
    return [NSString stringWithFormat:@"%uMHz/%.1f%%", mhz, pct];
}

#pragma mark - sampleMemoryText
- (id)sampleMemoryText
{
    vm_size_t pageSize = 0;
    host_t host = mach_host_self();
    if (host_page_size(host, &pageSize) != KERN_SUCCESS || pageSize == 0) {
        pageSize = 16384;
    }

    vm_statistics64_data_t vmstat;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vmstat, &count) != KERN_SUCCESS) {
        return @"--";
    }

    // 已用 = 活跃 + 固定 + 压缩 + 预读（与原实现的取法一致）
    uint64_t usedPages = (uint64_t)vmstat.active_count
                       + (uint64_t)vmstat.wire_count
                       + (uint64_t)vmstat.compressor_page_count
                       + (uint64_t)vmstat.speculative_count;
    double usedMB = (double)(usedPages * pageSize) / (1024.0 * 1024.0);

    static NSString *totalText = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        uint64_t memSize = 0;
        size_t size = sizeof(memSize);
        if (sysctlbyname("hw.memsize", &memSize, &size, NULL, 0) != 0 || memSize == 0) {
            memSize = 4ULL * 1024 * 1024 * 1024;
        }
        totalText = [NSString stringWithFormat:@"%.0fGB",
                     (double)memSize / (1024.0 * 1024.0 * 1024.0)];
    });

    if (usedMB >= 1024.0) {
        return [NSString stringWithFormat:@"%.2fGB/%@", usedMB / 1024.0, totalText];
    }
    return [NSString stringWithFormat:@"%.0fMB/%@", usedMB, totalText];
}

#pragma mark - sampleStorageTextWithForce:
- (id)sampleStorageTextWithForce:(BOOL)arg1
{
    if (!arg1 && self.cachedStorageText) {
        return self.cachedStorageText;
    }

    NSURL *url = [NSURL fileURLWithPath:@"/var"];
    NSError *error = nil;
    NSDictionary *values = [url resourceValuesForKeys:@[ NSURLVolumeTotalCapacityKey,
                                                         NSURLVolumeAvailableCapacityForImportantUsageKey,
                                                         NSURLVolumeAvailableCapacityKey ]
                                                error:&error];
    if (!values) {
        return self.cachedStorageText ?: @"--";
    }

    double total = [values[NSURLVolumeTotalCapacityKey] doubleValue];
    id availValue = values[NSURLVolumeAvailableCapacityForImportantUsageKey];
    if (!availValue) {
        availValue = values[NSURLVolumeAvailableCapacityKey];
    }
    double avail = [availValue doubleValue];

    if (total <= 0.0) {
        return self.cachedStorageText ?: @"--";
    }

    double totalGB = total / 1000000000.0;
    NSString *totalText = DIStorageTotalText(totalGB);
    double availGB = avail / 1000000000.0;
    NSString *text = (availGB >= 100.0)
                   ? [NSString stringWithFormat:@"%.1fGB/%@", availGB, totalText]
                   : [NSString stringWithFormat:@"%.2fGB/%@", availGB, totalText];
    self.cachedStorageText = text;
    return text;
}

#pragma mark - sampleUptimeText
- (id)sampleUptimeText
{
    static time_t bootTime = 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        struct timeval tv;
        size_t size = sizeof(tv);
        if (sysctlbyname("kern.boottime", &tv, &size, NULL, 0) == 0) {
            bootTime = tv.tv_sec;
        }
    });

    if (bootTime < 1) {
        return @"--";
    }
    time_t now = time(NULL);
    if (bootTime >= now) {
        return @"0分";
    }
    long long seconds = (long long)(now - bootTime);
    long long days = seconds / 86400;
    long long hours = (seconds % 86400) / 3600;
    long long minutes = (seconds % 3600) / 60;
    if (days > 0) {
        return [NSString stringWithFormat:@"%lld天%lld小时%lld分", days, hours, minutes];
    }
    if (hours > 0) {
        return [NSString stringWithFormat:@"%lld小时%lld分", hours, minutes];
    }
    return [NSString stringWithFormat:@"%lld分", minutes];
}

#pragma mark - sampleBluetoothDevices
- (id)sampleBluetoothDevices
{
    static Class controllerClass = Nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        controllerClass = NSClassFromString(@"BCBatteryDeviceController");
    });
    if (!controllerClass) {
        return @[];
    }
    SEL sharedSel = NSSelectorFromString(@"sharedInstance");
    if (![controllerClass respondsToSelector:sharedSel]) {
        return @[];
    }
    id controller = ((id (*)(id, SEL))objc_msgSend)(controllerClass, sharedSel);
    SEL devicesSel = NSSelectorFromString(@"connectedDevices");
    if (!controller || ![controller respondsToSelector:devicesSel]) {
        return @[];
    }
    NSArray *devices = ((id (*)(id, SEL))objc_msgSend)(controller, devicesSel);
    if (![devices isKindOfClass:[NSArray class]] || devices.count == 0) {
        return @[];
    }

    NSMutableArray *result = [NSMutableArray arrayWithCapacity:4];
    for (id dev in devices) {
        // 内置电池（手机自己）不算
        if ([dev respondsToSelector:@selector(isInternal)] &&
            ((BOOL (*)(id, SEL))objc_msgSend)(dev, @selector(isInternal))) {
            continue;
        }
        if ([dev respondsToSelector:@selector(isConnected)] &&
            !((BOOL (*)(id, SEL))objc_msgSend)(dev, @selector(isConnected))) {
            continue;
        }
        if (![dev respondsToSelector:@selector(percentCharge)]) {
            continue;
        }
        NSInteger percent = ((NSInteger (*)(id, SEL))objc_msgSend)(dev, @selector(percentCharge));
        if (percent >= 101) {
            continue;
        }

        NSString *name = nil;
        if ([dev respondsToSelector:@selector(name)]) {
            id raw = ((id (*)(id, SEL))objc_msgSend)(dev, @selector(name));
            if ([raw isKindOfClass:[NSString class]]) {
                name = [(NSString *)raw stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            }
        }
        if (name.length == 0) {
            name = @"蓝牙设备";
        }

        // 多部件设备（左右耳 / 充电盒）在名字后面补一个部件标记
        if ([dev respondsToSelector:@selector(parts)]) {
            NSInteger parts = ((NSInteger (*)(id, SEL))objc_msgSend)(dev, @selector(parts));
            NSString *suffix = nil;
            if (parts == 4) {
                suffix = @"(左)";
            } else if (parts == 2) {
                suffix = @"(右)";
            } else if (parts == 1) {
                suffix = @"(盒)";
            }
            if (suffix && [name rangeOfString:suffix].location == NSNotFound) {
                name = [name stringByAppendingString:suffix];
            }
        }

        DIBluetoothBatteryItem *item = [[DIBluetoothBatteryItem alloc] init];
        item.name = name;
        item.percentText = [NSString stringWithFormat:@"%ld%%", (long)percent];
        [result addObject:item];
        if (result.count > 3) {
            break;
        }
    }
    return result;
}

#pragma mark - populateThermalInto:
- (void)populateThermalInto:(id)arg1
{
    DISystemSnapshot *snap = (DISystemSnapshot *)arg1;
    NSInteger state = [NSProcessInfo processInfo].thermalState;
    if (state < 0 || state > 3) {
        return;
    }
    static NSString *texts[] = { @"正常", @"偏热", @"较热", @"过热降频" };
    snap.thermalText = texts[state];
    snap.thermalLevel = state;
}

#pragma mark - populateNetworkIPInto:force:
- (void)populateNetworkIPInto:(id)arg1 force:(BOOL)arg2
{
    DISystemSnapshot *snap = (DISystemSnapshot *)arg1;

    if (!arg2 && self.cachedNetworkIPText) {
        snap.networkIPText = self.cachedNetworkIPText;
        snap.hasValidNetworkIP = self.cachedHasValidIP;
        return;
    }

    NSString *wifi = nil;
    NSString *cellular = nil;

    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) == 0 && list) {
        for (struct ifaddrs *ifa = list; ifa; ifa = ifa->ifa_next) {
            struct sockaddr *addr = ifa->ifa_addr;
            if (!addr || addr->sa_family != AF_INET) {
                continue;
            }
            // IFF_UP 且不是 IFF_LOOPBACK
            if ((ifa->ifa_flags & (IFF_UP | IFF_LOOPBACK)) != IFF_UP) {
                continue;
            }
            if (!ifa->ifa_name) {
                continue;
            }
            char buf[INET_ADDRSTRLEN] = {0};
            if (!inet_ntop(AF_INET, &((struct sockaddr_in *)addr)->sin_addr, buf, sizeof(buf))) {
                continue;
            }
            NSString *ip = [NSString stringWithUTF8String:buf];
            // 排除回环与本机链路地址
            if ([ip hasPrefix:@"127."] || [ip hasPrefix:@"169.254."]) {
                continue;
            }
            if (strcmp(ifa->ifa_name, "en0") == 0) {
                if (!wifi) {
                    wifi = ip;
                }
            } else if (strncmp(ifa->ifa_name, "pdp_ip", 6) == 0) {
                if (!cellular) {
                    cellular = ip;
                }
            }
        }
        freeifaddrs(list);
    }

    NSString *best = wifi ?: cellular;
    self.cachedHasValidIP = (best.length > 0);
    self.cachedNetworkIPText = best.length > 0 ? best : @"未连接";
    snap.networkIPText = self.cachedNetworkIPText;
    snap.hasValidNetworkIP = self.cachedHasValidIP;
}

#pragma mark - triggerStepsFetchIfNeededWithGeneration:
- (void)triggerStepsFetchIfNeededWithGeneration:(unsigned long long)arg1
{
    if (self.stepsFetching) {
        return;
    }
    long long today = DIDayKey();
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (self.cachedStepsDayKey == today && self.cachedStepsText) {
        if (now - self.cachedStepsUpdatedAt < 30.0) {
            return;      // 30 秒内不重复跑
        }
    }

    NSString *helper = DIStepsHelperPath();
    if (helper.length == 0) {
        DIWeatherLog(@"今日步数 | 未找到 dateinfo-steps 助手程序");
        return;
    }

    self.stepsFetching = YES;
    unsigned long long gen = arg1;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSString *output = DIRunStepsHelper(helper);
        NSString *text = nil;
        if (output.length > 0) {
            long long steps = [output longLongValue];
            text = [NSString stringWithFormat:@"%lld 步", steps];
            DIWeatherLog(@"今日步数 | %@", text);
        } else {
            DIWeatherLog(@"今日步数 | HealthKit 查询失败或无权限");
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self_ = weakSelf;
            if (!self_) {
                return;
            }
            self_.stepsFetching = NO;
            if (text) {
                self_.cachedStepsText = text;
                self_.cachedStepsDayKey = today;
                self_.cachedStepsUpdatedAt = CFAbsoluteTimeGetCurrent();
                if (self_.generation == gen && self_.onAsyncUpdate) {
                    self_.onAsyncUpdate();
                }
            }
        });
    });
}

#pragma mark - sampleWithMask:forceStatic:
- (id)sampleWithMask:(unsigned long long)arg1 forceStatic:(BOOL)arg2
{
    DISystemSnapshot *snap = [[DISystemSnapshot alloc] init];
    unsigned int mask = (unsigned int)arg1;

    if (mask & 0xc) {                   // 充电 / 电池
        [self populatePowerSourceInto:snap mask:arg1];
    }
    if ((mask >> 4) & 1) {
        snap.bluetoothDevices = [self sampleBluetoothDevices];
    }
    if ((mask >> 5) & 1) {
        snap.cpuText = [self sampleCPUText];
    }
    if ((mask >> 6) & 1) {
        snap.memoryText = [self sampleMemoryText];
    }
    if ((mask >> 7) & 1) {
        snap.storageText = [self sampleStorageTextWithForce:arg2];
    }
    if ((mask >> 8) & 1) {
        [self populateThermalInto:snap];
    }
    if ((mask >> 9) & 1) {
        [self populateNetworkIPInto:snap force:arg2];
    }
    if ((mask >> 11) & 1) {             // 步数
        if (self.cachedStepsDayKey == DIDayKey() && self.cachedStepsText) {
            snap.stepsText = self.cachedStepsText;
        } else {
            snap.stepsText = @"--";
        }
    }
    if ((mask >> 10) & 1) {
        snap.uptimeText = [self sampleUptimeText];
    }
    return snap;
}

@end
