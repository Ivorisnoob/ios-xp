#import "AAChatUI.h"
#import <objc/runtime.h>

@protocol AAItem <NSObject>
- (NDCChatMessage *)message;
@end

@interface NDCChatMessageBubbleGenericTableCell : NDCChatMessageBaseTableCell
@end
@interface NDCChatMessageMediaBaseTableCell : NDCChatMessageBaseTableCell
@end
@interface NDCChatMessageBubbleMediaTableCell : NDCChatMessageMediaBaseTableCell
@end

@interface AAThreadUI : NSObject
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic,strong) NSCache *sentTiles;
@property(nonatomic,strong) NSMutableOrderedSet<NDCChatMessage *> *selection;
@property(nonatomic,strong) UIStackView *toolbar;
@property(nonatomic,strong) NSMutableSet *revealed;
@property(nonatomic) BOOL loading;
@property(nonatomic) NSUInteger revision;
@end
@implementation AAThreadUI
- (instancetype)init {
  if ((self = [super init])) _revealed = [NSMutableSet set];
  return self;
}
- (void)dealloc { [_timer invalidate]; }
@end

static char AAStateKey, AAReactionKey, AAGroupKey, AAControlsKey;
static AAThreadUI *AAState(AAChat *chat) {
  if (!chat) return nil;
  AAThreadUI *state = objc_getAssociatedObject(chat,&AAStateKey);
  if (!state) {
    state = [AAThreadUI new];
    objc_setAssociatedObject(chat,&AAStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  return state;
}

static BOOL AALive(NDCChatMessage *m) {
  return m.messageID.length && !m.isDeleted && !m.isHidden && m.type < 100;
}
NSArray *AACurrentReactions(NDCChatMessage *m) { return objc_getAssociatedObject(m,&AAReactionKey); }
static NSArray *AAGroup(NDCChatMessage *m) { return objc_getAssociatedObject(m,&AAGroupKey); }
static CGFloat AAHeight(id<AAItem> item,CGFloat original) {
  if (![item respondsToSelector:@selector(message)]) return original;
  NDCChatMessage *m = item.message;
  NSArray *album = AAGroup(m);
  if (album && !album.count) return 0.01;
  if (album.count) original = MAX(original,188);
  return original + (AACurrentReactions(m).count ? 29 : 0);
}

static void AAResize(AAChat *chat) {
  UITableView *table = chat.tableView;
  if (!table.window || table.hasUncommittedUpdates) return;
  [UIView performWithoutAnimation:^{ [table beginUpdates]; [table endUpdates]; }];
}

void AARefreshCells(AAChat *chat) {
  for (UITableViewCell *cell in chat.tableView.visibleCells) [cell setNeedsLayout];
}

void AASetReactions(AAChat *chat,NDCChatMessage *m,NSArray *entries) {
  if (!chat || ![chat.dataSource.threadID isEqual:m.threadID]) return;
  AAState(chat).revision++;
  BOOL resize = (AACurrentReactions(m).count > 0) != (entries.count > 0);
  objc_setAssociatedObject(m,&AAReactionKey,entries,OBJC_ASSOCIATION_COPY_NONATOMIC);
  if (resize) AAResize(chat);
  AARefreshCells(chat);
}

// The native message store can rebuild rows without custom extensions.
void AARememberTile(AAChat *chat, NSDictionary *message, NSDictionary *body) {
  NSString *mid = AAStr(message[@"messageId"]), *uid = AAStr(message[@"uid"]);
  NSString *thread = AAStr(message[@"threadId"]), *url = AAStr(message[@"mediaValue"]);
  NSDictionary *ext = AADict(body[@"extensions"]);
  if (!mid.length || !uid.length || !url.length || ![thread isEqual:chat.dataSource.threadID] ||
      !ext[@"altaminoAlbum"]) return;
  AAThreadUI *state = AAState(chat);
  if (!state.sentTiles) {
    state.sentTiles = [NSCache new];
    state.sentTiles.countLimit = 100;
  }
  NSMutableDictionary *tile = [@{@"album":ext[@"altaminoAlbum"],@"url":url} mutableCopy];
  if (ext[@"altaminoSpoiler"]) tile[@"spoiler"] = @YES;
  if ([body[@"mediaType"] isEqual:@123]) tile[@"video"] = @YES;
  [state.sentTiles setObject:tile forKey:@[thread,uid,mid]];
}

static NSDictionary *AATileInfo(AAChat *chat, NDCChatMessage *m) {
  NSDictionary *info = AAExtras(m);
  if ((info[@"album"] && AAStr(info[@"url"]).length) || !m.threadID || !m.userID || !m.messageID) return info;
  return [AAState(chat).sentTiles objectForKey:@[m.threadID,m.userID,m.messageID]] ?: info;
}

// Native chat rows can include separators and other messages between uploads.
static BOOL AAGroupRows(AAChat *chat) {
  NSArray *items = AAList(chat.dataSource.items);
  NSMutableDictionary *albums = [NSMutableDictionary dictionary];
  NSMutableArray *candidates = [NSMutableArray array];
  for (id<AAItem> item in items) {
    if (![item respondsToSelector:@selector(message)]) continue;
    NDCChatMessage *m = item.message;
    NSDictionary *meta = AATileInfo(chat,m)[@"album"];
    if (!meta && !AAGroup(m)) continue;
    [candidates addObject:m];
    if (!AALive(m) || !m.userID.length || !AAStr(meta[@"id"]).length) continue;
    NSArray *key = @[m.userID,meta[@"id"]];
    if (!albums[key]) albums[key] = [NSMutableArray array];
    [albums[key] addObject:m];
  }

  NSMapTable *groups = [NSMapTable strongToStrongObjectsMapTable];
  for (NSArray *members in albums.allValues) {
    NSUInteger count = members.count;
    if (count<2 || count>10) continue;
    NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
    NSMutableSet *ids = [NSMutableSet set];
    NSMutableArray *tiles = [NSMutableArray array];
    for (NDCChatMessage *part in members) {
      NSDictionary *info = AATileInfo(chat,part);
      NSDictionary *meta = info[@"album"];
      if (![meta[@"size"] isEqual:@(count)] || ![meta[@"index"] isKindOfClass:NSNumber.class] ||
          !AAStr(info[@"url"]).length || [ids containsObject:part.messageID]) break;
      NSUInteger position = [meta[@"index"] unsignedIntegerValue];
      if (position>=count || [seen containsIndex:position]) break;
      [seen addIndex:position];
      [ids addObject:part.messageID];
      NSMutableDictionary *tile = [info mutableCopy];
      tile[@"messageID"] = part.messageID;
      [tiles addObject:tile];
    }
    if (tiles.count!=count) continue;
    [tiles sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
      return [a[@"album"][@"index"] compare:b[@"album"][@"index"]];
    }];
    for (NDCChatMessage *part in members)
      [groups setObject:part == members.firstObject ? tiles : @[] forKey:part];
  }

  BOOL changed = NO;
  for (NDCChatMessage *m in candidates) {
    NSArray *group = [groups objectForKey:m];
    NSArray *old = AAGroup(m);
    if (old == group || [old isEqual:group]) continue;
    objc_setAssociatedObject(m,&AAGroupKey,group,OBJC_ASSOCIATION_COPY_NONATOMIC);
    changed = YES;
  }
  return changed;
}

void AARefreshAlbums(AAChat *chat) {
  if (AAGroupRows(chat)) { AAResize(chat); AARefreshCells(chat); }
}

static void AAPoll(AAChat *chat) {
  if (!chat.viewIfLoaded.window ||
      UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
      !AABuild(chat,nil) || chat.tableView.dragging || chat.tableView.decelerating) return;
  AAThreadUI *state = AAState(chat);
  AARefreshAlbums(chat);
  if (chat.presentedViewController || state.loading) return;
  NSMutableDictionary *messages = [NSMutableDictionary dictionary];
  for (AACell *cell in chat.tableView.visibleCells) {
    if (![cell isKindOfClass:%c(NDCChatMessageBaseTableCell)]) continue;
    NDCChatMessage *m = cell.message;
    if (AALive(m) && (!AAGroup(m) || AAGroup(m).count)) messages[m.messageID] = m;
    if (messages.count==100) break;
  }
  if (!messages.count) return;
  state.loading = YES;
  NSUInteger revision = state.revision;
  NSString *thread = chat.dataSource.threadID;
  NSDictionary *query = @{@"messageIds":[messages.allKeys componentsJoinedByString:@","]};
  id<AABuilder> builder = AABuild(chat,messages.allValues.firstObject);
  __weak AAChat *weakChat = chat;
  AARequestJSON([builder GET:AAPath(chat,@"reaction-summary") query:query],^(NSDictionary *result) {
    state.loading = NO;
    AAChat *owner = weakChat;
    if (!owner.viewIfLoaded.window || revision!=state.revision || ![owner.dataSource.threadID isEqual:thread]) return;
    NSDictionary *summary = AADict(result[@"reactionSummary"]);
    BOOL resize = NO, changed = NO;
    for (NSString *key in messages) {
      NDCChatMessage *m = messages[key];
      NSArray *entries = summary[key];
      if (![entries isKindOfClass:NSArray.class] || [AAList(AACurrentReactions(m)) isEqual:entries]) continue;
      if ((AACurrentReactions(m).count > 0) != (entries.count > 0)) resize = YES;
      objc_setAssociatedObject(m,&AAReactionKey,entries,OBJC_ASSOCIATION_COPY_NONATOMIC);
      changed = YES;
    }
    if (resize) AAResize(owner);
    if (changed) AARefreshCells(owner);
  });
}

static void AAEndSelection(AAChat *chat,BOOL copy) {
  AAThreadUI *state = AAState(chat);
  if (copy) {
    NSMutableArray *lines = [NSMutableArray array];
    for (NDCChatMessage *m in state.selection)
      if (AALive(m) && m.content.length && !AAIsViewOnce(m)) [lines addObject:m.content];
    if (lines.count) UIPasteboard.generalPasteboard.string = [lines componentsJoinedByString:@"\n"];
    else AANotice(chat,AAT(@"No text selected.",@"Текст не выбран."));
  }
  [state.toolbar removeFromSuperview];
  state.toolbar = nil; state.selection = nil;
  AARefreshCells(chat);
}

static NSUInteger AASelected(AAThreadUI *state,NDCChatMessage *m) {
  return [state.selection.array indexOfObjectPassingTest:^BOOL(NDCChatMessage *other,NSUInteger i,BOOL *stop) {
    return [other.messageID isEqual:m.messageID];
  }];
}

void AASelect(AAChat *chat,NDCChatMessage *m) {
  AAThreadUI *state = AAState(chat);
  if (!state.selection) {
    [chat.view endEditing:YES];
    state.selection = [NSMutableOrderedSet orderedSet];
    __weak AAChat *weakChat = chat;
    UIButton *cancel = [AAChatButton button:AALocalizedString(@"button.cancel") action:^{ AAEndSelection(weakChat,NO); }];
    UIButton *copy = [AAChatButton button:@"" action:^{ AAEndSelection(weakChat,YES); }];
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[cancel,copy]];
    bar.backgroundColor = UIColor.secondarySystemBackgroundColor;
    bar.distribution = UIStackViewDistributionFillEqually;
    bar.layer.cornerRadius = 16;
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [chat.view addSubview:bar];
    [NSLayoutConstraint activateConstraints:@[
      [bar.centerXAnchor constraintEqualToAnchor:chat.view.centerXAnchor],
      [bar.bottomAnchor constraintEqualToAnchor:chat.view.safeAreaLayoutGuide.bottomAnchor constant:-8],
      [bar.widthAnchor constraintEqualToConstant:286],[bar.heightAnchor constraintEqualToConstant:50]]];
    state.toolbar = bar;
  }
  NSUInteger index = AASelected(state,m);
  if (index!=NSNotFound) [state.selection removeObjectAtIndex:index];
  else if (state.selection.count<100) [state.selection addObject:m];
  else { AANotice(chat,AAT(@"Select up to 100 messages.",@"Выберите до 100 сообщений.")); return; }
  UIButton *copy = (UIButton *)state.toolbar.arrangedSubviews.lastObject;
  [copy setTitle:[NSString stringWithFormat:AAT(@"Copy (%lu)",@"Копировать (%lu)"),(unsigned long)state.selection.count] forState:UIControlStateNormal];
  AARefreshCells(chat);
}

