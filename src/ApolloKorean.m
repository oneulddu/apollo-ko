#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static NSDictionary *dictionary;
static BOOL debugMissing;
static _Thread_local BOOL translating;

static NSDictionary *LoadDictionary(void) {
    NSString *name = @"ApolloKorean.bundle/ko.json";
    NSString *path = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:name];
    NSData *data = [NSData dataWithContentsOfFile:path];
    Dl_info image;
    if (!data && dladdr((const void *)&LoadDictionary, &image)) {
        NSString *dir = [NSString stringWithUTF8String:image.dli_fname].stringByDeletingLastPathComponent;
        data = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:name]];
    }
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    for (NSString *key in @[@"chrome", @"settings", @"reborn", @"durations"]) {
        NSDictionary *group = json[key];
        if (![group isKindOfClass:NSDictionary.class]) return nil;
        for (id value in group.allValues)
            if (![value isKindOfClass:NSString.class] || ![value length]) return nil;
    }
    return json;
}

static NSString *TranslatedDuration(NSString *text) {
    NSRange digits = [text rangeOfCharacterFromSet:
        [NSCharacterSet characterSetWithCharactersInString:@"0123456789"]];
    if (digits.location == NSNotFound) return nil;
    while (NSMaxRange(digits) < text.length) {
        unichar c = [text characterAtIndex:NSMaxRange(digits)];
        if (c < '0' || c > '9') break;
        digits.length++;
    }
    NSString *key = [text stringByReplacingCharactersInRange:digits withString:@"#"];
    return [dictionary[@"durations"][key] stringByReplacingOccurrencesOfString:@"#"
        withString:[text substringWithRange:digits]];
}

typedef NS_ENUM(NSUInteger, Context) { LiteralOnly, FixedTitle, BackupSetting };

static NSString *Translate(NSString *text, Context context) {
    if (translating || !text.length) return text;
    translating = YES;
    NSString *result = nil;
    @try {
        // Tagged strings and heap strings can be Reddit data even in a menu or navigation bar.
        BOOL literal = object_getClass(text) == object_getClass(@"ApolloKorean");
        if (literal || context == FixedTitle) {
            result = dictionary[@"chrome"][text] ?: dictionary[@"settings"][text] ?: dictionary[@"reborn"][text];
            if (!result && debugMissing && literal) NSLog(@"[ApolloKorean] missing: %@", text);
        }
        if (!result && context == BackupSetting) result = TranslatedDuration(text);
    } @finally {
        translating = NO;
    }
    return result ?: text;
}

static void Hook(Class cls, SEL selector, IMP replacement, IMP *previous) {
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return;
    *previous = method_getImplementation(method);
    if (!class_addMethod(cls, selector, replacement, method_getTypeEncoding(method)))
        method_setImplementation(method, replacement);
}

// Reborn identifies commands such as Translate and Share by their original titles.
static BOOL FromReborn(void *caller) {
    Dl_info image;
    if (!dladdr(caller, &image) || !image.dli_fname) return NO;
    const char *slash = strrchr(image.dli_fname, '/');
    return !strcmp(slash ? slash + 1 : image.dli_fname, "ApolloReborn.dylib");
}

