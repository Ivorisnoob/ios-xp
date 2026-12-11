#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <zlib.h>

//
// voice chats with Android users (LiveKit)
//
// AltAmino's Android app doesn't use Agora for voice chats. It sends
// "X-Kioraa-RTC: livekit/1" when opening the websocket, gets LiveKit tokens in
// the t=201 channelKey and joins wss://rtc.kioraa.xyz through a LiveKit-backed
// stand-in for Agora's RtcEngine. Without the header the server hands out Agora
// tokens for a room no Android user is in: everyone shows a spinner and nobody
// hears anybody.
//
// Do the same here: ask for LiveKit tokens, and when the app joins Agora with
// one, connect with LiveKit instead (AALiveKit.framework, see livekit/) and
// report back through the app's Agora delegate, so the existing UI keeps working.
//
// Only active when AALiveKit.framework, LiveKitWebRTC.framework and
// RustLiveKitFFI.framework are bundled in the app's Frameworks folder
// (scripts/build-livekit.sh). Otherwise voice chats stay on Agora.
//
static NSString *const AALiveKitDefaultURL = @"wss://rtc.kioraa.xyz";

typedef void (^AAJoinSuccessBlock)(NSString *channel, NSUInteger uid, NSInteger elapsed);

static id AABridge;                 // AALiveKitBridge.shared
static BOOL AACallActive;           // the Agora engine is "in" a LiveKit call
static BOOL AACallJoined;
static __weak id AACallEngine;      // AgoraRtcEngineKit
static NSString *AACallChannel;
static NSUInteger AACallUid;
static AAJoinSuccessBlock AAJoinBlock;
static BOOL AAMicMuted, AAMicDisabled, AAAudience;
static NSInteger AAVolumeIntervalMs = 1000;
static dispatch_source_t AAVolumeTimer;

static NSString *AABridgePath(void) {
    return [NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"AALiveKit.framework/AALiveKit"];
}

static BOOL AAIsLiveKitToken(NSString *token) {
    return [token isKindOfClass:[NSString class]] && [token hasPrefix:@"eyJ"] && [token componentsSeparatedByString:@"."].count == 3;
}

// LiveKit identities are the app's numeric channel uids
static NSUInteger AAUidForIdentity(NSString *identity) {
    if (identity.length == 0) return 0;
    NSScanner *scanner = [NSScanner scannerWithString:identity];
    unsigned long long value = 0;
    if ([scanner scanUnsignedLongLong:&value] && scanner.isAtEnd) return (NSUInteger)value;
    NSData *data = [identity dataUsingEncoding:NSUTF8StringEncoding];
    return (NSUInteger)crc32(0, data.bytes, (uInt)data.length);
}

static id AAEngineDelegate(void) {
    id engine = AACallEngine;
    return [engine respondsToSelector:@selector(delegate)] ? ((id (*)(id, SEL))objc_msgSend)(engine, @selector(delegate)) : nil;
}

static void AAApplyMicrophone(void) {
    if (!AABridge) return;
    // the bridge also checks the token's canPublish (listeners can't publish)
    BOOL enabled = !AAMicMuted && !AAMicDisabled && !AAAudience;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(AABridge, sel_registerName("setMicrophoneEnabled:"), enabled);
}

// rtcEngine:reportAudioVolumeIndicationOfSpeakers:totalVolume: drives the "speaking" rings
static void AAReportSpeakers(void) {
    id engine = AACallEngine, delegate = AAEngineDelegate();
    SEL report = sel_registerName("rtcEngine:reportAudioVolumeIndicationOfSpeakers:totalVolume:");
    if (!AACallActive || !engine || !AABridge || ![delegate respondsToSelector:report]) return;

    NSDictionary *levels = ((id (*)(id, SEL))objc_msgSend)(AABridge, sel_registerName("speakerLevels"));
    Class infoClass = objc_getClass("AgoraRtcAudioVolumeInfo");
    NSMutableArray *speakers = [NSMutableArray array];
    NSUInteger total = 0;
    for (NSString *identity in levels) {
        NSUInteger volume = (NSUInteger)MIN(255.0, MAX(0.0, [levels[identity] doubleValue] * 255.0));
        id info = [infoClass new];
        @try {
            [info setValue:@(identity.length ? AAUidForIdentity(identity) : 0) forKey:@"uid"]; // 0 = local user
            [info setValue:@(volume) forKey:@"volume"];
            [speakers addObject:info];
        } @catch (__unused NSException *e) {
        }
        total = MAX(total, volume);
    }
    ((void (*)(id, SEL, id, id, NSInteger))objc_msgSend)(delegate, report, engine, speakers, (NSInteger)total);
}

