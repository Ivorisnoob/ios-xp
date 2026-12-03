#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

//
// localization
//
// key is taken from app itself so it always matches app's language
//
FOUNDATION_EXPORT NSString *AALocalizedString(NSString *key);

//
// the code of the selected language: "en", "ru" and etc
//
FOUNDATION_EXPORT NSString *AALocalizationLanguage(void);

NS_ASSUME_NONNULL_END
