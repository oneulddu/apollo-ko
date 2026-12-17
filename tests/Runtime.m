#import <UIKit/UIKit.h>
#import <objc/runtime.h>

extern NSString *fixtureUsername;
extern NSString *RebornLookup(NSString *key);
extern NSString *RebornTab(UITabBarItem *item);
extern NSString *RebornSegment(UISegmentedControl *control, NSUInteger index);

@interface CustomAPIViewController : UIViewController @end
@implementation CustomAPIViewController @end
@interface ApolloAutomaticBackupViewController : UIViewController @end
@implementation ApolloAutomaticBackupViewController @end

static void Check(NSString *value, NSString *expected, int line) {
    if (value != expected && ![value isEqualToString:expected]) {
        fprintf(stderr, "Runtime.m:%d: expected %s, received %s\n", line, expected.UTF8String, value.UTF8String);
        abort();
    }
}
#define EXPECT(actual, expected) Check((actual), (expected), __LINE__)

static NSString *Dynamic(NSString *key) {
    NSString *value = [NSString stringWithUTF8String:key.UTF8String];
    if (object_getClass(value) == object_getClass(@"literal")) abort();
    return value;
}

static void AboutRouting(void) {
    Class native = objc_allocateClassPair(UIViewController.class, "Apollo.SettingsAboutViewController", 0);
    objc_registerClassPair(native);
    UIViewController *about = [native new];
    for (NSString *title in @[@"Feature Requests", @"Bug Reports", @"General"]) {
        UITableViewCell *cell = [UITableViewCell new];
        [about.view addSubview:cell];
        cell.textLabel.text = Dynamic(title);
        [about viewDidLayoutSubviews];
        [cell setNeedsLayout];
        [cell layoutIfNeeded];
        EXPECT(cell.textLabel.text, [title isEqualToString:@"General"] ? @"일반" : title);
    }
    puts("PASS B1 About routing after layout: Feature Requests / Bug Reports unchanged; General localized");
}

static void ProfileLookups(void) {
    NSDictionary *rows = @{@"Saved": @"저장됨", @"Comments": @"댓글", @"Friends": @"친구"};
    for (NSString *key in rows) {
        NSAttributedString *row = [[NSAttributedString alloc] initWithString:Dynamic(key)];
        EXPECT(RebornLookup(key), row.string);
        EXPECT([NSBundle.mainBundle localizedStringForKey:key value:key table:nil], rows[key]);
    }
    puts("PASS B2 Saved / Comments / Friends: Reborn profile matches English; main caller localized");
}

static void NativeChrome(void) {
    NSArray *titles = @[@"Posts", @"Inbox", @"Account", @"Search", @"Settings"];
    NSArray *expected = @[@"게시물", @"받은 편지함", @"계정", @"검색", @"설정"];
    NSMutableArray<UITabBarItem *> *items = [NSMutableArray array];
    for (NSString *title in titles) {
        UITabBarItem *item = [UITabBarItem new];
        item.title = Dynamic(title);
        [items addObject:item];
    }
    UITabBar *bar = [UITabBar new];
    [bar setItems:items animated:NO];
    for (NSUInteger i = 0; i < titles.count; i++) {
        EXPECT(items[i].title, expected[i]);
        EXPECT(RebornTab(items[i]), titles[i]);
    }
    UINavigationItem *nav = [UINavigationItem new];
    for (NSString *key in @[@"Home", @"Settings", @"Share", @"Posts", @"Account"]) {
        fixtureUsername = Dynamic(key);
        items[2].title = fixtureUsername;
        nav.title = fixtureUsername;
        EXPECT(items[2].title, key);
        EXPECT(nav.title, key);
    }
    fixtureUsername = nil;
    UISegmentedControl *profile = [UISegmentedControl new];
    [profile insertSegmentWithTitle:Dynamic(@"Friends") atIndex:0 animated:NO];
    [profile insertSegmentWithTitle:Dynamic(@"Posts") atIndex:1 animated:NO];
    [profile insertSegmentWithTitle:Dynamic(@"Comments") atIndex:2 animated:NO];
    EXPECT([profile titleForSegmentAtIndex:0], @"친구");
    EXPECT([profile titleForSegmentAtIndex:1], @"게시물");
    EXPECT([profile titleForSegmentAtIndex:2], @"댓글");
    EXPECT(RebornSegment(profile, 1), @"Posts");
    UISegmentedControl *sort = [[UISegmentedControl alloc] initWithItems:@[Dynamic(@"Hot"), Dynamic(@"New")]];
    EXPECT([sort titleForSegmentAtIndex:0], @"인기");
    EXPECT([sort titleForSegmentAtIndex:1], @"최신");
    [sort setTitle:Dynamic(@"Top") forSegmentAtIndex:1];
    EXPECT([sort titleForSegmentAtIndex:1], @"추천순");
    UISegmentedControl *other = [[UISegmentedControl alloc] initWithItems:@[Dynamic(@"Posts"), Dynamic(@"Share")]];
    EXPECT([other titleForSegmentAtIndex:0], @"Posts");
    EXPECT([other titleForSegmentAtIndex:1], @"Share");
    printf("PASS B3 %s tabs, profile and sort segments, Reborn titles, username/nav collisions\n",
           object_getClassName(Dynamic(@"Posts")));
}

