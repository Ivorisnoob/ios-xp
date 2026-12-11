#import <Foundation/Foundation.h>
#import <objc/runtime.h>

//
// voice chats load forever
//
// The app files live-channel events under "rtcchat,<ndcId>,<threadId>". The
// AltAmino websocket sends some of them (t=102 user list, t=111 channel status,
// t=106/107 user joined/left) with a threadId but no ndcId, so the app can't
// match them to the open chat and the voice chat never finishes loading.
// Learn threadId -> ndcId from the frames the app sends and fill it in.
//
static NSMutableDictionary<NSString *, NSNumber *> *AAThreadCommunities;
static NSLock *AAThreadCommunitiesLock;

static NSData *AAFrameData(id message) {
    if ([message isKindOfClass:[NSData class]]) return message;
    if ([message isKindOfClass:[NSString class]]) return [message dataUsingEncoding:NSUTF8StringEncoding];
    return nil;
}

static void AALearnThreadCommunity(id message) {
    NSData *data = AAFrameData(message);
    NSDictionary *frame = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSDictionary *o = [frame isKindOfClass:[NSDictionary class]] && [frame[@"o"] isKindOfClass:[NSDictionary class]] ? frame[@"o"] : nil;
    if ([o[@"threadId"] isKindOfClass:[NSString class]] && [o[@"ndcId"] isKindOfClass:[NSNumber class]]) {
        [AAThreadCommunitiesLock lock];
        AAThreadCommunities[o[@"threadId"]] = o[@"ndcId"];
        [AAThreadCommunitiesLock unlock];
    }
}

static id AAFillMissingCommunity(id message) {
    NSData *data = AAFrameData(message);
    if (!data || data.length > 512 * 1024) return message;

    NSMutableDictionary *frame = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil];
    if (![frame isKindOfClass:[NSMutableDictionary class]] || ![frame[@"o"] isKindOfClass:[NSMutableDictionary class]]) return message;

    NSMutableDictionary *o = frame[@"o"];
    NSString *threadId = [o[@"threadId"] isKindOfClass:[NSString class]] ? o[@"threadId"] : nil;
    if (!threadId) return message;
    if (o[@"ndcId"]) {
        AALearnThreadCommunity(message);
        return message;
    }

    [AAThreadCommunitiesLock lock];
    NSNumber *ndcId = AAThreadCommunities[threadId];
    [AAThreadCommunitiesLock unlock];
    if (!ndcId) return message;

    o[@"ndcId"] = ndcId;
    NSData *fixed = [NSJSONSerialization dataWithJSONObject:frame options:0 error:nil];
    if (!fixed) return message;
    return [message isKindOfClass:[NSData class]] ? fixed : [[NSString alloc] initWithData:fixed encoding:NSUTF8StringEncoding];
}

%group VoiceChatNdcId

// Swift class Main.NDCRTCEngine, which receives the live-channel frames
%hook _TtC4Main12NDCRTCEngine

- (void)webSocket:(id)socket didReceiveMessage:(id)message {
    @try {
        message = AAFillMissingCommunity(message);
    } @catch (__unused NSException *e) {
    }
    %orig(socket, message);
}

%end

// every frame the app sends goes through here
%hook NDCSRWebSocket

- (void)writeWithText:(id)text {
    @try {
        AALearnThreadCommunity(text);
    } @catch (__unused NSException *e) {
    }
    %orig(text);
}

%end

%end

%ctor {
    AAThreadCommunities = [NSMutableDictionary dictionary];
    AAThreadCommunitiesLock = [NSLock new];
    if (objc_getClass("_TtC4Main12NDCRTCEngine") && objc_getClass("NDCSRWebSocket")) {
        %init(VoiceChatNdcId);
    }
}
