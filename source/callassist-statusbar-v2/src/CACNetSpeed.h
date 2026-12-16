//
//  CACNetSpeed.h
//  CallAssistStatusBar v2
//
//  网速采样：读 getifaddrs 里 en* / pdp_ip* 的收发字节，做差分。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACNetSpeed : NSObject

@property (nonatomic, readonly) double downBytesPerSec;
@property (nonatomic, readonly) double upBytesPerSec;

+ (instancetype)shared;

// 采样一次；间隔过短会自动跳过，不会抖动
- (void)sample;

@end

NS_ASSUME_NONNULL_END
