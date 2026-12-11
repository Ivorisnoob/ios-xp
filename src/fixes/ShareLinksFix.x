#import <Foundation/Foundation.h>

#import "AASettings.h"

//
// share links: "Copy link" copies nothing, tapped links open in the browser
//
// 1. Copy link goes through -[NDCContext getLinkForObject:completion:], which
//    POSTs link-translation and reads linkInfo.shareURLShortCode. The server
//    answers in the newer shape (linkInfoV2.extensions.linkInfo...), so the
//    app gets nil and copies an empty string. getLinkForObjectV2:targetCode:
//    completion: reads exactly that shape and calls back with the same
//    arguments, so send the old call through it.
// 2. A tapped link opens in the app only when its host ends with
//    -[NDCClient permlinkDomain], which the app sets to "aminoapps.com" at
//    launch. Report the target domain instead. Other subdomains (media.,
//    service.) aren't share links, so they keep opening as web pages.
//
@interface NDCContext : NSObject
- (void)getLinkForObjectV2:(id)object targetCode:(NSInteger)targetCode completion:(id)completion;
@end

%hook NDCContext

- (void)getLinkForObject:(id)object completion:(id)completion {
    [self getLinkForObjectV2:object targetCode:1 completion:completion];
}

%end

%hook NDCClient

- (id)permlinkDomain {
    return [[AASettings shared] effectiveBaseDomain] ?: %orig;
}

%end

%hook NDCNavigator

- (BOOL)handleShareLinkNatively:(NSURL *)url {
    NSString *domain = [[AASettings shared] effectiveBaseDomain].lowercaseString;
    NSString *host = [url isKindOfClass:[NSURL class]] ? url.host.lowercaseString : nil;
    if (domain.length && host.length && ![host isEqualToString:domain] &&
        ![host isEqualToString:[@"www." stringByAppendingString:domain]]) {
        return NO;
    }
    return %orig;
}

%end
