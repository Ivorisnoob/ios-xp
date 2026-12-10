#import "AASettings.h"
#import "AALocalization.h"

//
// keys and constants
//
NSString *const AASettingsTargetPresetKey = @"aa_xp_target_preset";
NSString *const AASettingsCustomTargetDomainKey = @"aa_xp_custom_domain";

NSString *const AASettingsOriginalDomain = @"aminoapps.com";

NSString *const AASettingsVersion = @"1.0.0";

//
// key of the previous builds, where the domain was stored as a single value
//
static NSString *const AASettingsLegacyTargetDomainKey = @"aa_xp_target_domain";

//
// private state
//
@interface AASettings ()

@property(nonatomic, assign) AASettingsTargetPreset presetValue;
@property(nonatomic, copy) NSString *customDomainValue;

@end

//
// implementation
//
@implementation AASettings

//
// shared instance
//
+ (AASettings *)shared {
  static AASettings *shared = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    shared = [[AASettings alloc] init];
  });
  return shared;
}

- (instancetype)init {
  if (self = [super init]) {
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(userDefaultsDidChange:)
               name:NSUserDefaultsDidChangeNotification
             object:nil];
    [self migrateLegacyValues];
    [self reload];
  }
  return self;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - presets

//
// preset titles and hosts
//
+ (NSString *)titleForPreset:(AASettingsTargetPreset)preset {
  switch (preset) {
  case AASettingsTargetPresetStable:
    return AALocalizedString(@"preset.stable");
  case AASettingsTargetPresetBeta:
    return AALocalizedString(@"preset.beta");
  case AASettingsTargetPresetMirror:
    return AALocalizedString(@"preset.mirror");
  default:
    return AALocalizedString(@"preset.custom");
  }
}

+ (NSString *)serviceHostForPreset:(AASettingsTargetPreset)preset {
  switch (preset) {
  case AASettingsTargetPresetStable:
    return @"service.altamino.top";
  case AASettingsTargetPresetBeta:
    return @"dev-service.altamino.top";
  case AASettingsTargetPresetMirror:
    return @"service.mirror.altamino.top";
  default:
    return nil;
  }
}

+ (NSString *)baseDomainForPreset:(AASettingsTargetPreset)preset {
  switch (preset) {
  case AASettingsTargetPresetStable:
    return @"altamino.top";
  case AASettingsTargetPresetBeta:
    return @"altamino.top";
  case AASettingsTargetPresetMirror:
    return @"mirror.altamino.top";
  default:
    return nil;
  }
}

#pragma mark - reading and writing settings

//
// storage
//
- (void)migrateLegacyValues {
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSString *legacy = [defaults stringForKey:AASettingsLegacyTargetDomainKey];
  if (!legacy) {
    return;
  }

  if ([legacy isEqualToString:@"altamino.top"]) {
    [defaults removeObjectForKey:AASettingsLegacyTargetDomainKey];
    return;
  }

  NSString *normalized = [self normalizedDomain:legacy fallback:nil];
  if (normalized) {
    [defaults setObject:normalized forKey:AASettingsCustomTargetDomainKey];
    [defaults setInteger:AASettingsTargetPresetCustom
                  forKey:AASettingsTargetPresetKey];
  }
  [defaults removeObjectForKey:AASettingsLegacyTargetDomainKey];
}

- (void)reload {
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

  NSInteger preset = [defaults integerForKey:AASettingsTargetPresetKey];
  if (preset < AASettingsTargetPresetStable ||
      preset > AASettingsTargetPresetCustom) {
    preset = AASettingsTargetPresetStable;
  }

  NSString *custom = [self
      normalizedDomain:[defaults stringForKey:AASettingsCustomTargetDomainKey]
              fallback:nil];

  @synchronized(self) {
    self.presetValue = (AASettingsTargetPreset)preset;
    self.customDomainValue = custom;
  }
}

- (void)userDefaultsDidChange:(NSNotification *)notification {
  [self reload];
}

+ (NSString *)originalDomain {
  return AASettingsOriginalDomain;
}

- (AASettingsTargetPreset)targetPreset {
  @synchronized(self) {
    return self.presetValue;
  }
}

