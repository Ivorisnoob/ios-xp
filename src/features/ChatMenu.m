#import "AAChatUI.h"

@interface AAFloatingActions : UIViewController <UIPopoverPresentationControllerDelegate>
@property(nonatomic,strong) UIStackView *stack;
@end

@implementation AAFloatingActions
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller {
  return UIModalPresentationNone;
}
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller traitCollection:(UITraitCollection *)traits {
  return UIModalPresentationNone;
}
- (void)loadView {
  self.stack = [UIStackView new];
  self.stack.axis = UILayoutConstraintAxisVertical;
  self.stack.distribution = UIStackViewDistributionFillEqually;
  self.stack.backgroundColor = UIColor.secondarySystemBackgroundColor;
  self.view = self.stack;
}
- (UIButton *)make:(NSString *)label action:(AAAction)action {
  __weak AAFloatingActions *weakSelf = self;
  AAChatButton *button = [AAChatButton button:label action:^{
    [weakSelf dismissViewControllerAnimated:YES completion:action];
  }];
  button.tintColor = UIColor.labelColor;
  return button;
}
- (void)row:(NSString *)title action:(AAAction)action {
  UIButton *button = [self make:[@"    " stringByAppendingString:title] action:action];
  button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
  [self.stack addArrangedSubview:button];
}
@end

void AAMessageMenu(AAChat *chat, AACell *cell) {
  NDCChatMessage *message = cell.message;
  if (chat.presentedViewController || !message.messageID.length) return;
  AAFloatingActions *menu = [AAFloatingActions new];
  menu.modalPresentationStyle = UIModalPresentationPopover;
  [menu loadViewIfNeeded];
  UIStackView *quick = [UIStackView new];
  quick.distribution = UIStackViewDistributionFillEqually;
  [menu.stack addArrangedSubview:quick];
  for (NSString *emoji in @[@"❤️",@"😂",@"🔥",@"😭",@"👍",@"＋"]) {
    UIButton *button = [menu make:emoji action:^{
      if ([emoji isEqual:@"＋"]) AAReactionPicker(chat,message);
      else AAToggleReaction(chat,message,@"emoji",emoji);
    }];
    button.titleLabel.font = [UIFont systemFontOfSize:23];
    [quick addArrangedSubview:button];
  }
  [menu row:AAT(@"Reply",@"Ответить") action:^{
    if (cell.message == message) [cell replyChatMessage:nil];
  }];
  if (message.content.length && !AAIsViewOnce(message)) {
    [menu row:AAT(@"Copy text",@"Скопировать текст") action:^{ UIPasteboard.generalPasteboard.string = message.content; }];
    if (!message.media && message.type == 0 && [chat.dataSource.context.session.userID isEqual:message.userID]) {
      [menu row:AALocalizedString(@"chat.edit") action:^{ AAEditMessage(chat,message); }];
    }
  }
  [menu row:AAT(@"Select",@"Выбрать") action:^{ AASelect(chat,message); }];
  [menu row:AAT(@"More…",@"Ещё…") action:^{ if (cell.message == message) [cell showMoreActionSheet:nil]; }];
  menu.preferredContentSize = CGSizeMake(276,46*menu.stack.arrangedSubviews.count);
  menu.popoverPresentationController.delegate = menu;
  menu.popoverPresentationController.sourceView = cell;
  menu.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(cell.bounds),CGRectGetMidY(cell.bounds),1,1);
  [chat presentViewController:menu animated:YES completion:nil];
}
