#import <UIKit/UIKit.h>
#import <objc/runtime.h>

extern NSString *fixtureUsername;
extern NSString *RebornLookup(NSString *key);
extern NSString *RebornTitle(id item);
extern NSString *RebornSubtitle(UIMenuElement *item);
extern NSString *RebornPrompt(UINavigationItem *item);
extern NSString *RebornMessage(UIAlertController *item);
extern UIAlertController *RebornPoll(NSArray<NSString *> *answers);
extern NSString *RebornSegment(UISegmentedControl *control, NSUInteger index);

@interface CustomAPIViewController : UIViewController @end
@implementation CustomAPIViewController @end
@interface ApolloSettingsTableViewController : UITableViewController @end
@implementation ApolloSettingsTableViewController @end
@interface ApolloSettingsFormViewController : ApolloSettingsTableViewController @end
@implementation ApolloSettingsFormViewController @end
@interface ApolloUserProfilesSettingsViewController : ApolloSettingsFormViewController @end
@implementation ApolloUserProfilesSettingsViewController @end
@interface TagFiltersViewController : ApolloSettingsFormViewController @end
@implementation TagFiltersViewController @end
@interface ApolloAutomaticBackupViewController : ApolloSettingsFormViewController @end
@implementation ApolloAutomaticBackupViewController @end

static void Check(NSString *value, NSString *expected, int line) {
    if (value != expected && ![value isEqualToString:expected]) {
        fprintf(stderr, "Runtime.m:%d: expected %s, received %s\n", line, expected.UTF8String, value.UTF8String);
        exit(1);
    }
}
#define EXPECT(actual, expected) Check((actual), (expected), __LINE__)

static NSString *Dynamic(NSString *key) {
    NSString *value = [NSString stringWithUTF8String:key.UTF8String];
    if (object_getClass(value) == object_getClass(@"literal")) exit(1);
    return value;
}

static UIViewController *Native(const char *name) {
    Class native = objc_allocateClassPair(UIViewController.class, name, 0);
    if (!native) exit(1);
    objc_registerClassPair(native);
    return [native new];
}

static void AboutRouting(void) {
    UIViewController *about = Native("_TtC6Apollo27SettingsAboutViewController");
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
        EXPECT(RebornLookup(Dynamic(key)), row.string);
        EXPECT([NSBundle.mainBundle localizedStringForKey:[key mutableCopy] value:key table:nil], rows[key]);
    }
    puts("PASS B2 Saved / Comments / Friends: Reborn profile matches English; main caller localized");
}

static void NativeChrome(void) {
    NSArray *titles = @[@"Posts", @"Inbox", @"Account", @"Search", @"Settings"];
    NSArray *expected = @[@"게시물", @"받은 편지함", @"계정", @"검색", @"설정"];
    NSMutableArray<UITabBarItem *> *items = [NSMutableArray array];
    for (NSString *title in titles) {
        UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:Dynamic(title) image:nil selectedImage:nil];
        [items addObject:item];
    }
    UITabBar *bar = [UITabBar new];
    [bar setItems:items animated:NO];
    for (NSUInteger i = 0; i < titles.count; i++) {
        EXPECT(items[i].title, expected[i]);
        EXPECT(RebornTitle(items[i]), titles[i]);
    }
    items[4].title = [@"Settings" mutableCopy];
    EXPECT(items[4].title, @"설정");
    EXPECT(RebornTitle(items[4]), @"Settings");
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
    EXPECT(RebornSegment(sort, 1), @"Top");
    UISegmentedControl *other = [[UISegmentedControl alloc] initWithItems:@[Dynamic(@"Posts"), Dynamic(@"Share")]];
    EXPECT([other titleForSegmentAtIndex:0], @"Posts");
    EXPECT([other titleForSegmentAtIndex:1], @"Share");
    printf("PASS B3 %s tabs, profile and sort segments, Reborn titles, username/nav collisions\n",
           object_getClassName(Dynamic(@"Posts")));
}

