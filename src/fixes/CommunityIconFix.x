#import <Foundation/Foundation.h>

#import "AASettings.h"

//
// Missing community / chat icons fix.
//

static BOOL AAIsTargetHost(NSString *host) {
    NSString *domain = [[AASettings shared] effectiveBaseDomain];
    if (host.length == 0 || domain.length == 0) return NO;
    host = host.lowercaseString;
    return [host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
}

static NSURL *AAURLFromValue(id value) {
    if ([value isKindOfClass:[NSURL class]]) return value;
    if ([value isKindOfClass:[NSString class]] && [value length] > 0) return [NSURL URLWithString:value];
    return nil;
}

// -[NDCCommunity iconURL120] / iconURL180 build a thumbnail URL by replacing
// "_00" in the icon URL (the old Amino CDN naming, e.g. ..._00.jpg) with
// "_120" / "_180", and return nil when there is no "_00". AltAmino media URLs
// never contain it, so the Chats tab, the sidebar, community cards and
// notifications show no community icon. Fall back to the full-size icon.
@interface NDCCommunity : NSObject
- (id)icon;
@end

%hook NDCCommunity

- (id)iconURL120 {
    return %orig ?: AAURLFromValue([self icon]);
}

- (id)iconURL180 {
    return %orig ?: AAURLFromValue([self icon]);
}

%end

// -[NDCMedia imageURLForSize:] returns "bundle://placeholder_empty.png" for
// sizes it doesn't know how to derive from the URL. For media hosted on the
// target server (chat icons, mostly) use the original URL instead.
@interface NDCMedia : NSObject
- (NSURL *)mediaURL;
@end

%hook NDCMedia

- (id)imageURLForSize:(NSInteger)size {
    id result = %orig;

    BOOL blank = ![result isKindOfClass:[NSString class]] || [result length] == 0 || [result hasPrefix:@"bundle://placeholder"];
    if (!blank || ![self respondsToSelector:@selector(mediaURL)]) return result;

    NSURL *url = [self mediaURL];
    if (![url isKindOfClass:[NSURL class]] || !AAIsTargetHost(url.host)) return result;
    if (![url.scheme isEqualToString:@"https"] && ![url.scheme isEqualToString:@"http"]) return result;

    return url.absoluteString;
}

%end
