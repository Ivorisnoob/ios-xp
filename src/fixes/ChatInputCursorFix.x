#import <UIKit/UIKit.h>

//
// chat input: cursor jumps to the end / keyboard loses auto-capitalisation
//
// -[NDCChatMentionHelper shouldChangeTextInRange:replacementText:] compares the
// text view's typingAttributes with its own typingTextAttributes. Recent iOS
// versions normalise the typingAttributes dictionary (adding/changing keys), so
// the two almost never match. The helper then refuses the keystroke and inserts
// the character itself through setAttributedText:, which moves the cursor to
// the end and resets the keyboard's autocapitalisation/autocorrect context.
//
// Apply the wanted attributes, then let the helper compare against what iOS
// actually stored, so UIKit inserts the text natively with the same style.
//
@interface NDCChatMentionHelper : NSObject
- (UITextView *)textView;
- (NSDictionary *)typingTextAttributes;
- (void)setTypingTextAttributes:(NSDictionary *)attributes;
@end

%hook NDCChatMentionHelper

- (BOOL)shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
    if (text.length == 0 ||
        ![self respondsToSelector:@selector(textView)] ||
        ![self respondsToSelector:@selector(typingTextAttributes)]) {
        return %orig(range, text);
    }

    UITextView *textView = [self textView];
    NSDictionary *wanted = [self typingTextAttributes];
    if (![textView isKindOfClass:[UITextView class]] || ![wanted isKindOfClass:[NSDictionary class]]) {
        return %orig(range, text);
    }

    textView.typingAttributes = wanted;
    NSDictionary *stored = textView.typingAttributes;
    if ([stored isEqualToDictionary:wanted]) {
        return %orig(range, text);
    }

    [self setTypingTextAttributes:stored];
    BOOL result = %orig(range, text);
    [self setTypingTextAttributes:wanted];
    return result;
}

%end
