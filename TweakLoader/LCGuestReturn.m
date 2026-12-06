//
//  LCGuestReturn.m
//  LiveContainer – Enhanced Edition
//
//  Standard-mode fallback for returning to the launcher.
//
//  In standard (non-multitasking) mode the guest app *is* the LiveContainer
//  process, so there is no launcher to go back to without restarting. This file
//  adds the configured three-finger gesture and optional floating button to the
//  guest and, when triggered, uses upstream's own relaunch path
//  (selected = "ui" + +[LCSharedUtils launchToGuestAppWithClassicMode:]) so the
//  user never has to force-close LiveContainer manually.
//
//  Inside LiveProcess (multitasking guests) the gesture does not relaunch
//  anything: it posts a Darwin notification and the launcher minimises the guest
//  window, so the guest keeps running. This makes the gesture work even when
//  touches over a hosted scene are not visible to the launcher's own recognisers.
//  It never runs inside the built-in SideStore, and it never unloads or reloads
//  any runtime in-process.
//

@import UIKit;
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>

// Must match LCAppSwitchManager.returnNotificationName
#define LCSwitchReturnDarwinNotification "com.kdt.livecontainer.enhanced.returnToLauncher"
#import "../LiveContainer/utils.h"

@interface LCGuestReturnController : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)start;
@end

@interface LCGuestReturnOverlayWindow : UIWindow
@property(nonatomic, weak) UIView *button;
@end

@implementation LCGuestReturnOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    // Pass every touch through to the guest app except touches on the button itself.
    if (self.button && hit && [hit isDescendantOfView:self.button]) return hit;
    return nil;
}
@end

static BOOL LCGRBool(NSString *key, BOOL def) {
    id v = [NSUserDefaults.lcSharedDefaults objectForKey:key];
    return v ? [v boolValue] : def;
}
static double LCGRDouble(NSString *key, double def) {
    id v = [NSUserDefaults.lcSharedDefaults objectForKey:key];
    return v ? [v doubleValue] : def;
}

@implementation LCGuestReturnController {
    NSHashTable<UIWindow *> *_gestureWindows;
    LCGuestReturnOverlayWindow *_overlay;
    UIView *_button;
    BOOL _confirming;
}

+ (instancetype)shared {
    static LCGuestReturnController *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [LCGuestReturnController new]; });
    return c;
}

- (BOOL)accessibilityConflict {
    return UIAccessibilityIsVoiceOverRunning() || UIAccessibilityIsSwitchControlRunning();
}

- (void)start {
    _gestureWindows = [NSHashTable weakObjectsHashTable];
    if (LCGRBool(@"LCSwitchGestureEnabled", YES)) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(windowBecameKey:) name:UIWindowDidBecomeKeyNotification object:nil];
    }
    // In LiveProcess the launcher draws the floating button over the guest window.
    if (!NSUserDefaults.isLiveProcess && LCGRBool(@"LCSwitchFloatingButton", NO)) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(sceneActivated:) name:UISceneDidActivateNotification object:nil];
    }
}

#pragma mark Gesture

- (void)windowBecameKey:(NSNotification *)note {
    UIWindow *window = note.object;
    if (![window isKindOfClass:UIWindow.class] || window == _overlay || [_gestureWindows containsObject:window]) return;
    if ([self accessibilityConflict]) return;
    NSString *type = [NSUserDefaults.lcSharedDefaults stringForKey:@"LCSwitchGestureType"] ?: @"swipeUp3";
    UIGestureRecognizer *gr;
    if ([type isEqualToString:@"tap3"]) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(triggered:)];
        tap.numberOfTouchesRequired = 3;
        gr = tap;
    } else {
        UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(triggered:)];
        swipe.numberOfTouchesRequired = 3;
        swipe.direction = [type isEqualToString:@"swipeDown3"] ? UISwipeGestureRecognizerDirectionDown : UISwipeGestureRecognizerDirectionUp;
        gr = swipe;
    }
    gr.name = @"LCSwitchReturnGesture";
    gr.cancelsTouchesInView = NO;
    gr.delaysTouchesBegan = NO;
    gr.delaysTouchesEnded = NO;
    gr.delegate = self;
    [window addGestureRecognizer:gr];
    [_gestureWindows addObject:window];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return YES;
}

- (void)triggered:(UIGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateRecognized) return;
    [self requestReturn];
}

#pragma mark Floating button

- (void)sceneActivated:(NSNotification *)note {
    if (_overlay || ![note.object isKindOfClass:UIWindowScene.class]) return;
    UIWindowScene *scene = note.object;
    CGFloat size = MIN(80, MAX(36, LCGRDouble(@"LCSwitchButtonSize", 52)));
    CGFloat opacity = MIN(1, MAX(0.2, LCGRDouble(@"LCSwitchButtonOpacity", 0.85)));

    _overlay = [[LCGuestReturnOverlayWindow alloc] initWithWindowScene:scene];
    _overlay.windowLevel = UIWindowLevelAlert - 1;
    _overlay.backgroundColor = UIColor.clearColor;
    _overlay.rootViewController = [UIViewController new];
    _overlay.rootViewController.view.backgroundColor = UIColor.clearColor;

    UIVisualEffectView *button = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    button.frame = CGRectMake(0, 0, size, size);
    button.layer.cornerRadius = size / 2;
    button.clipsToBounds = YES;
    button.alpha = opacity;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"house.fill"]];
    icon.tintColor = UIColor.labelColor;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.frame = CGRectInset(button.bounds, size * 0.28, size * 0.28);
    [button.contentView addSubview:icon];
    button.isAccessibilityElement = YES;
    button.accessibilityLabel = @"Return to LiveContainer";
    button.accessibilityTraits = UIAccessibilityTraitButton;
    [button addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(requestReturn)]];
    [button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)]];

    UIView *root = _overlay.rootViewController.view;
    [root addSubview:button];
    CGRect area = UIEdgeInsetsInsetRect(scene.coordinateSpace.bounds, UIEdgeInsetsMake(50, 0, 40, 0));
    double px = LCGRDouble(@"LCSwitchButtonPosX", 0.92), py = LCGRDouble(@"LCSwitchButtonPosY", 0.72);
    button.center = CGPointMake(MIN(MAX(area.origin.x + px * area.size.width, size), area.size.width - size / 2),
                                MIN(MAX(area.origin.y + py * area.size.height, size), CGRectGetMaxY(area) - size / 2));
    _button = button;
    _overlay.button = button;
    _overlay.hidden = NO; // not key: the guest app keeps keyboard focus and key-window behaviour

    if (LCGRBool(@"LCSwitchButtonAutoHide", YES) && !UIAccessibilityIsVoiceOverRunning()) {
        [self scheduleFade];
    }
}

