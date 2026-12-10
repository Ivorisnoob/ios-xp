#import <Foundation/Foundation.h>
#import <objc/runtime.h>

//
// slow message sending
//
// Before signed actions (sending a chat message included) the app asks App
// Attest for a key and then POSTs it to service.aminoapps.com/.../security/public_key.
// On a sideloaded, re-signed app App Attest can never succeed, so every send
// waits on it before giving up. Fail it straight away with
// DCErrorFeatureUnsupported so the app takes its fallback path at once.
//
@interface DCAppAttestService : NSObject
@end

static NSError *AAAppAttestUnsupportedError(void) {
    return [NSError errorWithDomain:@"com.apple.devicecheck.error"
                               code:1 // DCErrorFeatureUnsupported
                           userInfo:@{NSLocalizedDescriptionKey: @"App Attest is unavailable in sideloaded builds"}];
}

%group AppAttest

%hook DCAppAttestService

- (void)generateKeyWithCompletionHandler:(void (^)(NSString *, NSError *))completionHandler {
    if (!completionHandler) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        completionHandler(nil, AAAppAttestUnsupportedError());
    });
}

- (void)attestKey:(NSString *)keyId clientDataHash:(NSData *)clientDataHash completionHandler:(void (^)(NSData *, NSError *))completionHandler {
    if (!completionHandler) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        completionHandler(nil, AAAppAttestUnsupportedError());
    });
}

- (void)generateAssertion:(NSString *)keyId clientDataHash:(NSData *)clientDataHash completionHandler:(void (^)(NSData *, NSError *))completionHandler {
    if (!completionHandler) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        completionHandler(nil, AAAppAttestUnsupportedError());
    });
}

%end

%end

%ctor {
    if (objc_getClass("DCAppAttestService")) {
        %init(AppAttest);
    }
}
