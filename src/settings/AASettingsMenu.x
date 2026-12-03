#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "AASettings.h"
#import "AASettingsViewController.h"

#pragma mark - private application API

//
// the interfaces of the application internals used below
//
@protocol AASettingsSectionedViewModels <NSObject>
- (void)insertSection:(id)section atIndex:(NSInteger)index forKey:(NSString *)key options:(id _Nullable)options;
@end

@protocol AASettingsControllerWithSections <NSObject>
- (id)sectionedViewModels;
@end

@protocol AASettingsViewModelSection <NSObject>
- (void)addViewModel:(id)viewModel;
@end

@protocol AASettingsCellModel <NSObject>
- (void)setTitle:(NSString *)title;
- (void)setAccessoryType:(NSInteger)accessoryType;
- (void)setAccessoryViewClass:(id)accessoryViewClass;
- (void)setDtk_autodeselect:(BOOL)autodeselect;
- (void)setDtk_viewModelDidSelect:(id)handler;
@end

#pragma mark - presenter

//
// opens the settings screen of the tweak
//
static UIViewController *AASettingsTopViewController(void);

@interface AASettingsMenuPresenter : NSObject

@property (class, nonatomic, readonly) AASettingsMenuPresenter *shared;

- (void)openSettings;

@end

@implementation AASettingsMenuPresenter

+ (AASettingsMenuPresenter *)shared {
    static AASettingsMenuPresenter *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[AASettingsMenuPresenter alloc] init];
    });
    return shared;
}

- (void)openSettings {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = AASettingsTopViewController();
        if (!presenter) {
            return;
        }

        AASettingsViewController *menu = [[AASettingsViewController alloc] init];
        menu.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

        if (presenter.navigationController) {
            [presenter.navigationController pushViewController:menu animated:YES];
        } else {
            UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:menu];
            navigation.modalPresentationStyle = UIModalPresentationFullScreen;
            navigation.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            [presenter presentViewController:navigation animated:YES completion:nil];
        }
    });
}

@end

#pragma mark - state

//
// the state of the injection
//
static NSMutableDictionary<NSString *, NSValue *> *AASettingsOriginalViewDidLoads = nil;
static char AASettingsInjectedKey;
static const NSInteger AASettingsFloatingButtonTag = 0xAAD01;
static BOOL AASettingsFloatingButtonNeeded = NO;

#pragma mark - helpers

//
// resolving of the classes and the windows of the application
//
static Class AASettingsResolveClass(NSArray<NSString *> *names) {
    for (NSString *name in names) {
        Class cls = NSClassFromString(name);
        if (cls) {
            return cls;
        }
    }
    return Nil;
}

static UIWindow *AASettingsKeyWindow(void) {
    UIApplication *application = [UIApplication sharedApplication];
    UIWindow *fallback = nil;

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in application.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) {
                    return window;
                }
                if (!fallback) {
                    fallback = window;
                }
            }
        }
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (!fallback) {
        for (UIWindow *window in application.windows) {
            if (window.isKeyWindow) {
                return window;
            }
            if (!fallback) {
                fallback = window;
            }
        }
    }
#pragma clang diagnostic pop

    return fallback;
}

static UIViewController *AASettingsTopViewController(void) {
    UIWindow *window = AASettingsKeyWindow();
    UIViewController *controller = window.rootViewController;

    while (controller) {
        if (controller.presentedViewController) {
            controller = controller.presentedViewController;
            continue;
        }

        if ([controller isKindOfClass:[UINavigationController class]]) {
            UIViewController *visible = [(UINavigationController *)controller visibleViewController];
            if (visible && visible != controller) {
                controller = visible;
                continue;
            }
        }

        if ([controller isKindOfClass:[UITabBarController class]]) {
            UIViewController *selected = [(UITabBarController *)controller selectedViewController];
            if (selected && selected != controller) {
                controller = selected;
                continue;
            }
        }

        break;
    }

    return controller;
}

#pragma mark - menu injection

