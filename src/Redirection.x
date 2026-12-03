#import <Foundation/Foundation.h>

#import "AASettings.h"

//
// hostname redirection
//
// The original hostname (aminoapps.com by default) is replaced with the target
// hostname (altamino.top by default). Both of them can be changed in the tweak
// menu, see AASettingsViewController.
//
%hook NSURL

- (instancetype)initWithString:(NSString *)URLString {
	return %orig([[AASettings shared] redirectedURLString:URLString]);
}

- (instancetype)initWithString:(NSString *)URLString relativeToURL:(NSURL *)baseURL {
	return %orig([[AASettings shared] redirectedURLString:URLString], baseURL);
}

+ (instancetype)URLWithString:(NSString *)URLString {
	return %orig([[AASettings shared] redirectedURLString:URLString]);
}

+ (instancetype)URLWithString:(NSString *)URLString relativeToURL:(NSURL *)baseURL {
	return %orig([[AASettings shared] redirectedURLString:URLString], baseURL);
}

%end
