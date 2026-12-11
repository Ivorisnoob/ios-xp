#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AASettingsTargetPreset) {
  AASettingsTargetPresetStable = 0,
  AASettingsTargetPresetBeta = 1,
  AASettingsTargetPresetMirror = 2,
  AASettingsTargetPresetCustom = 3
};

extern NSString *const AASettingsTargetPresetKey;
extern NSString *const AASettingsCustomTargetDomainKey;

extern NSString *const AASettingsOriginalDomain;

extern NSString *const AASettingsVersion;

@interface AASettings : NSObject

@property(class, nonatomic, readonly) AASettings *shared;

+ (NSString *)originalDomain;

- (AASettingsTargetPreset)targetPreset;
- (void)setTargetPreset:(AASettingsTargetPreset)preset;

- (NSString *)customTargetDomain;
- (void)setCustomTargetDomain:(NSString *)domain;

- (NSString *)effectiveTargetDomain;

// Base domain the app is redirected to (altamino.top, mirror.altamino.top or
// the custom domain), without the service. prefix.
- (NSString *)effectiveBaseDomain;

+ (NSString *)titleForPreset:(AASettingsTargetPreset)preset;

+ (nullable NSString *)serviceHostForPreset:(AASettingsTargetPreset)preset;

+ (nullable NSString *)baseDomainForPreset:(AASettingsTargetPreset)preset;

- (void)resetToDefaults;

- (nullable NSString *)redirectedURLString:(nullable NSString *)string;

@end

NS_ASSUME_NONNULL_END
