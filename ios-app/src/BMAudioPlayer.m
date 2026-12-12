#import "BMAudioPlayer.h"
#import <stdlib.h>

NSString * const BMAudioPlayerStateChangedNotification = @"BMAudioPlayerStateChangedNotification";

static BMAudioPlayer *gSharedPlayer = nil;

@implementation BMAudioPlayer

+ (BMAudioPlayer *)sharedPlayer {
    if (!gSharedPlayer) {
        gSharedPlayer = [[BMAudioPlayer alloc] init];
    }
    return gSharedPlayer;
}

- (id)init {
    self = [super init];
    if (self) {
        _queue = [[NSMutableArray alloc] init];
        _currentIndex = -1;
        _shuffleEnabled = NO;

        /* Habilitar audio en segundo plano en iOS 4.2.1 */
        AVAudioSession *session = [AVAudioSession sharedInstance];
        [session setCategory:AVAudioSessionCategoryPlayback error:nil];
        [session setActive:YES error:nil];
    }
    return self;
}

- (void)dealloc {
    [_player stop];
    [_player release];
    [_queue release];
    [super dealloc];
}

- (void)postStateChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:BMAudioPlayerStateChangedNotification object:self];
}

- (void)playQueue:(NSArray *)filePaths startIndex:(NSInteger)index {
    [_queue removeAllObjects];
    if (filePaths) {
        [_queue addObjectsFromArray:filePaths];
    }
    if ([_queue count] == 0) {
        [self stop];
        return;
    }
    if (index < 0 || index >= (NSInteger)[_queue count]) {
        index = 0;
    }
    _currentIndex = index;
    [self startCurrentTrack];
}

- (void)startCurrentTrack {
    if (_currentIndex < 0 || _currentIndex >= (NSInteger)[_queue count]) return;
    NSString *path = [_queue objectAtIndex:_currentIndex];

    if (_player) {
        _player.delegate = nil;
        [_player stop];
        [_player release];
        _player = nil;
    }

    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *err = nil;
    _player = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&err];
    if (_player && !err) {
        _player.delegate = self;
        [_player prepareToPlay];
        [_player play];
    } else {
        [_player release];
        _player = nil;
    }
    [self postStateChanged];
}

- (void)togglePlayPause {
    if (!_player) {
        if ([_queue count] > 0) {
            if (_currentIndex < 0) _currentIndex = 0;
            [self startCurrentTrack];
        }
        return;
    }
    if ([_player isPlaying]) {
        [_player pause];
    } else {
        [_player play];
    }
    [self postStateChanged];
}

- (void)playNext {
    NSInteger count = (NSInteger)[_queue count];
    if (count == 0) return;
    if (_shuffleEnabled && count > 1) {
        NSInteger next = _currentIndex;
        for (int tries = 0; tries < 6 && next == _currentIndex; tries++) {
            next = (NSInteger)(arc4random() % (uint32_t)count);
        }
        _currentIndex = next;
    } else {
        _currentIndex = (_currentIndex + 1) % count;
    }
    [self startCurrentTrack];
}

- (void)playPrevious {
    NSInteger count = (NSInteger)[_queue count];
    if (count == 0) return;
    if (_player && [_player currentTime] > 3.0) {
        [_player setCurrentTime:0.0];
        [self postStateChanged];
        return;
    }
    _currentIndex = (_currentIndex - 1 + count) % count;
    [self startCurrentTrack];
}

- (void)stop {
    if (_player) {
        _player.delegate = nil;
        [_player stop];
        [_player release];
        _player = nil;
    }
    _currentIndex = -1;
    [self postStateChanged];
}

- (void)seekToSeconds:(NSTimeInterval)seconds {
    if (!_player) return;
    NSTimeInterval dur = [_player duration];
    if (seconds < 0) seconds = 0;
    if (dur > 0 && seconds > dur) seconds = dur;
    [_player setCurrentTime:seconds];
    [self postStateChanged];
}

- (void)toggleShuffle {
    _shuffleEnabled = !_shuffleEnabled;
    [self postStateChanged];
}

- (BOOL)isPlaying {
    return _player ? [_player isPlaying] : NO;
}

- (BOOL)isShuffleEnabled {
    return _shuffleEnabled;
}

- (NSString *)currentFilePath {
    if (_currentIndex >= 0 && _currentIndex < (NSInteger)[_queue count]) {
        return [_queue objectAtIndex:_currentIndex];
    }
    return nil;
}

- (NSString *)currentTitle {
    NSString *path = [self currentFilePath];
    if (!path) return @"Sin cancion";
    NSString *artist = nil;
    NSString *title = nil;
    [BMAudioPlayer parseFileName:[path lastPathComponent] outArtist:&artist outTitle:&title];
    return title ? title : [path lastPathComponent];
}

- (NSString *)currentArtist {
    NSString *path = [self currentFilePath];
    if (!path) return @"Descarga pistas desde Servidor";
    NSString *artist = nil;
    NSString *title = nil;
    [BMAudioPlayer parseFileName:[path lastPathComponent] outArtist:&artist outTitle:&title];
    return artist ? artist : @"Desconocido";
}

- (NSTimeInterval)currentTime {
    return _player ? [_player currentTime] : 0.0;
}

- (NSTimeInterval)duration {
    return _player ? [_player duration] : 0.0;
}

- (NSInteger)currentIndex {
    return _currentIndex;
}

- (NSInteger)queueCount {
    return (NSInteger)[_queue count];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)player;
    if (flag) {
        [self playNext];
    } else {
        [self postStateChanged];
    }
}

+ (void)parseFileName:(NSString *)fileName outArtist:(NSString **)outArtist outTitle:(NSString **)outTitle {
    NSString *stem = [fileName stringByDeletingPathExtension];
    NSRange sep = [stem rangeOfString:@" - "];
    if (sep.location != NSNotFound) {
        NSString *a = [[stem substringToIndex:sep.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *t = [[stem substringFromIndex:sep.location + 3] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (outArtist) *outArtist = ([a length] > 0) ? a : @"Desconocido";
        if (outTitle) *outTitle = ([t length] > 0) ? t : stem;
    } else {
        if (outArtist) *outArtist = @"Boumusic Offline";
        if (outTitle) *outTitle = stem;
    }
}

@end
