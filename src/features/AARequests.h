#import <UIKit/UIKit.h>

@protocol AARequest <NSObject>
- (void)setNeedsVerifyResponseData:(BOOL)value;
- (void)setTimeoutInterval:(NSTimeInterval)value;
- (id)sendWithVerifiedCompletionHandler:(void (^)(id, id, id))handler;
@end

@protocol AABuilder <NSObject>
- (id<AARequest>)POST:(NSString *)path body:(NSDictionary *)body;
@end

@protocol AASession <NSObject>
- (NSString *)userID;
@end

@protocol AAContext <NSObject>
+ (id<AAContext>)rootWindowTopVCContext;
- (id<AASession>)session;
- (id<AABuilder>)globalRequestBuilder;
- (id<AABuilder>)requestBuilderWithCommunityID:(NSInteger)community;
- (id<AABuilder>)requestBuilder;
@end

void AAPost(id<AABuilder> builder, NSString *path, NSDictionary *body,
            void (^completion)(NSDictionary *response));
void AANotice(UIViewController *controller, NSString *message);