static void PollAnswers(void) {
    UIAlertController *poll = RebornPoll(@[Dynamic(@"Yes"), Dynamic(@"No"), [@"Share" mutableCopy],
                                          Dynamic(@"Small"), @"Cancel", @"Other answer"]);
    EXPECT(poll.title, @"투표하기");
    EXPECT(poll.actions[0].title, @"Yes");
    EXPECT(poll.actions[1].title, @"No");
    EXPECT(poll.actions[2].title, @"Share");
    EXPECT(poll.actions[3].title, @"Small");
    EXPECT(poll.actions[4].title, @"Cancel");
    EXPECT(poll.actions[5].title, @"Other answer");
    EXPECT(poll.actions[6].title, @"취소");
    puts("PASS B1 poll answers verbatim; Vote in Poll and Cancel localized");
}

static UIAction *MenuRow(NSString *title) {
    return [UIAction actionWithTitle:Dynamic(title) image:nil identifier:nil handler:^(__unused UIAction *a) {}];
}

static void SavedCategories(void) {
    UIMenu *picker = [UIMenu menuWithTitle:Dynamic(@"Show saved items for category…")
        children:@[MenuRow(@"All"), MenuRow(@"Home"), MenuRow(@"Settings"), MenuRow(@"Favorites")]];
    EXPECT(picker.title, @"카테고리별 저장 항목 보기…");
    EXPECT(picker.children[0].title, @"전체");
    EXPECT(picker.children[1].title, @"Home");
    EXPECT(picker.children[2].title, @"Settings");
    EXPECT(picker.children[3].title, @"Favorites");
    UIMenu *toast = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:0
        children:@[MenuRow(@"Home"), MenuRow(@"Settings"), MenuRow(@"Share"), MenuRow(@"Add Saved Category")]];
    EXPECT(toast.children[0].title, @"Home");
    EXPECT(toast.children[1].title, @"Settings");
    EXPECT(toast.children[2].title, @"Share");
    EXPECT(toast.children[3].title, @"저장 카테고리 추가");
    UIMenu *commands = [UIMenu menuWithTitle:@"" children:@[MenuRow(@"Save"), MenuRow(@"Unsave"), MenuRow(@"Share")]];
    EXPECT(commands.children[0].title, @"저장");
    EXPECT(commands.children[1].title, @"저장 취소");
    EXPECT(commands.children[2].title, @"공유");
    puts("PASS B2 Saved category picker and Set Category names verbatim; fixed actions localized");
}