- (void)setTargetPreset:(AASettingsTargetPreset)preset {
  [[NSUserDefaults standardUserDefaults] setInteger:preset
                                             forKey:AASettingsTargetPresetKey];
  [self reload];
}

- (NSString *)customTargetDomain {
  @synchronized(self) {
    return self.customDomainValue ?: @"";
  }
}

- (void)setCustomTargetDomain:(NSString *)domain {
  NSString *normalized = [self normalizedDomain:domain fallback:nil];
  if (!normalized) {
    return;
  }

  [[NSUserDefaults standardUserDefaults]
      setObject:normalized
         forKey:AASettingsCustomTargetDomainKey];
  [self reload];
}

- (NSString *)effectiveTargetDomain {
  AASettingsTargetPreset preset = self.targetPreset;

  if (preset == AASettingsTargetPresetCustom) {
    NSString *custom = self.customTargetDomain;
    if (custom.length > 0) {
      return custom;
    }
    preset = AASettingsTargetPresetStable;
  }

  NSString *service = [AASettings serviceHostForPreset:preset];
  if (service.length > 0) {
    return service;
  }

  return [AASettings baseDomainForPreset:preset] ?: @"";
}

- (NSString *)effectiveBaseDomain {
  AASettingsTargetPreset preset = self.targetPreset;

  if (preset == AASettingsTargetPresetCustom) {
    NSString *custom = self.customTargetDomain;
    if (custom.length > 0) {
      return custom;
    }
    preset = AASettingsTargetPresetStable;
  }

  return [AASettings baseDomainForPreset:preset] ?: @"";
}

- (void)resetToDefaults {
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  [defaults removeObjectForKey:AASettingsTargetPresetKey];
  [defaults removeObjectForKey:AASettingsCustomTargetDomainKey];
  [defaults removeObjectForKey:AASettingsLegacyTargetDomainKey];
  [self reload];
}

#pragma mark - helpers

//
// domain normalization
//
- (NSString *)normalizedDomain:(NSString *)domain
                      fallback:(NSString *)fallback {
  if (!domain) {
    return fallback;
  }

  NSString *result = [domain
      stringByTrimmingCharactersInSet:[NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];

  NSRange schemeRange = [result rangeOfString:@"://"];
  if (schemeRange.location != NSNotFound) {
    result = [result substringFromIndex:NSMaxRange(schemeRange)];
  }

  NSRange pathRange = [result rangeOfString:@"/"];
  if (pathRange.location != NSNotFound) {
    result = [result substringToIndex:pathRange.location];
  }

  result = [result lowercaseString];

  if (result.length == 0) {
    return fallback;
  }

  return result;
}

#pragma mark - redirection

//
// url rewriting
//
- (NSString *)redirectedURLString:(NSString *)string {
  if (!string) {
    return string;
  }

  AASettingsTargetPreset preset = self.targetPreset;
  NSString *original = [AASettings originalDomain];
  NSString *serviceHost = [AASettings serviceHostForPreset:preset];
  NSString *baseDomain = nil;

  if (preset == AASettingsTargetPresetCustom) {
    NSString *custom = self.customTargetDomain;
    if (custom.length == 0) {
      return string;
    }
    baseDomain = custom;
  } else {
    baseDomain = [AASettings baseDomainForPreset:preset];
  }

  if (baseDomain.length == 0) {
    return string;
  }

  if ([original isEqualToString:baseDomain] &&
      (serviceHost.length == 0 || [serviceHost isEqualToString:original])) {
    return string;
  }

  NSMutableString *result = [string mutableCopy];

  // The main service host is replaced as a whole: service.aminoapps.com ->
  // <service of the preset>.
  if (serviceHost.length > 0) {
    NSString *originalService = [@"service." stringByAppendingString:original];
    [result replaceOccurrencesOfString:originalService
                            withString:serviceHost
                               options:NSCaseInsensitiveSearch
                                 range:NSMakeRange(0, result.length)];
  }

  // The other hosts of the app (api, pm1, af1 and so on) are replaced with the
  // base domain.
  [result replaceOccurrencesOfString:original
                          withString:baseDomain
                             options:NSCaseInsensitiveSearch
                               range:NSMakeRange(0, result.length)];

  return result;
}

@end