static void AAStopVolumeTimer(void) {
    if (AAVolumeTimer) {
        dispatch_source_cancel(AAVolumeTimer);
        AAVolumeTimer = nil;
    }
}

static void AAStartVolumeTimer(void) {
    AAStopVolumeTimer();
    uint64_t interval = (uint64_t)MAX((NSInteger)200, AAVolumeIntervalMs) * NSEC_PER_MSEC;
    AAVolumeTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(AAVolumeTimer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)interval), interval, interval / 10);
    dispatch_source_set_event_handler(AAVolumeTimer, ^{
        AAReportSpeakers();
    });
    dispatch_resume(AAVolumeTimer);
}

// LiveKit events (main queue) -> Agora delegate callbacks
static void AAHandleBridgeEvent(NSString *name, NSDictionary *info) {
    id engine = AACallEngine, delegate = AAEngineDelegate();
    if (!AACallActive || !engine) return;
    NSString *identity = [info[@"identity"] isKindOfClass:[NSString class]] ? info[@"identity"] : @"";

    if ([name isEqualToString:@"joined"]) {
        BOOL rejoin = AACallJoined;
        AACallJoined = YES;
        NSInteger elapsed = [info[@"ms"] integerValue];
        if (!rejoin && AAJoinBlock) AAJoinBlock(AACallChannel, AACallUid, elapsed);
        SEL joined = sel_registerName(rejoin ? "rtcEngine:didRejoinChannel:withUid:elapsed:" : "rtcEngine:didJoinChannel:withUid:elapsed:");
        if ([delegate respondsToSelector:joined]) {
            ((void (*)(id, SEL, id, id, NSUInteger, NSInteger))objc_msgSend)(delegate, joined, engine, AACallChannel, AACallUid, elapsed);
        }
        AAApplyMicrophone();
        AAStartVolumeTimer();
    } else if ([name isEqualToString:@"userJoined"]) {
        SEL s = sel_registerName("rtcEngine:didJoinedOfUid:elapsed:");
        if ([delegate respondsToSelector:s]) ((void (*)(id, SEL, id, NSUInteger, NSInteger))objc_msgSend)(delegate, s, engine, AAUidForIdentity(identity), 0);
    } else if ([name isEqualToString:@"userLeft"]) {
        SEL s = sel_registerName("rtcEngine:didOfflineOfUid:reason:");
        if ([delegate respondsToSelector:s]) ((void (*)(id, SEL, id, NSUInteger, NSUInteger))objc_msgSend)(delegate, s, engine, AAUidForIdentity(identity), 0);
    } else if ([name isEqualToString:@"remoteAudio"]) {
        SEL s = sel_registerName("rtcEngine:didAudioMuted:byUid:");
        if ([delegate respondsToSelector:s]) ((void (*)(id, SEL, id, BOOL, NSUInteger))objc_msgSend)(delegate, s, engine, [info[@"muted"] boolValue], AAUidForIdentity(identity));
    } else if ([name isEqualToString:@"connection"]) {
        if ([info[@"state"] containsString:@"reconnecting"]) {
            SEL s = sel_registerName("rtcEngineConnectionDidInterrupted:");
            if ([delegate respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(delegate, s, engine);
        }
    } else if ([name isEqualToString:@"disconnected"]) {
        if (AACallJoined) {
            SEL s = sel_registerName("rtcEngineConnectionDidLost:");
            if ([delegate respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(delegate, s, engine);
        }
    } else if ([name isEqualToString:@"error"]) {
        SEL s = sel_registerName("rtcEngine:didOccurError:");
        if ([delegate respondsToSelector:s]) ((void (*)(id, SEL, id, NSInteger))objc_msgSend)(delegate, s, engine, 17); // join rejected
    }
}

static id AALoadBridge(void) {
    if (AABridge) return AABridge;
    if (!dlopen(AABridgePath().UTF8String, RTLD_NOW)) {
        NSLog(@"[aa-xp] LiveKit bridge failed to load: %s", dlerror());
        return nil;
    }
    Class bridgeClass = objc_getClass("AALiveKitBridge");
    id bridge = [bridgeClass respondsToSelector:@selector(shared)] ? ((id (*)(id, SEL))objc_msgSend)(bridgeClass, @selector(shared)) : nil;
    if (!bridge) return nil;
    ((void (*)(id, SEL, id))objc_msgSend)(bridge, sel_registerName("setOnLog:"), ^(NSString *line) {
        NSLog(@"[aa-xp] %@", line);
    });
    ((void (*)(id, SEL, id))objc_msgSend)(bridge, sel_registerName("setOnEvent:"), ^(NSString *name, NSDictionary *info) {
        AAHandleBridgeEvent(name, info);
    });
    AABridge = bridge;
    return bridge;
}

static BOOL AAJoinWithLiveKit(id engine, NSString *token, NSString *channel, NSUInteger uid, id joinSuccessBlock) {
    if (!AAIsLiveKitToken(token)) return NO;
    id bridge = AALoadBridge();
    if (!bridge) return NO;

    AACallActive = YES;
    AACallJoined = NO;
    AACallEngine = engine;
    AACallChannel = [channel copy];
    AACallUid = uid;
    AAJoinBlock = [joinSuccessBlock copy];
    ((void (*)(id, SEL, id, id))objc_msgSend)(bridge, sel_registerName("connectWithUrl:token:"), AALiveKitDefaultURL, token);
    return YES;
}

%group LiveKitVoice

%hook AgoraRtcEngineKit

- (int)joinChannelByToken:(NSString *)token channelId:(NSString *)channelId info:(NSString *)info uid:(NSUInteger)uid options:(id)options joinSuccess:(id)joinSuccessBlock {
    if (AAJoinWithLiveKit(self, token, channelId, uid, joinSuccessBlock)) return 0;
    return %orig(token, channelId, info, uid, options, joinSuccessBlock);
}

- (int)joinChannelByToken:(NSString *)token channelId:(NSString *)channelId info:(NSString *)info uid:(NSUInteger)uid joinSuccess:(id)joinSuccessBlock {
    if (AAJoinWithLiveKit(self, token, channelId, uid, joinSuccessBlock)) return 0;
    return %orig(token, channelId, info, uid, joinSuccessBlock);
}

- (int)leaveChannel:(void (^)(id stats))leaveChannelBlock {
    if (!AACallActive) return %orig(leaveChannelBlock);

    AACallActive = NO;
    AACallJoined = NO;
    AAJoinBlock = nil;
    AAStopVolumeTimer();
    if (AABridge) ((void (*)(id, SEL))objc_msgSend)(AABridge, @selector(disconnect));
    if (leaveChannelBlock) {
        id stats = [objc_getClass("AgoraChannelStats") new];
        dispatch_async(dispatch_get_main_queue(), ^{
            leaveChannelBlock(stats);
        });
    }
    return 0;
}

- (int)muteLocalAudioStream:(BOOL)mute {
    AAMicMuted = mute;
    if (!AACallActive) return %orig(mute);
    AAApplyMicrophone();
    return 0;
}

- (int)enableLocalAudio:(BOOL)enabled {
    AAMicDisabled = !enabled;
    if (!AACallActive) return %orig(enabled);
    AAApplyMicrophone();
    return 0;
}

- (int)setClientRole:(NSInteger)role {
    AAAudience = (role == 2); // AgoraClientRoleAudience
    if (!AACallActive) return %orig(role);
    AAApplyMicrophone();
    return 0;
}

- (int)renewToken:(NSString *)token {
    // LiveKit only needs the token to connect
    if (AACallActive) return 0;
    return %orig(token);
}

- (int)enableAudioVolumeIndication:(NSInteger)interval smooth:(NSInteger)smooth report_vad:(BOOL)reportVad {
    if (interval > 0) AAVolumeIntervalMs = interval;
    if (AACallActive && AACallJoined) AAStartVolumeTimer();
    return %orig(interval, smooth, reportVad);
}

%end

// ask the websocket server for LiveKit credentials, like the Android client
%hook SRWebSocket

- (id)initWithURLRequest:(NSURLRequest *)request {
    if ([request isKindOfClass:[NSURLRequest class]]) {
        NSMutableURLRequest *withHeader = [request mutableCopy];
        [withHeader setValue:@"livekit/1" forHTTPHeaderField:@"X-Kioraa-RTC"];
        request = withHeader;
    }
    return %orig(request);
}

%end

%end

%ctor {
    if (![[NSFileManager defaultManager] fileExistsAtPath:AABridgePath()]) return;
    if (!objc_getClass("AgoraRtcEngineKit") || !objc_getClass("SRWebSocket")) return;
    %init(LiveKitVoice);
}