static void Chrome(void) {
    UITabBarItem *tab = [[UITabBarItem alloc] initWithTitle:@"Home" image:nil tag:0];
    EXPECT(tab.title, @"홈");
    UINavigationItem *nav = [[UINavigationItem alloc] initWithTitle:Dynamic(@"Settings")];
    EXPECT(nav.title, @"Settings");
    UIViewController *inbox = Native("_TtC6Apollo19InboxViewController");
    inbox.navigationItem.title = Dynamic(@"Inbox");
    EXPECT(inbox.navigationItem.title, @"받은 편지함");
    inbox.navigationItem.title = Dynamic(@"Home");
    EXPECT(inbox.navigationItem.title, @"Home");
    UIBarButtonItem *button = [[UIBarButtonItem alloc] initWithTitle:Dynamic(@"Done") style:UIBarButtonItemStylePlain
                                                            target:nil action:nil];
    EXPECT(button.title, @"완료");
    EXPECT(RebornTitle(button), @"Done");
    button.title = [@"Save" mutableCopy];
    EXPECT(button.title, @"저장");
    EXPECT(RebornTitle(button), @"Save");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:Dynamic(@"Warning")
        message:[@"Are you sure?" mutableCopy] preferredStyle:UIAlertControllerStyleActionSheet];
    EXPECT(alert.title, @"경고");
    EXPECT(alert.message, @"계속하시겠습니까?");
    EXPECT(RebornTitle(alert), @"Warning");
    EXPECT(RebornMessage(alert), @"Are you sure?");
    alert.title = [@"Settings" mutableCopy];
    alert.message = Dynamic(@"Warning");
    EXPECT(alert.title, @"설정");
    EXPECT(alert.message, @"경고");
    EXPECT(RebornTitle(alert), @"Settings");
    EXPECT(RebornMessage(alert), @"Warning");
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:Dynamic(@"Cancel") style:UIAlertActionStyleCancel handler:nil];
    EXPECT(cancel.title, @"취소");
    EXPECT(RebornTitle(cancel), @"Cancel");
    UIAction *action = [UIAction actionWithTitle:Dynamic(@"Share") image:nil identifier:nil handler:^(__unused UIAction *a) {}];
    action.subtitle = [@"Copy Link" mutableCopy];
    EXPECT(action.title, @"공유");
    EXPECT(action.subtitle, @"링크 복사");
    EXPECT(RebornTitle(action), @"Share");
    EXPECT(RebornSubtitle(action), @"Copy Link");
    action.title = [@"Translate" mutableCopy];
    EXPECT(action.title, @"번역");
    EXPECT(RebornTitle(action), @"Translate");
    UIMenu *menu = [UIMenu menuWithTitle:Dynamic(@"Sort") children:@[action]];
    menu.subtitle = Dynamic(@"New");
    EXPECT(menu.title, @"정렬");
    EXPECT(menu.subtitle, @"최신");
    EXPECT(RebornTitle(menu), @"Sort");
    EXPECT(RebornSubtitle(menu), @"New");
    EXPECT(RebornTitle(menu.children.firstObject), @"Translate");
    UIMenu *full = [UIMenu menuWithTitle:[@"Share" mutableCopy] image:nil identifier:nil options:0 children:@[]];
    EXPECT(full.title, @"공유");
    EXPECT(RebornTitle(full), @"Share");
    UIAction *info = [UIAction actionWithTitle:Dynamic(@"Show Post Info") image:nil identifier:nil
        handler:^(__unused UIAction *a) {}];
    UIMenu *gallery = [UIMenu menuWithTitle:Dynamic(@"Share") children:@[info]];
    EXPECT(gallery.title, @"Share");
    UIAlertController *session = [UIAlertController alertControllerWithTitle:Dynamic(@"Settings")
        message:@"Signed in without an API key (web session)." preferredStyle:UIAlertControllerStyleActionSheet];
    EXPECT(session.title, @"Settings");
    UISegmentedControl *segments = [[UISegmentedControl alloc] initWithItems:@[@"New", @"Hot"]];
    EXPECT([segments titleForSegmentAtIndex:0], @"최신");
    [segments setTitle:@"Top" forSegmentAtIndex:1];
    EXPECT([segments titleForSegmentAtIndex:1], @"추천순");
    [segments insertSegmentWithTitle:@"Best" atIndex:2 animated:NO];
    EXPECT([segments titleForSegmentAtIndex:2], @"베스트");
    nav.title = [NSString stringWithFormat:@"%@%@", @"Ho", @"me"];
    EXPECT(nav.title, @"Home");
    action.title = @"공유";
    EXPECT(RebornTitle(action), @"공유");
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

static void SettingsScreen(UIViewController *vc) {
    vc.navigationItem.title = Dynamic(@"General");
    vc.navigationItem.prompt = [@"Search" mutableCopy];
    EXPECT(vc.navigationItem.title, @"일반");
    EXPECT(vc.navigationItem.prompt, @"검색");
    EXPECT(RebornTitle(vc.navigationItem), @"General");
    EXPECT(RebornPrompt(vc.navigationItem), @"Search");
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [vc.view addSubview:cell];
    cell.textLabel.text = Dynamic(@"Interface");
    cell.detailTextLabel.text = [@"Default" mutableCopy];
    UITableViewCell *modern = [UITableViewCell new];
    [vc.view addSubview:modern];
    UIListContentConfiguration *list = [UIListContentConfiguration subtitleCellConfiguration];
    list.text = Dynamic(@"Theme");
    list.secondaryText = [@"Medium" mutableCopy];
    modern.contentConfiguration = list;
    UITableViewHeaderFooterView *header = [[UITableViewHeaderFooterView alloc] initWithReuseIdentifier:nil];
    [vc.view addSubview:header];
    UILabel *heading = AddLabel(header.contentView, [@"Translation" mutableCopy]);
    UITableViewHeaderFooterView *footer = [[UITableViewHeaderFooterView alloc] initWithReuseIdentifier:nil];
    [vc.view addSubview:footer];
    UIListContentConfiguration *footerConfig = footer.defaultContentConfiguration;
    footerConfig.text = Dynamic(@"General");
    footer.contentConfiguration = footerConfig;
    UITextField *field = [UITextField new];
    field.text = Dynamic(@"Settings");
    [vc.view addSubview:field];
    UIButton *button = [UIButton new];
    [button setTitle:Dynamic(@"Save") forState:UIControlStateNormal];
    [vc.view addSubview:button];
    [vc viewDidLayoutSubviews];
    EXPECT(cell.textLabel.text, @"인터페이스");
    EXPECT(cell.detailTextLabel.text, @"기본값");
    EXPECT(heading.text, @"번역");
    EXPECT([(UIListContentConfiguration *)modern.contentConfiguration text], @"테마");
    EXPECT([(UIListContentConfiguration *)modern.contentConfiguration secondaryText], @"중간");
    EXPECT([(UIListContentConfiguration *)footer.contentConfiguration text], @"일반");
    EXPECT(field.text, @"Settings");
    EXPECT([button titleForState:UIControlStateNormal], @"저장");
}

