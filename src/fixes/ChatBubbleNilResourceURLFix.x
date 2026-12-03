#import <Foundation/Foundation.h>

static NSString * const aaMissingPackageURL = @"file:///dev/null/aa-xp-missing-package.zip";


@interface NDCChatMessageBubbleInfo : NSObject
@property (nonatomic, copy, nullable) NSString *resourceURL;
@end

@interface DTKPackageLoader : NSObject
- (id)loadWithURL:(NSURL *)url
       immediately:(BOOL)immediately
          progress:(id)progress
        completion:(id)completion;
@end


%hook NDCChatMessageBubbleInfo

- (NSString *)resourceURL {
    NSString *url = %orig;

    if (!url || url.length == 0) {
        return aaMissingPackageURL;
    }

    return url;
}

%end


%hook DTKPackageLoader

- (id)loadWithURL:(NSURL *)url
       immediately:(BOOL)immediately
          progress:(id)progress
        completion:(id)completion {
    if (!url) {
        url = [NSURL URLWithString:aaMissingPackageURL];
    }

    return %orig(url, immediately, progress, completion);
}

%end