//
// injection of the menu entry into the settings of the application
//
static BOOL AASettingsInjectMenuRow(id controller) {
    Class modelClass = AASettingsResolveClass(@[@"DTKUITableViewCellModel", @"Main.DTKUITableViewCellModel"]);
    Class sectionClass = AASettingsResolveClass(@[@"DTKViewModelSection", @"Main.DTKViewModelSection"]);
    Class handlerClass = AASettingsResolveClass(@[@"DTKUIEventHandler", @"Main.DTKUIEventHandler"]);

    if (!modelClass || !sectionClass || !handlerClass) {
        return NO;
    }

    if (![controller respondsToSelector:@selector(sectionedViewModels)]) {
        return NO;
    }

    id sectionedViewModels = [(id<AASettingsControllerWithSections>)controller sectionedViewModels];
    if (![sectionedViewModels respondsToSelector:@selector(insertSection:atIndex:forKey:options:)]) {
        return NO;
    }

    id model = [[modelClass alloc] init];
    id section = [[sectionClass alloc] init];

    if (!model || !section) {
        return NO;
    }

    [(id<AASettingsCellModel>)model setTitle:@"AltAmino XPerience"];

    Class disclosureClass = AASettingsResolveClass(@[@"DTKDisclosureIndicatorView",
                                                     @"Main.DTKDisclosureIndicatorView"]);
    if (disclosureClass) {
        [(id<AASettingsCellModel>)model setAccessoryViewClass:disclosureClass];
    } else {
        [(id<AASettingsCellModel>)model setAccessoryType:UITableViewCellAccessoryDisclosureIndicator];
    }

    [(id<AASettingsCellModel>)model setDtk_autodeselect:YES];

    id handler = ((id (*)(id, SEL, id, SEL))objc_msgSend)(handlerClass,
                                                            @selector(eventHandlerWithTarget:action:),
                                                            [AASettingsMenuPresenter shared],
                                                            @selector(openSettings));
    if (!handler) {
        return NO;
    }

    [(id<AASettingsCellModel>)model setDtk_viewModelDidSelect:handler];
    [(id<AASettingsViewModelSection>)section addViewModel:model];

    [(id<AASettingsSectionedViewModels>)sectionedViewModels insertSection:section
                                                                  atIndex:0
                                                                    forKey:@"aa_xp"
                                                                   options:nil];

    return YES;
}

static void AASettingsAddNavigationItem(id controller) {
    if (![controller isKindOfClass:[UIViewController class]]) {
        return;
    }

    UIViewController *viewController = (UIViewController *)controller;
    if (!viewController.navigationItem) {
        return;
    }

    UIImage *image = nil;
    if (@available(iOS 13.0, *)) {
        image = [UIImage systemImageNamed:@"gearshape"] ?: [UIImage systemImageNamed:@"gear"];
    }

    UIBarButtonItem *item = nil;
    if (image) {
        item = [[UIBarButtonItem alloc] initWithImage:image
                                                style:UIBarButtonItemStylePlain
                                               target:[AASettingsMenuPresenter shared]
                                               action:@selector(openSettings)];
    } else {
        item = [[UIBarButtonItem alloc] initWithTitle:@"⚙"
                                                style:UIBarButtonItemStylePlain
                                               target:[AASettingsMenuPresenter shared]
                                               action:@selector(openSettings)];
    }
    item.accessibilityLabel = @"AltAmino XPerience";

    NSMutableArray<UIBarButtonItem *> *items = [viewController.navigationItem.rightBarButtonItems mutableCopy];
    if (!items) {
        items = [NSMutableArray array];
    }
    [items addObject:item];
    viewController.navigationItem.rightBarButtonItems = items;
}

static void AASettingsInstallFloatingButton(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = AASettingsKeyWindow();
        if (!window) {
            return;
        }

        if ([window viewWithTag:AASettingsFloatingButtonTag]) {
            return;
        }

        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = AASettingsFloatingButtonTag;

        UIImage *image = nil;
        if (@available(iOS 13.0, *)) {
            image = [UIImage systemImageNamed:@"gearshape"] ?: [UIImage systemImageNamed:@"gear"];
        }

        if (image) {
            [button setImage:image forState:UIControlStateNormal];
        } else {
            [button setTitle:@"⚙" forState:UIControlStateNormal];
        }

        button.tintColor = [UIColor whiteColor];
        button.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.45];
        button.layer.cornerRadius = 16.0;
        button.clipsToBounds = YES;
        button.frame = CGRectMake(CGRectGetWidth(window.bounds) - 44.0, 60.0, 32.0, 32.0);
        button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;

        [button addTarget:[AASettingsMenuPresenter shared]
                   action:@selector(openSettings)
         forControlEvents:UIControlEventTouchUpInside];

        [window addSubview:button];
        [window bringSubviewToFront:button];
    });
}