static void Settings(void) {
    SettingsScreen([CustomAPIViewController new]);
    SettingsScreen([ApolloUserProfilesSettingsViewController new]);
    SettingsScreen(Native("_TtC6Apollo27SettingsThemeViewController"));
    SettingsScreen(Native("_TtC6Apollo25OptionsListViewController"));
    ApolloAutomaticBackupViewController *backup = [ApolloAutomaticBackupViewController new];
    UILabel *days = AddLabel(backup.view, [NSString stringWithFormat:@"Every %ld Days", 42L]);
    UILabel *other = AddLabel(backup.view, @"Every 42 Days in June");
    [backup viewDidLayoutSubviews];
    EXPECT(days.text, @"42일마다");
    EXPECT(other.text, @"Every 42 Days in June");
    UIViewController *general = Native("Apollo.SettingsGeneralViewController");
    UITableViewCell *row = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [general.view addSubview:row];
    row.textLabel.text = Dynamic(@"Default Reddit to Load");
    row.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", @"Ho", @"me"];
    [general viewDidLayoutSubviews];
    EXPECT(row.textLabel.text, @"기본 시작 화면");
    EXPECT(row.detailTextLabel.text, @"Home");
    row.textLabel.text = Dynamic(@"Default Sort");
    row.detailTextLabel.text = Dynamic(@"New");
    [general viewDidLayoutSubviews];
    EXPECT(row.textLabel.text, @"기본 정렬");
    EXPECT(row.detailTextLabel.text, @"최신");
}

static void Content(UIViewController *feed) {
    UITableViewCell *post = [UITableViewCell new];
    [feed.view addSubview:post];
    for (NSString *key in @[@"Home", @"Settings", @"New", @"Share", @"Every 7 Days", Dynamic(@"Posts")]) {
        post.textLabel.text = key;
        feed.navigationItem.title = key;
        feed.navigationItem.prompt = key;
        UILabel *comment = AddLabel(post.contentView, key);
        [feed viewDidLayoutSubviews];
        [post setNeedsLayout];
        [post layoutIfNeeded];
        EXPECT(post.textLabel.text, key);
        EXPECT(comment.text, key);
        EXPECT(feed.navigationItem.title, key);
        EXPECT(feed.navigationItem.prompt, key);
    }
}

int main(void) {
    @autoreleasepool {
        Chrome();
        PollAnswers();
        SavedCategories();
        AboutRouting();
        ProfileLookups();
        NativeChrome();
        Settings();
        Content(Native("Apollo.PostsViewController"));
        Content(Native("Apollo.UserViewController"));
        Content(Native("_TtC6Apollo29SettingsFiltersViewController"));
        Content([TagFiltersViewController new]);
        dispatch_apply(1000, dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^(size_t i) {
            @autoreleasepool {
                NSString *key = i % 2 ? [@"Device Default (%@)" mutableCopy] : Dynamic(@"Settings");
                EXPECT([NSBundle.mainBundle localizedStringForKey:key value:nil table:nil],
                       i % 2 ? @"기기 기본값 (%@)" : @"설정");
            }
        });
        puts("PASS UIKit chrome, Settings, content isolation, patterns, 1000 concurrent bundle lookups");
    }
}