static void Chrome(void) {
    UITabBarItem *tab = [[UITabBarItem alloc] initWithTitle:@"Home" image:nil tag:0];
    EXPECT(tab.title, @"홈");
    UINavigationItem *nav = [[UINavigationItem alloc] initWithTitle:@"Settings"];
    EXPECT(nav.title, @"설정");
    nav.prompt = @"Search";
    EXPECT(nav.prompt, @"검색");
    UIBarButtonItem *button = [[UIBarButtonItem alloc] initWithTitle:@"Done" style:UIBarButtonItemStylePlain
                                                            target:nil action:nil];
    EXPECT(button.title, @"완료");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Warning"
        message:@"Are you sure?" preferredStyle:UIAlertControllerStyleActionSheet];
    EXPECT(alert.title, @"경고");
    EXPECT(alert.message, @"계속하시겠습니까?");
    EXPECT([UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil].title, @"취소");
    UIAction *action = [UIAction actionWithTitle:@"Share" image:nil identifier:nil handler:^(__unused UIAction *a) {}];
    action.subtitle = @"Copy Link";
    EXPECT(action.title, @"공유");
    EXPECT(action.subtitle, @"링크 복사");
    UIMenu *menu = [UIMenu menuWithTitle:@"Sort" children:@[action]];
    menu.subtitle = @"New";
    EXPECT(menu.title, @"정렬");
    EXPECT(menu.subtitle, @"최신");
    UISegmentedControl *segments = [[UISegmentedControl alloc] initWithItems:@[@"New", @"Hot"]];
    EXPECT([segments titleForSegmentAtIndex:0], @"최신");
    [segments setTitle:@"Top" forSegmentAtIndex:1];
    EXPECT([segments titleForSegmentAtIndex:1], @"추천순");
    [segments insertSegmentWithTitle:@"Best" atIndex:2 animated:NO];
    EXPECT([segments titleForSegmentAtIndex:2], @"베스트");
    nav.title = [NSString stringWithFormat:@"%@%@", @"Ho", @"me"];
    EXPECT(nav.title, @"Home");
    action.title = [NSString stringWithFormat:@"%@%@", @"Sh", @"are"];
    EXPECT(action.title, @"Share");
    nav.prompt = nil;
    EXPECT(nav.prompt, nil);
    nav.title = @"";
    EXPECT(nav.title, @"");
    nav.title = @"설정";
    EXPECT(nav.title, @"설정");
}

static UILabel *AddLabel(UIView *view, NSString *text) {
    UILabel *label = [UILabel new];
    label.text = text;
    [view addSubview:label];
    return label;
}

static void Settings(void) {
    CustomAPIViewController *vc = [CustomAPIViewController new];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [vc.view addSubview:cell];
    cell.textLabel.text = @"Interface";
    cell.detailTextLabel.text = @"Default";
    UITableViewHeaderFooterView *header = [[UITableViewHeaderFooterView alloc] initWithReuseIdentifier:nil];
    [vc.view addSubview:header];
    UILabel *heading = AddLabel(header.contentView, @"Translation");
    UIButton *button = [UIButton new];
    [button setTitle:@"Save" forState:UIControlStateNormal];
    [vc.view addSubview:button];
    [vc viewDidLayoutSubviews];
    EXPECT(cell.textLabel.text, @"인터페이스");
    EXPECT(cell.detailTextLabel.text, @"기본값");
    EXPECT(heading.text, @"번역");
    EXPECT([button titleForState:UIControlStateNormal], @"저장");
    ApolloAutomaticBackupViewController *backup = [ApolloAutomaticBackupViewController new];
    UILabel *days = AddLabel(backup.view, [NSString stringWithFormat:@"Every %ld Days", 42L]);
    UILabel *other = AddLabel(backup.view, @"Every 42 Days in June");
    [backup viewDidLayoutSubviews];
    EXPECT(days.text, @"42일마다");
    EXPECT(other.text, @"Every 42 Days in June");
    Class native = objc_allocateClassPair(UIViewController.class, "Apollo.SettingsGeneralViewController", 0);
    objc_registerClassPair(native);
    UIViewController *general = [native new];
    UITableViewCell *row = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [general.view addSubview:row];
    row.textLabel.text = [NSString stringWithFormat:@"%@ %@", @"Default", @"Sort"];
    row.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", @"Ho", @"me"];
    [general viewDidLayoutSubviews];
    EXPECT(row.textLabel.text, @"기본 정렬");
    EXPECT(row.detailTextLabel.text, @"Home");
}

static void Content(void) {
    UIViewController *feed = [UIViewController new];
    UITableViewCell *post = [UITableViewCell new];
    [feed.view addSubview:post];
    for (NSString *key in @[@"Home", @"Settings", @"New", @"Share", @"Every 7 Days", Dynamic(@"Posts")]) {
        post.textLabel.text = key;
        UILabel *comment = AddLabel(post.contentView, key);
        [feed viewDidLayoutSubviews];
        [post setNeedsLayout];
        [post layoutIfNeeded];
        EXPECT(post.textLabel.text, key);
        EXPECT(comment.text, key);
    }
}

int main(void) {
    @autoreleasepool {
        Chrome();
        AboutRouting();
        ProfileLookups();
        NativeChrome();
        Settings();
        Content();
        dispatch_apply(1000, dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^(size_t i) {
            @autoreleasepool {
                NSString *key = i % 2 ? @"Device Default (%@)" : @"Settings";
                EXPECT([NSBundle.mainBundle localizedStringForKey:key value:nil table:nil],
                       i % 2 ? @"기기 기본값 (%@)" : @"설정");
            }
        });
        puts("PASS UIKit chrome, Settings, content isolation, patterns, 1000 concurrent bundle lookups");
    }
}
