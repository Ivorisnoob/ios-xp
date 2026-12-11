#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Key taken from the app itself, so it always matches the app's language.
FOUNDATION_EXPORT NSString *AALocalizedString(NSString *key);

// Selected language code: "en", "ru", etc.
FOUNDATION_EXPORT NSString *AALocalizationLanguage(void);

NS_ASSUME_NONNULL_END
