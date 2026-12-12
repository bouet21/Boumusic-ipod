#import "BMAppDelegate.h"
#import "BMAudioPlayer.h"
#import "BMLibraryViewController.h"
#import "BMServerViewController.h"
#import "BMPlayerViewController.h"

@implementation BMWindow

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    if (event.type == UIEventTypeRemoteControl) {
        BMAudioPlayer *p = [BMAudioPlayer sharedPlayer];
        switch (event.subtype) {
            case UIEventSubtypeRemoteControlPlay:
            case UIEventSubtypeRemoteControlPause:
            case UIEventSubtypeRemoteControlTogglePlayPause:
                [p togglePlayPause];
                break;
            case UIEventSubtypeRemoteControlNextTrack:
                [p playNext];
                break;
            case UIEventSubtypeRemoteControlPreviousTrack:
                [p playPrevious];
                break;
            default:
                break;
        }
    }
}

@end

@implementation BMAppDelegate

- (void)dealloc {
    [_tabController release];
    [_window release];
    [super dealloc];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)launchOptions;
    [application setStatusBarStyle:UIStatusBarStyleBlackOpaque];

    _window = [[BMWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _window.backgroundColor = [UIColor blackColor];

    BMLibraryViewController *libVC = [[BMLibraryViewController alloc] init];
    UINavigationController *libNav = [[UINavigationController alloc] initWithRootViewController:libVC];
    libNav.tabBarItem = [[[UITabBarItem alloc] initWithTitle:@"Biblioteca" image:nil tag:0] autorelease];
    [libVC release];

    BMServerViewController *srvVC = [[BMServerViewController alloc] init];
    UINavigationController *srvNav = [[UINavigationController alloc] initWithRootViewController:srvVC];
    srvNav.tabBarItem = [[[UITabBarItem alloc] initWithTitle:@"Servidor" image:nil tag:1] autorelease];
    [srvVC release];

    BMPlayerViewController *playerVC = [[BMPlayerViewController alloc] init];
    playerVC.tabBarItem = [[[UITabBarItem alloc] initWithTitle:@"Reproductor" image:nil tag:2] autorelease];

    _tabController = [[UITabBarController alloc] init];
    _tabController.viewControllers = [NSArray arrayWithObjects:libNav, srvNav, playerVC, nil];
    [libNav release];
    [srvNav release];
    [playerVC release];

    [_window addSubview:_tabController.view];
    [_window makeKeyAndVisible];
    [_window becomeFirstResponder];

    if ([application respondsToSelector:@selector(beginReceivingRemoteControlEvents)]) {
        [application beginReceivingRemoteControlEvents];
    }

    return YES;
}

@end
