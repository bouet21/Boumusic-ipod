#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

extern NSString * const BMAudioPlayerStateChangedNotification;

@interface BMAudioPlayer : NSObject <AVAudioPlayerDelegate> {
    AVAudioPlayer *_player;
    NSMutableArray *_queue; /* NSString paths */
    NSInteger _currentIndex;
    BOOL _shuffleEnabled;
}

+ (BMAudioPlayer *)sharedPlayer;

- (void)playQueue:(NSArray *)filePaths startIndex:(NSInteger)index;
- (void)togglePlayPause;
- (void)playNext;
- (void)playPrevious;
- (void)stop;
- (void)seekToSeconds:(NSTimeInterval)seconds;
- (void)toggleShuffle;

- (BOOL)isPlaying;
- (BOOL)isShuffleEnabled;
- (NSString *)currentFilePath;
- (NSString *)currentTitle;
- (NSString *)currentArtist;
- (NSTimeInterval)currentTime;
- (NSTimeInterval)duration;
- (NSInteger)currentIndex;
- (NSInteger)queueCount;

+ (void)parseFileName:(NSString *)fileName outArtist:(NSString **)outArtist outTitle:(NSString **)outTitle;

@end