@interface AARowDecoration : NSObject
@property(nonatomic,copy) NSArray *signature;
@property(nonatomic,strong) NSMutableArray<UIView *> *views;
@end
@implementation AARowDecoration
- (void)dealloc { for (UIView *view in _views) [view removeFromSuperview]; }
@end

static void AAAdd(AARowDecoration *row, UIView *parent,UIView *child,CGRect frame) {
  child.frame = frame;
  [parent addSubview:child];
  [row.views addObject:child];
}

static void AABlur(UIView *parent, NSString *key, AAChat *chat, AARowDecoration *row, CGRect frame) {
  if ([AAState(chat).revealed containsObject:key]) return;
  UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:
      [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark]];
  blur.layer.cornerRadius = 13;
  blur.clipsToBounds = YES;
  AAAdd(row,parent,blur,frame);
  __weak UIVisualEffectView *weakBlur = blur;
  __weak AAChat *weakChat = chat;
  UIButton *reveal = [AAChatButton button:AAT(@"Tap to reveal",@"Показать") action:^{
    [AAState(weakChat).revealed addObject:key];
    [UIView animateWithDuration:0.22 animations:^{ weakBlur.alpha = 0; }
        completion:^(BOOL finished) { [weakBlur removeFromSuperview]; }];
  }];
  reveal.titleLabel.adjustsFontSizeToFitWidth = YES;
  reveal.tintColor = UIColor.whiteColor;
  reveal.frame = blur.bounds;
  reveal.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [blur.contentView addSubview:reveal];
}

