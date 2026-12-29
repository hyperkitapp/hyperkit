#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs `block`, and says what it raised instead of ending the app: an
/// Objective-C exception (AVFAudio raises them for a microphone it cannot
/// open as asked) goes straight through Swift, where nothing can catch it.
/// Nil when nothing was raised.
NSError *_Nullable HyperkitRaised(void (NS_NOESCAPE ^block)(void));

NS_ASSUME_NONNULL_END
