#import "HyperkitCatch.h"

NSError *_Nullable HyperkitRaised(void (NS_NOESCAPE ^block)(void)) {
    @try {
        block();
        return nil;
    } @catch (NSException *exception) {
        NSString *why = exception.reason ?: exception.name;
        return [NSError errorWithDomain:@"HyperkitRaised"
                                   code:1
                               userInfo:@{NSLocalizedDescriptionKey: why}];
    }
}