static void AAAlbum(AAChat *chat, NSArray *tiles, UIView *parent, CGRect frame, AARowDecoration *row) {
  UIView *grid = [UIView new];
  grid.backgroundColor = UIColor.secondarySystemBackgroundColor;
  grid.layer.cornerRadius = 14; grid.clipsToBounds = YES;
  AAAdd(row,parent,grid,frame);
  NSUInteger columns = tiles.count<=4 ? 2 : (tiles.count<=9 ? 3 : 4);
  NSUInteger rows = (tiles.count+columns-1)/columns;
  CGFloat height = CGRectGetHeight(frame)/rows;
  __weak AAChat *weakChat = chat;
  [tiles enumerateObjectsUsingBlock:^(NSDictionary *tile,NSUInteger index,BOOL *stop) {
    NSUInteger line = index/columns;
    CGFloat width = CGRectGetWidth(frame)/MIN(columns,tiles.count-line*columns);
    CGRect rect = CGRectInset(CGRectMake((index%columns)*width,line*height,width,height),1,1);
    BOOL video = [tile[@"video"] boolValue];
    AAChatButton *button = [AAChatButton button:video ? @"▶︎" : @"" action:^{
      AAShowMedia(weakChat,[NSURL URLWithString:tile[@"url"]],video);
    }];
    button.backgroundColor = UIColor.darkGrayColor;
    button.tintColor = UIColor.whiteColor;
    button.frame = rect; button.clipsToBounds = YES;
    button.accessibilityLabel = [NSString stringWithFormat:AAT(@"Item %lu",@"Файл %lu"),(unsigned long)index+1];
    [grid addSubview:button];
    if (!video) {
      UIImageView *photo = [[UIImageView alloc] initWithFrame:button.bounds];
      photo.contentMode = UIViewContentModeScaleAspectFill;
      [button insertSubview:photo atIndex:0];
      AAImage(photo,tile[@"url"]);
    }
    if (tile[@"spoiler"]) AABlur(grid,tile[@"messageID"],chat,row,rect);
  }];
}