#define TITLE_HOOK(Name) \
    static NSString *(*Name##Original)(id, SEL); \
    static NSString *Name(id item, SEL cmd) { \
        NSString *title = Name##Original(item, cmd); \
        return FromReborn(__builtin_return_address(0)) ? title : Translate(title, LiteralOnly); \
    }

static NSArray<NSString *> *tabRoles;
static NSString *(*activeUsername)(void);
static void (*OriginalItems)(UITabBar *, SEL, NSArray *, BOOL);
static void Items(UITabBar *bar, SEL cmd, NSArray *items, BOOL animated) {
    for (UITabBarItem *item in bar.items)
        objc_setAssociatedObject(item, &tabRoles, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (items.count == tabRoles.count) {
        for (NSUInteger i = 0; i < items.count; i++)
            objc_setAssociatedObject(items[i], &tabRoles, tabRoles[i], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    OriginalItems(bar, cmd, items, animated);
}

static NSString *(*TabOriginal)(UITabBarItem *, SEL);
static NSString *Tab(UITabBarItem *item, SEL cmd) {
    NSString *title = TabOriginal(item, cmd);
    if (FromReborn(__builtin_return_address(0))) return title;
    NSString *role = objc_getAssociatedObject(item, &tabRoles);
    if (!role) return Translate(title, LiteralOnly);
    if (![role isEqualToString:title]) return title;
    // Apollo uses the third slot for either the account name or its fallback label.
    if ([role isEqualToString:@"Account"] && (!activeUsername || [activeUsername() isEqualToString:title]))
        return title;
    return Translate(title, FixedTitle);
}

TITLE_HOOK(Navigation)
TITLE_HOOK(Prompt)
TITLE_HOOK(BarButton)
TITLE_HOOK(Alert)
TITLE_HOOK(Message)
TITLE_HOOK(AlertAction)
TITLE_HOOK(Action)
TITLE_HOOK(ActionSubtitle)
TITLE_HOOK(Menu)
TITLE_HOOK(MenuSubtitle)

static NSString *(*OriginalLocalized)(NSBundle *, SEL, NSString *, NSString *, NSString *);
static NSString *Localized(NSBundle *bundle, SEL cmd, NSString *key, NSString *value, NSString *table) {
    NSString *original = OriginalLocalized(bundle, cmd, key, value, table);
    if (bundle != NSBundle.mainBundle || ![original isEqualToString:key] ||
        FromReborn(__builtin_return_address(0))) return original;
    NSString *result = Translate(key, LiteralOnly);
    return result == key ? original : result;
}

static NSSet *sortTitles;
static NSString *(*OriginalSegmentTitle)(UISegmentedControl *, SEL, NSUInteger);
static void (*OriginalSegment)(UISegmentedControl *, SEL, NSString *, NSUInteger);

static NSString *SegmentTitle(UISegmentedControl *control, SEL cmd, NSUInteger index) {
    NSString *title = OriginalSegmentTitle(control, cmd, index);
    if (!title || !FromReborn(__builtin_return_address(0))) return title;
    NSDictionary *commands = objc_getAssociatedObject(control, &sortTitles);
    return commands[title] ?: title;
}

static void LocalizeSegments(UISegmentedControl *control) {
    NSMutableArray *titles = [NSMutableArray array];
    NSMutableDictionary *commands = objc_getAssociatedObject(control, &sortTitles);
    BOOL sort = control.numberOfSegments > 1;
    for (NSUInteger i = 0; i < control.numberOfSegments; i++) {
        NSString *title = [control titleForSegmentAtIndex:i];
        NSString *source = title ? commands[title] ?: title : @"";
        [titles addObject:source];
        if (![sortTitles containsObject:source]) sort = NO;
    }
    BOOL profile = [titles isEqualToArray:@[@"Friends", @"Posts", @"Comments"]] ||
                   [titles isEqualToArray:@[@"Posts", @"Comments"]];
    for (NSUInteger i = 0; i < titles.count; i++) {
        NSString *source = titles[i];
        NSString *result = Translate(source, profile || sort ? FixedTitle : LiteralOnly);
        if (source == result || [[control titleForSegmentAtIndex:i] isEqualToString:result]) continue;
        if (!commands) {
            commands = [NSMutableDictionary dictionary];
            objc_setAssociatedObject(control, &sortTitles, commands, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        commands[result] = source;
        OriginalSegment(control, @selector(setTitle:forSegmentAtIndex:), result, i);
    }
}

static id (*OriginalSegments)(__attribute__((ns_consumed)) id, SEL, NSArray *) __attribute__((ns_returns_retained));
static id __attribute__((ns_returns_retained)) Segments(__attribute__((ns_consumed)) id control, SEL cmd, NSArray *items) {
    UISegmentedControl *result = OriginalSegments(control, cmd, items);
    LocalizeSegments(result);
    return result;
}

static void Segment(UISegmentedControl *control, SEL cmd, NSString *title, NSUInteger index) {
    OriginalSegment(control, cmd, title, index);
    LocalizeSegments(control);
}

static void (*OriginalInsert)(id, SEL, NSString *, NSUInteger, BOOL);
static void Insert(id control, SEL cmd, NSString *title, NSUInteger index, BOOL animated) {
    OriginalInsert(control, cmd, title, index, animated);
    LocalizeSegments(control);
}

static NSSet *nativeControllers, *rebornControllers;

static UIViewController *Owner(UIView *view) {
    for (UIResponder *r = view.nextResponder; r; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}

static void LocalizeViews(UIView *view, UIViewController *controller, Context context, UILabel *primary) {
    if ([view isKindOfClass:UITextField.class] || [view isKindOfClass:UITextView.class] ||
        [view isKindOfClass:UISearchBar.class] || [view isKindOfClass:UICollectionView.class]) return;
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        NSString *original = label.text;
        if (label == primary && [NSStringFromClass(controller.class) isEqualToString:@"Apollo.SettingsAboutViewController"] &&
            ([original isEqualToString:@"Feature Requests"] || [original isEqualToString:@"Bug Reports"])) return;
        Context scope = context == FixedTitle && label != primary ? LiteralOnly : context;
        NSString *translated = Translate(original, scope);
        if (translated != original) label.text = translated;
    } else if ([view isKindOfClass:UIButton.class]) {
        UIButton *button = (UIButton *)view;
        NSString *original = [button titleForState:UIControlStateNormal];
        NSString *translated = Translate(original, LiteralOnly);
        if (translated != original) [button setTitle:translated forState:UIControlStateNormal];
    } else {
        // Swift's short strings are not constant NSStrings. Only fixed native row titles qualify.
        if (context == FixedTitle && [view isKindOfClass:UITableViewCell.class])
            primary = [(UITableViewCell *)view textLabel];
        for (UIView *child in view.subviews) {
            if ([child.nextResponder isKindOfClass:UIViewController.class] && child.nextResponder != controller)
                continue;
            LocalizeViews(child, controller, context, primary);
        }
    }
}

static void Settings(UIView *view, UIViewController *controller) {
    if (!controller || !view) return;
    NSString *name = NSStringFromClass(controller.class);
    if ([nativeControllers containsObject:name])
        LocalizeViews(view, controller, FixedTitle, nil);
    else if ([rebornControllers containsObject:name])
        LocalizeViews(view, controller, [name isEqualToString:@"ApolloAutomaticBackupViewController"]
            ? BackupSetting : LiteralOnly, nil);
}

static void (*OriginalLayout)(UIViewController *, SEL);
static void Layout(UIViewController *controller, SEL cmd) {
    OriginalLayout(controller, cmd);
    Settings(controller.viewIfLoaded, controller);
}

static void (*OriginalCell)(UIView *, SEL);
static void Cell(UIView *cell, SEL cmd) {
    OriginalCell(cell, cmd);
    Settings(cell, Owner(cell));
}

static void (*OriginalHeader)(UIView *, SEL);
static void Header(UIView *header, SEL cmd) {
    OriginalHeader(header, cmd);
    Settings(header, Owner(header));
}

#define INSTALL(cls, method, hook, original) \
    Hook(cls.class, @selector(method), (IMP)hook, (IMP *)&original)
#define TITLE(cls, selector, hook) INSTALL(cls, selector, hook, hook##Original)

__attribute__((constructor)) static void Install(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @autoreleasepool {
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            [defaults registerDefaults:@{@"ApolloKoreanEnabled": @YES}];
            if (![defaults boolForKey:@"ApolloKoreanEnabled"]) return;
            debugMissing = [defaults boolForKey:@"ApolloKoreanLogMissing"];
            dictionary = LoadDictionary();
            if (!dictionary) {
                NSLog(@"[ApolloKorean] missing or invalid ko.json; disabled");
                return;
            }
            nativeControllers = [NSSet setWithArray:@[
                @"Apollo.SettingsViewController", @"Apollo.SettingsGeneralViewController",
                @"Apollo.SettingsAppearanceViewController", @"Apollo.SettingsAboutViewController",
                @"Apollo.SettingsGesturesViewController", @"Apollo.SettingsPortraitLockViewController",
                @"Apollo.SettingsMarkReadHidingPostsViewController", @"Apollo.SettingsTouchIDPasscodeViewController"
            ]];
            rebornControllers = [NSSet setWithArray:@[
                @"CustomAPIViewController", @"ApolloInterfaceSettingsViewController",
                @"ApolloMediaSettingsViewController", @"ApolloDuoSettingsViewController",
                @"ApolloCommentsSettingsViewController", @"ApolloSubredditsSettingsViewController",
                @"ApolloActionMenuSettingsViewController", @"ApolloActionMenuEditorViewController",
                @"ApolloSettingsShortcutsViewController", @"TranslationSettingsViewController",
                @"ApolloAutomaticBackupViewController", @"ApolloDeletedCommentsSettingsViewController",
                @"ApolloLinkPreviewSettingsViewController", @"ApolloAISettingsViewController",
                @"ApolloSiriSettingsViewController", @"ApolloHoustonSettingsViewController",
                @"ApolloPollSettingsViewController", @"InlineMediaSettingsViewController",
                @"InfoRowSettingsViewController", @"ApolloSetupDetails", @"ApolloOpenInAppViewController"
            ]];
            tabRoles = @[@"Posts", @"Inbox", @"Account", @"Search", @"Settings"];
            activeUsername = dlsym(RTLD_DEFAULT, "ApolloActiveAccountUsername");
            sortTitles = [NSSet setWithArray:@[@"Best", @"Hot", @"New", @"Top", @"Rising",
                                                @"Old", @"Controversial", @"Live"]];
            INSTALL(UITabBar, setItems:animated:, Items, OriginalItems);
            TITLE(UITabBarItem, title, Tab);
            TITLE(UINavigationItem, title, Navigation);
            TITLE(UINavigationItem, prompt, Prompt);
            TITLE(UIBarButtonItem, title, BarButton);
            TITLE(UIAlertController, title, Alert);
            TITLE(UIAlertController, message, Message);
            TITLE(UIAlertAction, title, AlertAction);
            TITLE(UIAction, title, Action);
            TITLE(UIAction, subtitle, ActionSubtitle);
            TITLE(UIMenu, title, Menu);
            TITLE(UIMenu, subtitle, MenuSubtitle);
            INSTALL(UISegmentedControl, setTitle:forSegmentAtIndex:, Segment, OriginalSegment);
            INSTALL(UISegmentedControl, titleForSegmentAtIndex:, SegmentTitle, OriginalSegmentTitle);
            INSTALL(UISegmentedControl, initWithItems:, Segments, OriginalSegments);
            INSTALL(UISegmentedControl, insertSegmentWithTitle:atIndex:animated:, Insert, OriginalInsert);
            INSTALL(NSBundle, localizedStringForKey:value:table:, Localized, OriginalLocalized);
            INSTALL(UIViewController, viewDidLayoutSubviews, Layout, OriginalLayout);
            INSTALL(UITableViewCell, layoutSubviews, Cell, OriginalCell);
            INSTALL(UITableViewHeaderFooterView, layoutSubviews, Header, OriginalHeader);
        }
    });
}
