#import <UIKit/UIKit.h>

@interface BMLibraryViewController : UITableViewController {
    NSMutableArray *_trackPaths;
    UILabel *_headerLabel;
}
- (void)reloadLocalLibrary;
@end