static void AADecorate(AACell *cell) {
  AAChat *chat = AAParent(cell);
  NDCChatMessage *m = cell.message;
  AARowDecoration *old = objc_getAssociatedObject(cell,&AAControlsKey);
  if (!chat || !AALive(m) || ![m.threadID isEqual:chat.dataSource.threadID]) {
    if (old) cell.contentView.hidden = NO;
    if (old) objc_setAssociatedObject(cell,&AAControlsKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return;
  }
  AAThreadUI *state = AAState(chat);
  UIView *host = cell.contentView;
  UIView *bubble = [cell respondsToSelector:@selector(imageButton)] ? cell.imageButton :
      ([cell respondsToSelector:@selector(bubbleBox)] ? cell.bubbleBox : nil);
  CGRect rect = bubble ? [bubble convertRect:bubble.bounds toView:host] : host.bounds;
  NSDictionary *info = AAExtras(m);
  NSArray *album = AAGroup(m);
  NSArray *entries = AACurrentReactions(m);
  BOOL selecting = state.selection != nil;
  BOOL selected = selecting && AASelected(state,m)!=NSNotFound;
  BOOL collapsed = (album && !album.count);
  NSArray *signature = @[m,info,[NSValue valueWithCGRect:rect],[NSValue valueWithCGRect:host.bounds],
      album ?: @[],@(collapsed),@(AAOnceConsumed(m)),entries ?: @[],@(selecting),@(selected),@(state.revealed.count)];
  if (old.signature.firstObject == m && [old.signature isEqual:signature]) return;
  AARowDecoration *row = [AARowDecoration new];
  row.signature = signature;
  row.views = [NSMutableArray array];
  objc_setAssociatedObject(cell,&AAControlsKey,row,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  __weak AAChat *weakChat = chat;
  if (collapsed) {
    host.hidden = YES;
    return;
  }
  host.hidden = NO;
  if (CGRectIsEmpty(rect)) return;
  NSString *icon = AAStr(info[@"persona"][@"icon"]);
  UIView *avatar = cell.avatarButton;
  if ([icon hasPrefix:@"https://media.altamino.top/"] && avatar && !avatar.hidden) {
    UIImageView *portrait = [UIImageView new];
    portrait.contentMode = UIViewContentModeScaleAspectFill;
    portrait.clipsToBounds = YES; portrait.layer.cornerRadius = avatar.bounds.size.width/2;
    portrait.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    AAAdd(row,avatar,portrait,avatar.bounds);
    AAImage(portrait,icon);
  }
  if (album.count) {
    AAAlbum(chat,album,host,rect,row);
  } else if (AAIsViewOnce(m)) {
    UIButton *open = [AAChatButton button:@"" action:^{ AAOpenOnce(weakChat,m); }];
    open.accessibilityLabel = AAT(@"Tap to view once",@"Открыть один раз");
    if (AAOnceConsumed(m)) {
      [open setTitle:AAT(@"Opened",@"Открыто") forState:UIControlStateNormal];
      open.backgroundColor = UIColor.secondarySystemBackgroundColor;
      open.layer.cornerRadius = 12;
      open.accessibilityLabel = open.currentTitle;
    }
    AAAdd(row,host,open,rect);
  } else if (info[@"spoiler"]) {
    AABlur(host,m.messageID,chat,row,rect);
  } else if (info[@"raw"]) {
    UIButton *reveal = [AAChatButton button:@"" action:^{
      NSString *full = [AAOriginalText(m) stringByReplacingOccurrencesOfString:@"||" withString:@""];
      AANotice(weakChat,full);
    }];
    reveal.accessibilityLabel = AAT(@"Reveal spoiler",@"Показать спойлер");
    AAAdd(row,host,reveal,rect);
  }
  if (entries.count) {
    UIScrollView *strip = [UIScrollView new];
    strip.showsHorizontalScrollIndicator = NO;
    CGFloat width = MIN(host.bounds.size.width-20,entries.count*62);
    CGFloat x = MAX(8,MIN(rect.origin.x,host.bounds.size.width-width-8));
    AAAdd(row,host,strip,CGRectMake(x,MAX(0,host.bounds.size.height-29),width,29));
    CGFloat cursor = 0;
    for (NSDictionary *entry in entries) {
      if (![entry isKindOfClass:NSDictionary.class] || !AAStr(entry[@"key"]).length) continue;
      BOOL sticker = [entry[@"kind"] isEqual:@"sticker"];
      NSString *title = [NSString stringWithFormat:@"%@ %@",sticker ? @"    " : AAStr(entry[@"value"]),entry[@"count"]];
      UIButton *chip = [AAChatButton button:title action:^{ AAReactionDetails(weakChat,m,entry); }];
      chip.frame = CGRectMake(cursor,1,58,26);
      chip.backgroundColor = [entry[@"selected"] boolValue] ?
          [UIColor.systemIndigoColor colorWithAlphaComponent:0.28] : UIColor.tertiarySystemBackgroundColor;
      chip.tintColor = UIColor.labelColor; chip.layer.cornerRadius = 13;
      chip.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
      chip.titleLabel.adjustsFontSizeToFitWidth = YES;
      [strip addSubview:chip];
      if (sticker) {
        UIImageView *image = [[UIImageView alloc] initWithFrame:CGRectMake(4,2,22,22)];
        image.contentMode = UIViewContentModeScaleAspectFit;
        [chip addSubview:image]; AAImage(image,entry[@"icon"]);
      }
      cursor += 62;
    }
    strip.contentSize = CGSizeMake(cursor,26);
  }
  if (selecting) {
    UIButton *toggle = [AAChatButton button:selected ? @"  ✓  " : @"  ○  " action:^{ AASelect(weakChat,m); }];
    toggle.contentHorizontalAlignment = UIControlContentHorizontalAlignmentTrailing;
    toggle.titleLabel.font = [UIFont boldSystemFontOfSize:23];
    toggle.tintColor = UIColor.systemIndigoColor;
    toggle.backgroundColor = [UIColor.systemIndigoColor colorWithAlphaComponent:selected ? 0.26 : 0.04];
    AAAdd(row,host,toggle,host.bounds);
  }
}

%hook NDCChatMessageListViewController
- (void)viewDidAppear:(BOOL)animated {
  %orig;
  AAThreadUI *state = AAState(self);
  [state.timer invalidate];
  __weak AAChat *chat = self;
  state.timer = [NSTimer scheduledTimerWithTimeInterval:3 repeats:YES block:^(NSTimer *timer) {
    if (!chat) { [timer invalidate]; return; }
    AAPoll(chat);
  }];
  dispatch_async(dispatch_get_main_queue(), ^{ AAPoll(chat); });
}
- (void)viewDidDisappear:(BOOL)animated {
  %orig;
  AAThreadUI *state = AAState(self);
  [state.timer invalidate]; state.timer = nil;
  [state.revealed removeAllObjects];
  AARefreshCells(self);
  if (state.selection) AAEndSelection(self,NO);
}
%end

%hook NDCChatMessageBaseTableCell
- (void)didLongPressOnBubbleBox:(UILongPressGestureRecognizer *)press {
  AAChat *chat = AAParent(self);
  if (!chat || !AALive(self.message) || !AABuild(chat,self.message)) { %orig; return; }
  if (press.state == UIGestureRecognizerStateBegan) AAMessageMenu(chat,self);
}
- (void)prepareForReuse {
  if (objc_getAssociatedObject(self,&AAControlsKey)) {
    objc_setAssociatedObject(self,&AAControlsKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.contentView.hidden = NO;
  }
  %orig;
}
%end

%hook NDCChatMessageBubbleGenericTableCell
+ (CGFloat)tableView:(UITableView *)table rowHeightForObject:(id)item {
  CGFloat height = %orig;
  return AAHeight(item,height);
}
- (void)layoutSubviews {
  %orig;
  AADecorate(self);
}
%end

%hook NDCChatMessageMediaBaseTableCell
+ (CGFloat)tableView:(UITableView *)table rowHeightForObject:(id)item {
  CGFloat height = %orig;
  return AAHeight(item,height);
}
- (void)layoutSubviews {
  %orig;
  AADecorate(self);
}
%end

%hook NDCChatMessageBubbleMediaTableCell
- (void)layoutSubviews {
  %orig;
  AADecorate(self);
}
%end
