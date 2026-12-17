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

static NSString *Translate(NSString *text) {
    if (translating || !text.length) return text;
    translating = YES;
    NSString *result = nil;
    @try {
        result = dictionary[@"chrome"][text] ?: dictionary[@"settings"][text] ?: dictionary[@"reborn"][text];
        if (!result && debugMissing && object_getClass(text) == object_getClass(@"ApolloKorean"))
            NSLog(@"[ApolloKorean] missing: %@", text);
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

static char titleKey, subtitleKey, messageKey, promptKey, navigationScope;

static BOOL NameRow(UIImage *image) {
    UIImageAsset *asset = image.imageAsset;
    if (![asset respondsToSelector:NSSelectorFromString(@"assetName")]) return NO;
    NSString *name = [asset valueForKey:@"assetName"];
    return [name isEqual:@"symbol-profile"] || [name isEqual:@"symbol-subreddit"];
}

static id Remember(id item, const void *key, NSString *source, NSString *display) {
    if (item) objc_setAssociatedObject(item, key, source == display ? nil : source, OBJC_ASSOCIATION_COPY);
    return item;
}

static NSString *Source(id item, const void *key, NSString *display) {
    NSString *source = objc_getAssociatedObject(item, key);
    return source && [Translate(source) isEqualToString:display] ? source : display;
}

static BOOL GalleryMenu(NSArray<UIMenuElement *> *children) {
    UIMenuElement *last = children.lastObject;
    NSString *title = Source(last, &titleKey, last.title);
    return [title isEqual:@"Show Post Info"] || [title isEqual:@"Hide Post Info"];
}

#define GETTER(Name, key) \
    static NSString *(*Name##Original)(id, SEL); \
    static NSString *Name(id item, SEL cmd) { \
        NSString *text = Name##Original(item, cmd); \
        return FromReborn(__builtin_return_address(0)) ? Source(item, &key, text) : text; \
    }

#define PROPERTY(Name, key, translation) \
    GETTER(Name, key) \
    static void (*Set##Name##Original)(id, SEL, NSString *); \
    static void Set##Name(id item, SEL cmd, NSString *text) { \
        NSString *display = (translation); \
        Remember(item, &key, text, display); \
        Set##Name##Original(item, cmd, display); \
    }

PROPERTY(BarButton, titleKey, Translate(text))
PROPERTY(Alert, titleKey, Translate(text))
PROPERTY(Message, messageKey, Translate(text))
GETTER(AlertAction, titleKey)
PROPERTY(Action, titleKey, NameRow([(UIAction *)item image]) ? text : Translate(text))
PROPERTY(ActionSubtitle, subtitleKey, NameRow([(UIAction *)item image]) ? text : Translate(text))
PROPERTY(Menu, titleKey, NameRow([(UIMenu *)item image]) || GalleryMenu([(UIMenu *)item children]) ? text : Translate(text))
PROPERTY(MenuSubtitle, subtitleKey, Translate(text))

static id (*OriginalAlertFactory)(id, SEL, NSString *, NSString *, UIAlertControllerStyle);
static id AlertFactory(id cls, SEL cmd, NSString *title, NSString *message, UIAlertControllerStyle style) {
    BOOL userTitle = [message isEqual:@"Signed in without an API key (web session)."] ||
        (style == UIAlertControllerStyleActionSheet && !message && FromReborn(__builtin_return_address(0)) &&
         object_getClass(title) != object_getClass(@"ApolloKorean"));
    NSString *t = userTitle ? title : Translate(title), *m = Translate(message);
    id result = OriginalAlertFactory(cls, cmd, t, m, style);
    if (userTitle && ![title isEqual:AlertOriginal(result, @selector(title))])
        SetAlertOriginal(result, @selector(setTitle:), title);
    Remember(result, &messageKey, message, m);
    return Remember(result, &titleKey, title, t);
}

typedef void (^AlertHandler)(UIAlertAction *);
static id (*OriginalAlertActionFactory)(id, SEL, NSString *, UIAlertActionStyle, AlertHandler);
static id AlertActionFactory(id cls, SEL cmd, NSString *title, UIAlertActionStyle style, AlertHandler handler) {
    NSString *t = Translate(title);
    UIAlertAction *action = OriginalAlertActionFactory(cls, cmd, t, style, handler);
    if (title != t && style == UIAlertActionStyleDefault && FromReborn(__builtin_return_address(0)))
        objc_setAssociatedObject(action, &OriginalAlertActionFactory, handler, OBJC_ASSOCIATION_COPY);
    return Remember(action, &titleKey, title, t);
}

static void (*OriginalAddAction)(UIAlertController *, SEL, UIAlertAction *);
static void AddAction(UIAlertController *sheet, SEL cmd, UIAlertAction *action) {
    // UIAlertAction titles are immutable. Only the owning sheet identifies poll answers.
    if (sheet.preferredStyle == UIAlertControllerStyleActionSheet &&
        [Source(sheet, &titleKey, sheet.title) isEqual:@"Vote in Poll"]) {
        AlertHandler vote = objc_getAssociatedObject(action, &OriginalAlertActionFactory);
        if (vote) {
            action = OriginalAlertActionFactory(UIAlertAction.class, @selector(actionWithTitle:style:handler:),
                Source(action, &titleKey, action.title), action.style, vote);
        }
    }
    OriginalAddAction(sheet, cmd, action);
}

static id (*OriginalActionFactory)(id, SEL, NSString *, UIImage *, NSString *, UIActionHandler);
static id ActionFactory(id cls, SEL cmd, NSString *title, UIImage *image, NSString *identifier, UIActionHandler handler) {
    NSString *t = NameRow(image) ? title : Translate(title);
    return Remember(OriginalActionFactory(cls, cmd, t, image, identifier, handler), &titleKey, title, t);
}

static void PreserveSavedCategories(NSString *title, NSArray<UIMenuElement *> *children) {
    if (!children.count) return;
    // The picker pins All first. SetSavedCategoryButton pins Add Saved Category last.
    BOOL picker = [title hasPrefix:@"Show saved items for category"];
    if (!picker && ![objc_getAssociatedObject(children.lastObject, &titleKey) isEqual:@"Add Saved Category"]) return;
    NSUInteger end = picker ? children.count : children.count - 1;
    for (NSUInteger i = picker ? 1 : 0; i < end; i++) {
        UIMenuElement *row = children[i];
        if (![row isKindOfClass:UIAction.class]) continue;
        NSString *name = objc_getAssociatedObject(row, &titleKey);
        if (!name) continue;
        SetActionOriginal(row, @selector(setTitle:), name);
        objc_setAssociatedObject(row, &titleKey, nil, OBJC_ASSOCIATION_COPY);
    }
}

static id (*OriginalMenuFactory)(id, SEL, NSString *, UIImage *, NSString *, UIMenuOptions, NSArray *);
static id MenuFactory(id cls, SEL cmd, NSString *title, UIImage *image, NSString *identifier,
                      UIMenuOptions options, NSArray *children) {
    PreserveSavedCategories(title, children);
    NSString *t = NameRow(image) || GalleryMenu(children) ? title : Translate(title);
    return Remember(OriginalMenuFactory(cls, cmd, t, image, identifier, options, children), &titleKey, title, t);
}

static id (*OriginalSimpleMenu)(id, SEL, NSString *, NSArray *);
static id SimpleMenu(id cls, SEL cmd, NSString *title, NSArray *children) {
    PreserveSavedCategories(title, children);
    NSString *t = GalleryMenu(children) ? title : Translate(title);
    return Remember(OriginalSimpleMenu(cls, cmd, t, children), &titleKey, title, t);
}

#define CONSUMED __attribute__((ns_consumed)) id
#define RETAINED __attribute__((ns_returns_retained))
#define INITIALIZER(Name, Parameters, Arguments, translation) \
    static id (*Original##Name) Parameters RETAINED; \
    static id RETAINED Name Parameters { \
        NSString *display = (translation); \
        id result = Original##Name Arguments; \
        Remember(result, &titleKey, title, display); \
        return result; \
    }

INITIALIZER(BarInit, (CONSUMED item, SEL cmd, NSString *title, UIBarButtonItemStyle style, id target, SEL action),
            (item, cmd, display, style, target, action), Translate(title))
INITIALIZER(BarMenuInit, (CONSUMED item, SEL cmd, NSString *title, UIMenu *menu),
            (item, cmd, display, menu), Translate(title))
INITIALIZER(BarImageInit, (CONSUMED item, SEL cmd, NSString *title, UIImage *image, id target, SEL action, UIMenu *menu),
            (item, cmd, display, image, target, action, menu), Translate(title))

static NSArray<NSString *> *tabRoles;
static NSString *(*activeUsername)(void);
static NSString *TabDisplay(NSString *role, NSString *text) {
    if (!role) {
        // The account slot is ambiguous until the bar supplies the roles.
        if (object_getClass(text) != object_getClass(@"ApolloKorean") || [text isEqual:@"Account"]) return text;
    } else if (![text isEqual:role]) return text;
    if ([role isEqual:@"Account"] && (!activeUsername || [activeUsername() isEqual:text])) return text;
    return Translate(text);
}

PROPERTY(Tab, titleKey, TabDisplay(objc_getAssociatedObject(item, &tabRoles), text))
INITIALIZER(TabInit, (CONSUMED item, SEL cmd, NSString *title, UIImage *image, NSInteger tag),
            (item, cmd, display, image, tag), TabDisplay(nil, title))
INITIALIZER(TabSelectedInit, (CONSUMED item, SEL cmd, NSString *title, UIImage *image, UIImage *selected),
            (item, cmd, display, image, selected), TabDisplay(nil, title))

static void (*OriginalItems)(UITabBar *, SEL, NSArray *, BOOL);
static void Items(UITabBar *bar, SEL cmd, NSArray *items, BOOL animated) {
    for (UITabBarItem *item in bar.items)
        objc_setAssociatedObject(item, &tabRoles, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (items.count == tabRoles.count) {
        for (NSUInteger i = 0; i < items.count; i++) {
            UITabBarItem *item = items[i];
            objc_setAssociatedObject(item, &tabRoles, tabRoles[i], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSString *text = TabOriginal(item, @selector(title));
            SetTab(item, @selector(setTitle:), Source(item, &titleKey, text));
        }
    }
    OriginalItems(bar, cmd, items, animated);
}

static NSString *NavigationDisplay(id item, NSString *text) {
    NSString *scope = objc_getAssociatedObject(item, &navigationScope);
    return scope && (!scope.length || [scope isEqual:text]) ? Translate(text) : text;
}

PROPERTY(Navigation, titleKey, NavigationDisplay(item, text))
PROPERTY(Prompt, promptKey, NavigationDisplay(item, text))
INITIALIZER(NavigationInit, (CONSUMED item, SEL cmd, NSString *title),
            (item, cmd, display), NavigationDisplay(item, title))

static NSString *(*OriginalLocalized)(NSBundle *, SEL, NSString *, NSString *, NSString *);
static NSString *Localized(NSBundle *bundle, SEL cmd, NSString *key, NSString *value, NSString *table) {
    NSString *original = OriginalLocalized(bundle, cmd, key, value, table);
    if (bundle != NSBundle.mainBundle || ![original isEqualToString:key] ||
        [key isEqual:@"Bug Reports"] || [key isEqual:@"Feature Requests"] ||
        FromReborn(__builtin_return_address(0))) return original;
    NSString *result = Translate(key);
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
    if (!profile && !sort) return;
    for (NSUInteger i = 0; i < titles.count; i++) {
        NSString *source = titles[i];
        NSString *result = Translate(source);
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

static NSDictionary *nativeNames, *fixedNavigation;
static NSSet *standaloneControllers, *excludedControllers, *generalRoutes;

static NSString *ControllerName(UIViewController *controller) {
    NSString *name = NSStringFromClass(controller.class);
    return nativeNames[name] ?: name;
}

static BOOL IsSettings(UIViewController *controller, NSString *name) {
    if ([excludedControllers containsObject:name]) return NO;
    return [standaloneControllers containsObject:name] ||
           [controller isKindOfClass:NSClassFromString(@"ApolloSettingsTableViewController")] ||
           [controller isKindOfClass:NSClassFromString(@"ApolloSettingsFormViewController")];
}

// An item has no owner at init time. Bind only after UIKit returns it to its controller.
static UINavigationItem *(*OriginalNavigationItem)(UIViewController *, SEL);
static UINavigationItem *NavigationItem(UIViewController *controller, SEL cmd) {
    UINavigationItem *item = OriginalNavigationItem(controller, cmd);
    if (!item || objc_getAssociatedObject(item, &navigationScope)) return item;
    NSString *name = ControllerName(controller);
    NSString *scope = fixedNavigation[name] ?: (IsSettings(controller, name) ? @"" : nil);
    if (scope) {
        objc_setAssociatedObject(item, &navigationScope, scope, OBJC_ASSOCIATION_RETAIN);
        NSString *title = item.title, *prompt = item.prompt;
        if (NavigationDisplay(item, title) != title) item.title = title;
        if (NavigationDisplay(item, prompt) != prompt) item.prompt = prompt;
    }
    return item;
}

static UIViewController *Owner(UIView *view) {
    for (UIResponder *r = view.nextResponder; r; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}

static NSString *SettingText(NSString *text, NSString *name) {
    if (!text.length) return text;
    if ([name isEqual:@"SettingsAboutViewController"] &&
        ([text isEqual:@"Feature Requests"] || [text isEqual:@"Bug Reports"])) return text;
    if ([name isEqual:@"SettingsGeneralViewController"] && [generalRoutes containsObject:text]) return text;
    if ([name isEqual:@"ApolloAutomaticBackupViewController"]) return TranslatedDuration(text) ?: Translate(text);
    return Translate(text);
}

static BOOL UserDetail(NSString *name, NSString *title) {
    return [name isEqual:@"SettingsGeneralViewController"] &&
           ([title isEqual:@"Default Reddit to Load"] || [title isEqual:Translate(@"Default Reddit to Load")]);
}

static void LocalizeList(id view, UIListContentConfiguration *config, NSString *name) {
    NSString *title = SettingText(config.text, name);
    NSString *detail = UserDetail(name, config.text) ? config.secondaryText : SettingText(config.secondaryText, name);
    if (title == config.text && detail == config.secondaryText) return;
    UIListContentConfiguration *copy = [config copy];
    if (title != config.text) copy.text = title;
    if (detail != config.secondaryText) copy.secondaryText = detail;
    [view setContentConfiguration:copy];
}

static void LocalizeViews(UIView *view, UIViewController *controller, NSString *name, UILabel *skip) {
    if ([view isKindOfClass:UITextField.class] || [view isKindOfClass:UITextView.class] ||
        [view isKindOfClass:UISearchBar.class] || [view isKindOfClass:UICollectionView.class]) return;
    if ([view isKindOfClass:UITableViewCell.class] || [view isKindOfClass:UITableViewHeaderFooterView.class]) {
        id config = [(id)view contentConfiguration];
        if ([config isKindOfClass:UIListContentConfiguration.class]) {
            LocalizeList(view, config, name);
            return;
        }
        if ([view isKindOfClass:UITableViewCell.class] && [name isEqual:@"ApolloSettingsSearchResultsController"]) {
            NSString *path = [(UITableViewCell *)view detailTextLabel].text;
            NSString *screen = [path componentsSeparatedByString:@" → "].firstObject;
            if ([screen isEqual:@"Saved Categories"] || [screen isEqual:@"Tag Filters"] ||
                [screen isEqual:@"Theme Manager"]) return;
        }
        if ([view isKindOfClass:UITableViewCell.class] && [name isEqual:@"SettingsGeneralViewController"]) {
            UITableViewCell *cell = (UITableViewCell *)view;
            if (UserDetail(name, cell.textLabel.text)) skip = cell.detailTextLabel;
        }
    }
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        if (label == skip) return;
        NSString *original = label.text;
        NSString *translated = SettingText(original, name);
        if (translated != original) label.text = translated;
    } else if ([view isKindOfClass:UIButton.class]) {
        UIButton *button = (UIButton *)view;
        NSString *original = [button titleForState:UIControlStateNormal];
        NSString *translated = SettingText(original, name);
        if (translated != original) [button setTitle:translated forState:UIControlStateNormal];
    } else {
        for (UIView *child in view.subviews) {
            if ([child.nextResponder isKindOfClass:UIViewController.class] && child.nextResponder != controller)
                continue;
            LocalizeViews(child, controller, name, skip);
        }
    }
}

static void Settings(UIView *view, UIViewController *controller) {
    if (!controller || !view) return;
    NSString *name = ControllerName(controller);
    if ([name isEqual:@"SettingsFiltersViewController"]) {
        if (![view isKindOfClass:UITableViewHeaderFooterView.class]) return;
    } else if (!IsSettings(controller, name)) return;
    LocalizeViews(view, controller, name, nil);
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
#define BOTH(cls, getter, setter, hook) \
    INSTALL(cls, getter, hook, hook##Original); \
    INSTALL(cls, setter, Set##hook, Set##hook##Original)
#define FACTORY(cls, method, hook) \
    Hook(object_getClass(cls.class), @selector(method), (IMP)hook, (IMP *)&Original##hook)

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
            NSArray *native = @[
                @"SettingsViewController", @"SettingsGeneralViewController", @"SettingsAppearanceViewController",
                @"SettingsAboutViewController", @"SettingsGesturesViewController", @"SettingsPortraitLockViewController",
                @"SettingsMarkReadHidingPostsViewController", @"SettingsTouchIDPasscodeViewController",
                @"SettingsThemeViewController", @"SettingsAppIconViewController", @"SettingsCommunityIconPackViewController",
                @"SettingsDeleteImgurUploadsViewController", @"OptionsListViewController", @"ApolloUIAlertController",
                @"ApolloUltraWarningUIAlertController", @"WallpaperAlertViewController", @"CommunityIconPackAlertViewController"
            ];
            fixedNavigation = @{
                @"SettingsFiltersViewController": @"Filters & Blocks", @"InboxViewController": @"Inbox",
                @"SearchViewController": @"Search", @"RedditListViewController": @"Subreddits",
                @"AccountManagerViewController": @"Accounts", @"SavedPostsCommentsViewController": @"Saved"
            };
            NSMutableDictionary *names = [NSMutableDictionary dictionary];
            for (NSString *name in [native arrayByAddingObjectsFromArray:fixedNavigation.allKeys]) {
                names[[@"Apollo." stringByAppendingString:name]] = name;
                names[[NSString stringWithFormat:@"_TtC6Apollo%lu%@", (unsigned long)name.length, name]] = name;
            }
            nativeNames = names.copy;
            standaloneControllers = [NSSet setWithArray:[native arrayByAddingObjectsFromArray:@[
                @"CustomAPIViewController", @"ApolloSetupAssistantViewController", @"ApolloSetupPage",
                @"ApolloSetupDetails", @"ApolloOpenInAppViewController", @"ApolloSettingsSearchResultsController",
                @"ApolloFeedShortcutsSettingsViewController", @"ApolloAutomaticBackupViewController",
                @"ApolloLinkCompanionViewController", @"ApolloSubredditSectionsViewController"
            ]]];
            excludedControllers = [NSSet setWithArray:@[
                @"ApolloSubredditFilterDetailViewController", @"TagFiltersViewController",
                @"TagFilterSubredditDetailViewController", @"SavedCategoriesViewController",
                @"ApolloThemeManagerViewController", @"ApolloThemeGalleryViewController",
                @"ApolloAIModelPickerViewController", @"ApolloSubredditSectionsFormViewController",
                @"ApolloLocalBackupsViewController", @"ApolloCrashReviewViewController"
            ]];
            generalRoutes = [NSSet setWithArray:@[
                @"Remember Subreddit Sort", @"Always Offer Translate", @"Open Links in", @"Open Videos in YouTube App",
                @"Hide Username on Tab Bar", @"Hide Bars on Scroll", @"Hide Subreddits Row",
                @"Hide Subreddits Row...", @"Hide Subreddits Row…"
            ]];
            tabRoles = @[@"Posts", @"Inbox", @"Account", @"Search", @"Settings"];
            activeUsername = dlsym(RTLD_DEFAULT, "ApolloActiveAccountUsername");
            sortTitles = [NSSet setWithArray:@[@"Best", @"Hot", @"New", @"Top", @"Rising",
                                                @"Old", @"Controversial", @"Live"]];
            INSTALL(UITabBar, setItems:animated:, Items, OriginalItems);
            BOTH(UITabBarItem, title, setTitle:, Tab);
            INSTALL(UITabBarItem, initWithTitle:image:tag:, TabInit, OriginalTabInit);
            INSTALL(UITabBarItem, initWithTitle:image:selectedImage:, TabSelectedInit, OriginalTabSelectedInit);
            BOTH(UINavigationItem, title, setTitle:, Navigation);
            BOTH(UINavigationItem, prompt, setPrompt:, Prompt);
            INSTALL(UINavigationItem, initWithTitle:, NavigationInit, OriginalNavigationInit);
            INSTALL(UIViewController, navigationItem, NavigationItem, OriginalNavigationItem);
            BOTH(UIBarButtonItem, title, setTitle:, BarButton);
            INSTALL(UIBarButtonItem, initWithTitle:style:target:action:, BarInit, OriginalBarInit);
            INSTALL(UIBarButtonItem, initWithTitle:menu:, BarMenuInit, OriginalBarMenuInit);
            if (@available(iOS 16.0, *)) {
                INSTALL(UIBarButtonItem, initWithTitle:image:target:action:menu:, BarImageInit, OriginalBarImageInit);
            }
            BOTH(UIAlertController, title, setTitle:, Alert);
            BOTH(UIAlertController, message, setMessage:, Message);
            FACTORY(UIAlertController, alertControllerWithTitle:message:preferredStyle:, AlertFactory);
            INSTALL(UIAlertController, addAction:, AddAction, OriginalAddAction);
            INSTALL(UIAlertAction, title, AlertAction, AlertActionOriginal);
            FACTORY(UIAlertAction, actionWithTitle:style:handler:, AlertActionFactory);
            BOTH(UIAction, title, setTitle:, Action);
            BOTH(UIAction, subtitle, setSubtitle:, ActionSubtitle);
            FACTORY(UIAction, actionWithTitle:image:identifier:handler:, ActionFactory);
            BOTH(UIMenu, title, setTitle:, Menu);
            BOTH(UIMenu, subtitle, setSubtitle:, MenuSubtitle);
            FACTORY(UIMenu, menuWithTitle:children:, SimpleMenu);
            FACTORY(UIMenu, menuWithTitle:image:identifier:options:children:, MenuFactory);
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
