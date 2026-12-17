#import <UIKit/UIKit.h>

NSString *fixtureUsername;

NSString *ApolloActiveAccountUsername(void) {
    return fixtureUsername;
}

NSString *RebornLookup(NSString *key) {
    return [NSBundle.mainBundle localizedStringForKey:key value:key table:nil];
}

NSString *RebornTitle(id item) { return [item title]; }
NSString *RebornSubtitle(UIMenuElement *item) { return item.subtitle; }
NSString *RebornPrompt(UINavigationItem *item) { return item.prompt; }
NSString *RebornMessage(UIAlertController *item) { return item.message; }

UIAlertController *RebornPoll(NSArray<NSString *> *answers) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Vote in Poll"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *answer in answers) {
        [sheet addAction:[UIAlertAction actionWithTitle:answer style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action) {}]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    return sheet;
}

NSString *RebornSegment(UISegmentedControl *control, NSUInteger index) {
    return [control titleForSegmentAtIndex:index];
}