static void AASettingsInstallMenu(id controller) {
    if (!controller) {
        return;
    }

    if (objc_getAssociatedObject(controller, &AASettingsInjectedKey)) {
        return;
    }
    objc_setAssociatedObject(controller, &AASettingsInjectedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (AASettingsInjectMenuRow(controller)) {
        return;
    }

    AASettingsAddNavigationItem(controller);
}

#pragma mark - hooking

//
// the hooks of the application
//
static void AASettingsViewDidLoad(id self, SEL _cmd) {
    NSString *className = NSStringFromClass([self class]);
    NSValue *originalValue = AASettingsOriginalViewDidLoads[className];
    IMP original = originalValue ? (IMP)originalValue.pointerValue : NULL;

    if (original) {
        ((void (*)(id, SEL))original)(self, _cmd);
    } else {
        Class superclass = class_getSuperclass([self class]);
        Method superclassMethod = superclass ? class_getInstanceMethod(superclass, @selector(viewDidLoad)) : NULL;
        if (superclassMethod) {
            ((void (*)(id, SEL))method_getImplementation(superclassMethod))(self, _cmd);
        }
    }

    AASettingsInstallMenu(self);
}

static void AASettingsHookClass(Class cls) {
    NSString *className = NSStringFromClass(cls);
    if (AASettingsOriginalViewDidLoads[className]) {
        return;
    }

    Method method = class_getInstanceMethod(cls, @selector(viewDidLoad));
    if (!method) {
        return;
    }

    IMP original = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);

    if (!class_addMethod(cls, @selector(viewDidLoad), (IMP)AASettingsViewDidLoad, types)) {
        method_setImplementation(method, (IMP)AASettingsViewDidLoad);
    }

    [AASettingsOriginalViewDidLoads setObject:[NSValue valueWithPointer:original] forKey:className];
}

static NSArray<NSString *> *AASettingsAllClassNames(void) {
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    if (!classes) {
        return @[];
    }

    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int i = 0; i < count; i++) {
        [names addObject:NSStringFromClass(classes[i])];
    }

    free(classes);

    return names;
}

static NSArray<NSString *> *AASettingsScreenClassNames(NSArray<NSString *> *allNames) {
    NSMutableArray<NSString *> *result = [NSMutableArray array];

    for (NSString *name in allNames) {
        if ([name containsString:@"GlobalProfileSettings"]) {
            [result addObject:name];
        }
    }

    for (NSString *name in @[@"Main.NDCGlobalProfileSettingsViewController",
                             @"NDCGlobalProfileSettingsViewController"]) {
        if ([allNames containsObject:name] && ![result containsObject:name]) {
            [result addObject:name];
        }
    }

    return result;
}

static NSArray<NSString *> *AASettingsProfileClassNames(NSArray<NSString *> *allNames) {
    NSMutableArray<NSString *> *result = [NSMutableArray array];

    for (NSString *name in allNames) {
        if ([name containsString:@"GlobalProfile"] &&
            ![name containsString:@"Settings"] &&
            [name hasSuffix:@"ViewController"]) {
            [result addObject:name];
        }
    }

    return result;
}

static void AASettingsInstallHooks(void) {
    if (!AASettingsOriginalViewDidLoads) {
        return;
    }

    NSArray<NSString *> *allNames = AASettingsAllClassNames();
    NSArray<NSString *> *screenNames = AASettingsScreenClassNames(allNames);
    NSArray<NSString *> *profileNames = AASettingsProfileClassNames(allNames);

    for (NSString *name in screenNames) {
        Class cls = NSClassFromString(name);
        if (cls) {
            AASettingsHookClass(cls);
        }
    }

    if (screenNames.count == 0) {
        for (NSString *name in profileNames) {
            Class cls = NSClassFromString(name);
            if (cls) {
                AASettingsHookClass(cls);
            }
        }
    }

    if (screenNames.count == 0 && profileNames.count == 0) {
        AASettingsFloatingButtonNeeded = YES;
        AASettingsInstallFloatingButton();
    }
}

%ctor {
    @autoreleasepool {
        AASettingsOriginalViewDidLoads = [NSMutableDictionary dictionary];

        AASettingsInstallHooks();

        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *notification) {
            AASettingsInstallHooks();
        }];

        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *notification) {
            if (AASettingsFloatingButtonNeeded) {
                AASettingsInstallFloatingButton();
            }
        }];
    }
}
