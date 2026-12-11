#import <Foundation/Foundation.h>

//
// community profile can't be saved (name, bio, ... changes fail)
//
// Saving a community profile sends two requests and stops at the first error:
//
// 1. POST .../avatar-frame/apply with {"frameId": ""} when no frame is set.
//    The server only treats null as "no frame"; "" fails its ownership check
//    with HTTP 400.
// 2. POST .../user-profile/{uid} with "extensions": {"customTitles": null}.
//    The server expects a list there and rejects null; leaving the key out
//    keeps the titles as they are.
//
// Both go through -[NDCRequestBuilder POST:body:], which forwards to
// POST:query:body: before the body is serialised and signed, so fixing the
// dictionary here keeps NDC-MSG-SIG valid.
//
static BOOL AAIsProfilePath(NSString *path) {
    NSArray<NSString *> *parts = path.pathComponents;
    return parts.count >= 2 &&
           [parts[parts.count - 2] isEqualToString:@"user-profile"] &&
           parts.lastObject.length == 36;
}

static id AAFixedProfileBody(id path, id body) {
    if (![path isKindOfClass:[NSString class]] || ![body isKindOfClass:[NSDictionary class]]) return body;

    NSString *p = [path componentsSeparatedByString:@"?"].firstObject;
    BOOL frameApply = [p hasSuffix:@"/avatar-frame/apply"];
    BOOL profile = AAIsProfilePath(p);
    if (!frameApply && !profile) return body;

    NSMutableDictionary *fixed = [body mutableCopy];
    if (frameApply && [fixed[@"frameId"] isKindOfClass:[NSString class]] && [fixed[@"frameId"] length] == 0) {
        fixed[@"frameId"] = [NSNull null];
    }
    if (profile && fixed[@"customTitles"] == [NSNull null]) {
        [fixed removeObjectForKey:@"customTitles"];
    }
    id extensions = fixed[@"extensions"];
    if (profile && [extensions isKindOfClass:[NSDictionary class]] && extensions[@"customTitles"] == [NSNull null]) {
        NSMutableDictionary *ext = [extensions mutableCopy];
        [ext removeObjectForKey:@"customTitles"];
        fixed[@"extensions"] = ext;
    }
    return fixed;
}

%hook NDCRequestBuilder

- (id)POST:(id)path query:(id)query body:(id)body {
    return %orig(path, query, AAFixedProfileBody(path, body));
}

%end
