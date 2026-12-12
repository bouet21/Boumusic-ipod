#import <UIKit/UIKit.h>

@interface BMWindow : UIWindow
@end

@interface BMAppDelegate : NSObject <UIApplicationDelegate> {
    BMWindow *_window;
    UITabBarController *_tabController;
}
@end
