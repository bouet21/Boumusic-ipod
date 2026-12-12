#import <UIKit/UIKit.h>

@interface BMPlayerViewController : UIViewController {
    UILabel *_titleLabel;
    UILabel *_artistLabel;
    UILabel *_queueLabel;
    UILabel *_elapsedLabel;
    UILabel *_durationLabel;
    UISlider *_progressSlider;
    UIButton *_playButton;
    UIButton *_shuffleButton;
    NSTimer *_timer;
    BOOL _isDragging;
}
@end
