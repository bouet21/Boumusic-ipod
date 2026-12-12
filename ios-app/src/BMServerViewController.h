#import <UIKit/UIKit.h>
#import "BMHttpClient.h"

@interface BMServerSettingsViewController : UIViewController <UITextFieldDelegate> {
    UITextField *_urlField;
    UITextField *_tokenField;
    UILabel *_statusLabel;
    id _onSavedTarget;
    SEL _onSavedAction;
}
- (id)initWithTarget:(id)target action:(SEL)action;
@end

@interface BMServerViewController : UITableViewController <UISearchBarDelegate, BMDownloadProgressDelegate> {
    NSString *_currentPath;
    NSMutableArray *_dirs;
    NSMutableArray *_files;
    UISearchBar *_searchBar;
    UILabel *_statusBanner;
    BOOL _isBusy;
    BOOL _isSearchMode;
    NSString *_activeDownloadName;
}
- (void)loadFolder:(NSString *)path;
@end
