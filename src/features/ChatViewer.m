#import "AAChatUI.h"
#import <AVKit/AVKit.h>
#import <objc/runtime.h>

// A custom asset loader keeps one-view video bytes out of temporary files.
@interface AAViewer : UIViewController <AVAssetResourceLoaderDelegate>
@property(nonatomic,strong) NSData *bytes;
@property(nonatomic,strong) NSURL *remote;
@property(nonatomic,strong) AVPlayerViewController *playback;
@property(nonatomic) BOOL video, privateMedia;
@end

@implementation AAViewer
- (BOOL)resourceLoader:(AVAssetResourceLoader *)loader shouldWaitForLoadingOfRequestedResource:(AVAssetResourceLoadingRequest *)request {
  NSData *bytes = self.bytes;
  if (!bytes.length) return NO;
  request.contentInformationRequest.contentType = @"public.mpeg-4";
  request.contentInformationRequest.contentLength = bytes.length;
  request.contentInformationRequest.byteRangeAccessSupported = YES;
  AVAssetResourceLoadingDataRequest *range = request.dataRequest;
  if (range) {
    long long start = MAX(range.requestedOffset,range.currentOffset);
    if (start < 0 || start >= (long long)bytes.length) return NO;
    NSUInteger end = range.requestsAllDataToEndOfResource ? bytes.length :
        MIN(bytes.length,(NSUInteger)(range.requestedOffset+range.requestedLength));
    if (end < (NSUInteger)start) return NO;
    [range respondWithData:[bytes subdataWithRange:NSMakeRange((NSUInteger)start,end-(NSUInteger)start)]];
  }
  [request finishLoading];
  return YES;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.blackColor;
  if (self.privateMedia) {
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(hideMedia)
        name:UIApplicationWillResignActiveNotification object:nil];
  }
  UIView *content;
  if (self.video) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:self.remote ?: [NSURL URLWithString:@"aa-private://media/clip.mp4"] options:nil];
    if (self.bytes) [asset.resourceLoader setDelegate:self queue:dispatch_get_main_queue()];
    self.playback = [AVPlayerViewController new];
    self.playback.player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:asset]];
    if (self.privateMedia) {
      self.playback.allowsPictureInPicturePlayback = NO;
      self.playback.player.allowsExternalPlayback = NO;
    }
    [self addChildViewController:self.playback];
    content = self.playback.view;
  } else {
    UIImageView *image = [UIImageView new];
    image.contentMode = UIViewContentModeScaleAspectFit;
    if (self.bytes) image.image = [UIImage imageWithData:self.bytes];
    else AAImage(image,self.remote.absoluteString);
    content = image;
  }
  content.frame = self.view.bounds;
  content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [self.view addSubview:content];
  [self.playback didMoveToParentViewController:self];
  [self.playback.player play];
  __weak AAViewer *weakSelf = self;
  UIButton *close = [AAChatButton button:@"✕" action:^{ [weakSelf hideMedia]; }];
  close.accessibilityLabel = AAT(@"Close",@"Закрыть");
  close.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85];
  close.layer.cornerRadius = 22; close.tintColor = UIColor.whiteColor;
  close.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:close];
  [NSLayoutConstraint activateConstraints:@[
    [close.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:6],
    [close.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-12],
    [close.widthAnchor constraintEqualToConstant:44],[close.heightAnchor constraintEqualToConstant:44]]];
}
- (void)hideMedia {
  [self.playback.player pause];
  self.playback.player = nil;
  self.bytes = nil;
  if (self.privateMedia) self.view.hidden = YES;
  [self dismissViewControllerAnimated:!self.privateMedia completion:nil];
}
@end

void AAShowMedia(UIViewController *owner, NSURL *url, BOOL video) {
  if (![url.scheme.lowercaseString isEqual:@"https"]) return;
  AAViewer *viewer = [AAViewer new];
  viewer.remote = url; viewer.video = video;
  viewer.modalPresentationStyle = UIModalPresentationFullScreen;
  [owner presentViewController:viewer animated:YES completion:nil];
}

static char AAConsumedKey, AAOpeningKey;

BOOL AAOnceConsumed(NDCChatMessage *message) {
  return objc_getAssociatedObject(message,&AAConsumedKey) != nil;
}

static void AAConsumed(AAChat *chat,NDCChatMessage *message) {
  objc_setAssociatedObject(message,&AAConsumedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  AARefreshCells(chat);
}

void AAOpenOnce(AAChat *chat, NDCChatMessage *message) {
  NSString *identifier = AAExtras(message)[@"once"][@"id"];
  if (!identifier.length || chat.presentedViewController || objc_getAssociatedObject(message,&AAOpeningKey)) return;
  if (AAOnceConsumed(message)) return;
  objc_setAssociatedObject(message,&AAOpeningKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  id<AABuilder> builder = AABuild(chat,message);
  NSString *path = [@"chat/view-once/" stringByAppendingString:identifier];
  NSString *unavailable = AAT(@"Already opened or unavailable.",@"Уже открыто или недоступно.");
  AARequestJSON([builder GET:path query:nil],^(NSDictionary *state) {
    objc_setAssociatedObject(message,&AAOpeningKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!chat.viewIfLoaded.window || chat.presentedViewController) return;
    BOOL sender = [state[@"sender"] boolValue];
    if ([state[@"opened"] boolValue]) AAConsumed(chat,message);
    if (!state[@"viewOnceId"] || [state[@"opened"] boolValue] || [state[@"expired"] boolValue] ||
        (sender && ![state[@"canPreview"] boolValue])) { AANotice(chat,unavailable); return; }
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:
        sender ? AAT(@"Preview",@"Предпросмотр") : AAT(@"Open once?",@"Открыть один раз?")
        message:sender ? nil : AAT(@"Opening consumes your view, even if playback fails.",
            @"Просмотр будет использован, даже если воспроизведение не удастся.")
        preferredStyle:UIAlertControllerStyleAlert];
    AAChoice(confirm,AAT(@"Open",@"Открыть"),^{
      if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
      id<AARequest> req = sender ? [builder GET:[path stringByAppendingString:@"/preview"] query:nil] :
                                   [builder POST:[path stringByAppendingString:@"/open"] body:@{}];
      objc_setAssociatedObject(message,&AAOpeningKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      AARequestJSON(req,^(NSDictionary *result) {
        objc_setAssociatedObject(message,&AAOpeningKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!sender && [result[@"opened"] boolValue]) AAConsumed(chat,message);
        NSString *encoded = AAStr(result[@"media"]);
        if (!encoded.length || encoded.length>8388608 || ![result[@"viewOnceId"] isEqual:identifier]) {
          AANotice(chat,unavailable); return;
        }
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
            !chat.viewIfLoaded.window || chat.presentedViewController) return;
        AAViewer *viewer = [AAViewer new];
        viewer.bytes = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
        viewer.video = [result[@"video"] boolValue]; viewer.privateMedia = YES;
        if (!viewer.bytes.length || (!viewer.video && ![UIImage imageWithData:viewer.bytes])) {
          AANotice(chat,unavailable); return;
        }
        viewer.modalPresentationStyle = UIModalPresentationFullScreen;
        [chat presentViewController:viewer animated:YES completion:nil];
      });
    });
    AASheet(chat,confirm,nil);
  });
}
