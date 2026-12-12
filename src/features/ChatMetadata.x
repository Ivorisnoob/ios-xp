#import "AAChatMessage.h"
#import <objc/runtime.h>

static char AAEditedKey, AAScopeKey, AAViewOnceKey;

BOOL AAIsEdited(NDCChatMessage *message) {
  return [objc_getAssociatedObject(message, &AAEditedKey) boolValue];
}

NSNumber *AACommunityScope(NDCChatMessage *message) {
  return objc_getAssociatedObject(message, &AAScopeKey);
}

BOOL AAIsViewOnce(NDCChatMessage *message) {
  return objc_getAssociatedObject(message, &AAViewOnceKey) != nil;
}

// Both history and live updates populate messages through this method.
%hook NDCChatMessage
- (void)setValuesFromDict:(NSDictionary *)dict {
  %orig;
  if (![dict isKindOfClass:NSDictionary.class]) return;
  if (dict[@"isEdited"]) {
    objc_setAssociatedObject(self, &AAEditedKey, [dict[@"isEdited"] isEqual:@YES] ? @YES : nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  if ([dict[@"ndcId"] isKindOfClass:NSNumber.class]) {
    objc_setAssociatedObject(self, &AAScopeKey, dict[@"ndcId"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  NSDictionary *extensions = dict[@"extensions"];
  if ([extensions isKindOfClass:NSDictionary.class]) {
    objc_setAssociatedObject(self, &AAViewOnceKey, extensions[@"viewOnce"] ? @YES : nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
}
%end
