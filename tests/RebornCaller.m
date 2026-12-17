#import <UIKit/UIKit.h>

NSString *fixtureUsername;

NSString *ApolloActiveAccountUsername(void) {
    return fixtureUsername;
}

NSString *RebornLookup(NSString *key) {
    return [NSBundle.mainBundle localizedStringForKey:key value:key table:nil];
}

NSString *RebornTab(UITabBarItem *item) {
    return item.title;
}

NSString *RebornSegment(UISegmentedControl *control, NSUInteger index) {
    return [control titleForSegmentAtIndex:index];
}