- (void)scheduleFade {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(fade) object:nil];
    [self performSelector:@selector(fade) withObject:nil afterDelay:3];
}

- (void)fade {
    CGFloat opacity = MIN(1, MAX(0.2, LCGRDouble(@"LCSwitchButtonOpacity", 0.85)));
    [UIView animateWithDuration:0.4 animations:^{ self->_button.alpha = MAX(0.12, opacity * 0.3); }];
}

- (void)panned:(UIPanGestureRecognizer *)gr {
    UIView *sv = _button.superview;
    if (!sv) return;
    CGPoint t = [gr translationInView:sv];
    _button.center = CGPointMake(_button.center.x + t.x, _button.center.y + t.y);
    [gr setTranslation:CGPointZero inView:sv];
    _button.alpha = MIN(1, MAX(0.2, LCGRDouble(@"LCSwitchButtonOpacity", 0.85)));
    if (gr.state == UIGestureRecognizerStateEnded || gr.state == UIGestureRecognizerStateCancelled) {
        CGRect area = UIEdgeInsetsInsetRect(sv.bounds, sv.safeAreaInsets);
        CGFloat r = _button.bounds.size.width / 2 + 6;
        CGFloat x = _button.center.x < CGRectGetMidX(area) ? CGRectGetMinX(area) + r : CGRectGetMaxX(area) - r;
        CGFloat y = MIN(MAX(_button.center.y, CGRectGetMinY(area) + r), CGRectGetMaxY(area) - r);
        [UIView animateWithDuration:0.3 animations:^{ self->_button.center = CGPointMake(x, y); }];
        [NSUserDefaults.lcSharedDefaults setDouble:(x - area.origin.x) / MAX(1, area.size.width) forKey:@"LCSwitchButtonPosX"];
        [NSUserDefaults.lcSharedDefaults setDouble:(y - area.origin.y) / MAX(1, area.size.height) forKey:@"LCSwitchButtonPosY"];
        if (LCGRBool(@"LCSwitchButtonAutoHide", YES)) [self scheduleFade];
    }
}

#pragma mark Return

- (void)requestReturn {
    if (NSUserDefaults.isLiveProcess) {
        // Multitasking guest: ask the launcher to show its app list; this process keeps running.
        notify_post(LCSwitchReturnDarwinNotification);
        return;
    }
    if (_confirming) return;
    if (!LCGRBool(@"LCSwitchStandardReturnConfirm", YES)) {
        [self performReturn];
        return;
    }
    _confirming = YES;
    UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.windowLevel = UIWindowLevelAlert + 1;
    window.rootViewController = [UIViewController new];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Return to LiveContainer?"
        message:@"This app is running in Standard mode, so it will be closed and LiveContainer will restart automatically. Unsaved changes in the app may be lost.\n\nTip: set this app to Multitasking mode to keep it running while you switch."
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        window.hidden = YES;
        window.windowScene = nil;
        LCGuestReturnController *strongSelf = weakSelf;
        if (strongSelf) strongSelf->_confirming = NO;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Return" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [weakSelf performReturn];
    }]];
    [window makeKeyAndVisible];
    [window.rootViewController presentViewController:alert animated:YES completion:nil];
    objc_setAssociatedObject(alert, "window", window, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)performReturn {
    // Same mechanism upstream uses for "livecontainer-launch?bundle-name=ui".
    [NSUserDefaults.lcUserDefaults setBool:NO forKey:@"LCOpenSideStore"];
    [NSUserDefaults.lcUserDefaults setObject:@"ui" forKey:@"selected"];
    [NSUserDefaults.lcUserDefaults removeObjectForKey:@"selectedContainer"];
    [NSUserDefaults.lcUserDefaults synchronize];
    Class utils = NSClassFromString(@"LCSharedUtils");
    SEL sel = NSSelectorFromString(@"launchToGuestAppWithClassicMode:");
    if (utils && [utils respondsToSelector:sel]) {
        ((BOOL (*)(id, SEL, NSUInteger))objc_msgSend)(utils, sel, 0);
    }
}
@end

__attribute__((constructor))
static void LCGuestReturnInit(void) {
    if (!NSUserDefaults.lcGuestAppId) return;          // not running a guest
    if (NSUserDefaults.isSideStore) return;            // built-in SideStore has its own navigation
    if (!LCGRBool(@"LCSwitchEnabled", YES)) return;
    if (!NSUserDefaults.isLiveProcess && !LCGRBool(@"LCSwitchStandardReturn", YES)) return;
    if ([NSUserDefaults.guestAppInfo[@"LCSwitchDisableOverlay"] boolValue]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[LCGuestReturnController shared] start];
    });
}
