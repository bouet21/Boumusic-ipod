#import "BMPlayerViewController.h"
#import "BMAudioPlayer.h"

@implementation BMPlayerViewController

- (id)init {
    self = [super init];
    if (self) {
        self.title = @"Reproductor";
        _isDragging = NO;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_timer invalidate];
    [_titleLabel release];
    [_artistLabel release];
    [_queueLabel release];
    [_elapsedLabel release];
    [_durationLabel release];
    [_progressSlider release];
    [_playButton release];
    [_shuffleButton release];
    [super dealloc];
}

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 411)];
    v.backgroundColor = [UIColor colorWithRed:0.05f green:0.06f blue:0.09f alpha:1.0f];
    self.view = v;
    [v release];

    UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(16, 18, 288, 22)];
    brand.text = @"BOUMUSIC LITE - iPOD 2G";
    brand.textAlignment = UITextAlignmentCenter;
    brand.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    brand.backgroundColor = [UIColor clearColor];
    brand.font = [UIFont boldSystemFontOfSize:12.0f];
    [self.view addSubview:brand];
    [brand release];

    UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(95, 52, 130, 110)];
    badge.backgroundColor = [UIColor colorWithRed:0.12f green:0.14f blue:0.20f alpha:1.0f];
    UILabel *note = [[UILabel alloc] initWithFrame:CGRectMake(0, 22, 130, 66)];
    note.text = @"♪";
    note.textAlignment = UITextAlignmentCenter;
    note.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    note.backgroundColor = [UIColor clearColor];
    note.font = [UIFont boldSystemFontOfSize:52.0f];
    [badge addSubview:note];
    [note release];
    [self.view addSubview:badge];
    [badge release];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 176, 288, 26)];
    _titleLabel.textAlignment = UITextAlignmentCenter;
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.font = [UIFont boldSystemFontOfSize:17.0f];
    [self.view addSubview:_titleLabel];

    _artistLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 204, 288, 20)];
    _artistLabel.textAlignment = UITextAlignmentCenter;
    _artistLabel.textColor = [UIColor colorWithRed:0.65f green:0.70f blue:0.78f alpha:1.0f];
    _artistLabel.backgroundColor = [UIColor clearColor];
    _artistLabel.font = [UIFont systemFontOfSize:13.0f];
    [self.view addSubview:_artistLabel];

    _queueLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 226, 288, 18)];
    _queueLabel.textAlignment = UITextAlignmentCenter;
    _queueLabel.textColor = [UIColor colorWithRed:0.55f green:0.45f blue:0.95f alpha:1.0f];
    _queueLabel.backgroundColor = [UIColor clearColor];
    _queueLabel.font = [UIFont systemFontOfSize:11.0f];
    [self.view addSubview:_queueLabel];

    _progressSlider = [[UISlider alloc] initWithFrame:CGRectMake(20, 254, 280, 24)];
    _progressSlider.minimumValue = 0.0f;
    _progressSlider.maximumValue = 1.0f;
    [_progressSlider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [_progressSlider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [self.view addSubview:_progressSlider];

    _elapsedLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 278, 80, 18)];
    _elapsedLabel.textColor = [UIColor lightGrayColor];
    _elapsedLabel.backgroundColor = [UIColor clearColor];
    _elapsedLabel.font = [UIFont systemFontOfSize:11.0f];
    [self.view addSubview:_elapsedLabel];

    _durationLabel = [[UILabel alloc] initWithFrame:CGRectMake(220, 278, 80, 18)];
    _durationLabel.textAlignment = UITextAlignmentRight;
    _durationLabel.textColor = [UIColor lightGrayColor];
    _durationLabel.backgroundColor = [UIColor clearColor];
    _durationLabel.font = [UIFont systemFontOfSize:11.0f];
    [self.view addSubview:_durationLabel];

    UIButton *prevBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    prevBtn.frame = CGRectMake(20, 310, 68, 42);
    [prevBtn setTitle:@"|<<" forState:UIControlStateNormal];
    [prevBtn addTarget:self action:@selector(onPrev) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:prevBtn];

    _playButton = [[UIButton buttonWithType:UIButtonTypeRoundedRect] retain];
    _playButton.frame = CGRectMake(100, 306, 120, 50);
    [_playButton setTitle:@"PLAY" forState:UIControlStateNormal];
    [_playButton addTarget:self action:@selector(onPlayPause) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_playButton];

    UIButton *nextBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    nextBtn.frame = CGRectMake(232, 310, 68, 42);
    [nextBtn setTitle:@">>|" forState:UIControlStateNormal];
    [nextBtn addTarget:self action:@selector(onNext) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:nextBtn];

    _shuffleButton = [[UIButton buttonWithType:UIButtonTypeRoundedRect] retain];
    _shuffleButton.frame = CGRectMake(95, 364, 130, 32);
    [_shuffleButton setTitle:@"Aleatorio: OFF" forState:UIControlStateNormal];
    [_shuffleButton addTarget:self action:@selector(onShuffle) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_shuffleButton];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshUI)
                                                 name:BMAudioPlayerStateChangedNotification
                                               object:nil];
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                              target:self
                                            selector:@selector(refreshProgress)
                                            userInfo:nil
                                             repeats:YES];
    [self refreshUI];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshUI];
}

- (NSString *)formatSec:(NSTimeInterval)sec {
    int s = (int)sec;
    if (s < 0) s = 0;
    return [NSString stringWithFormat:@"%02d:%02d", s / 60, s % 60];
}

- (void)refreshUI {
    BMAudioPlayer *p = [BMAudioPlayer sharedPlayer];
    _titleLabel.text = [p currentTitle];
    _artistLabel.text = [p currentArtist];
    if ([p queueCount] > 0 && [p currentIndex] >= 0) {
        _queueLabel.text = [NSString stringWithFormat:@"Pista %d de %d", (int)([p currentIndex] + 1), (int)[p queueCount]];
    } else {
        _queueLabel.text = @"Modo Offline (AVAudioPlayer Hardware)";
    }
    [_playButton setTitle:([p isPlaying] ? @"PAUSA" : @"PLAY") forState:UIControlStateNormal];
    [_shuffleButton setTitle:([p isShuffleEnabled] ? @"Aleatorio: ON" : @"Aleatorio: OFF") forState:UIControlStateNormal];
    [self refreshProgress];
}

- (void)refreshProgress {
    BMAudioPlayer *p = [BMAudioPlayer sharedPlayer];
    NSTimeInterval cur = [p currentTime];
    NSTimeInterval dur = [p duration];
    _elapsedLabel.text = [self formatSec:cur];
    _durationLabel.text = [self formatSec:dur];
    if (!_isDragging) {
        _progressSlider.maximumValue = (dur > 1.0) ? (float)dur : 1.0f;
        _progressSlider.value = (dur > 0.0) ? (float)cur : 0.0f;
    }
}

- (void)sliderTouchDown {
    _isDragging = YES;
}

- (void)sliderTouchUp {
    _isDragging = NO;
    [[BMAudioPlayer sharedPlayer] seekToSeconds:(NSTimeInterval)_progressSlider.value];
}

- (void)onPlayPause {
    [[BMAudioPlayer sharedPlayer] togglePlayPause];
}

- (void)onPrev {
    [[BMAudioPlayer sharedPlayer] playPrevious];
}

- (void)onNext {
    [[BMAudioPlayer sharedPlayer] playNext];
}

- (void)onShuffle {
    [[BMAudioPlayer sharedPlayer] toggleShuffle];
}

@end
