#import "BMLibraryViewController.h"
#import "BMAudioPlayer.h"
#import "BMHttpClient.h"

@implementation BMLibraryViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"Biblioteca";
        _trackPaths = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_trackPaths release];
    [_headerLabel release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationController.navigationBar.barStyle = UIBarStyleBlack;
    self.tableView.backgroundColor = [UIColor colorWithRed:0.05f green:0.06f blue:0.09f alpha:1.0f];
    self.tableView.separatorColor = [UIColor colorWithRed:0.16f green:0.19f blue:0.25f alpha:1.0f];

    UIBarButtonItem *refreshBtn = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                                                target:self
                                                                                action:@selector(reloadLocalLibrary)];
    self.navigationItem.rightBarButtonItem = refreshBtn;
    [refreshBtn release];

    UIBarButtonItem *shuffleBtn = [[UIBarButtonItem alloc] initWithTitle:@"Aleatorio"
                                                                   style:UIBarButtonItemStyleBordered
                                                                  target:self
                                                                  action:@selector(playAllShuffled)];
    self.navigationItem.leftBarButtonItem = shuffleBtn;
    [shuffleBtn release];

    _headerLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 320, 30)];
    _headerLabel.backgroundColor = [UIColor colorWithRed:0.09f green:0.10f blue:0.14f alpha:1.0f];
    _headerLabel.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    _headerLabel.font = [UIFont boldSystemFontOfSize:12.0f];
    _headerLabel.textAlignment = UITextAlignmentCenter;
    self.tableView.tableHeaderView = _headerLabel;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onPlayerStateChanged)
                                                 name:BMAudioPlayerStateChangedNotification
                                               object:nil];

    [self reloadLocalLibrary];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadLocalLibrary];
}

- (void)onPlayerStateChanged {
    [self.tableView reloadData];
}

- (void)playAllShuffled {
    if ([_trackPaths count] == 0) return;
    BMAudioPlayer *player = [BMAudioPlayer sharedPlayer];
    if (![player isShuffleEnabled]) {
        [player toggleShuffle];
    }
    [player playQueue:_trackPaths startIndex:0];
    self.tabBarController.selectedIndex = 2;
}

- (void)reloadLocalLibrary {
    [_trackPaths removeAllObjects];
    NSString *dir = [BMHttpClient musicDirectoryPath];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *items = [fm contentsOfDirectoryAtPath:dir error:nil];

    NSSet *allowed = [NSSet setWithObjects:@"mp3", @"m4a", @"aac", @"wav", @"aif", @"aiff", @"caf", nil];
    unsigned long long totalBytes = 0;

    NSArray *sorted = [items sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    for (NSUInteger i = 0; i < [sorted count]; i++) {
        NSString *name = [sorted objectAtIndex:i];
        NSString *ext = [[name pathExtension] lowercaseString];
        if ([allowed containsObject:ext]) {
            NSString *full = [dir stringByAppendingPathComponent:name];
            NSDictionary *attrs = [fm attributesOfItemAtPath:full error:nil];
            totalBytes += [[attrs objectForKey:NSFileSize] unsignedLongLongValue];
            [_trackPaths addObject:full];
        }
    }

    double mb = (double)totalBytes / (1024.0 * 1024.0);
    if ([_trackPaths count] == 0) {
        _headerLabel.text = @"0 canciones — Ve a Servidor para bajar musica";
    } else {
        _headerLabel.text = [NSString stringWithFormat:@"%d canciones offline (%.1f MB)", (int)[_trackPaths count], mb];
    }
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return (NSInteger)[_trackPaths count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"BMLibCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId] autorelease];
        cell.selectionStyle = UITableViewCellSelectionStyleGray;
        cell.textLabel.font = [UIFont boldSystemFontOfSize:14.0f];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:11.0f];
    }

    NSString *fullPath = [_trackPaths objectAtIndex:indexPath.row];
    NSString *artist = nil;
    NSString *title = nil;
    [BMAudioPlayer parseFileName:[fullPath lastPathComponent] outArtist:&artist outTitle:&title];

    BOOL isCurrent = [[[BMAudioPlayer sharedPlayer] currentFilePath] isEqualToString:fullPath];
    cell.textLabel.text = isCurrent ? [NSString stringWithFormat:@"> %@", title] : title;
    cell.textLabel.textColor = isCurrent
        ? [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f]
        : [UIColor whiteColor];
    cell.detailTextLabel.text = artist;
    cell.detailTextLabel.textColor = [UIColor colorWithRed:0.65f green:0.70f blue:0.78f alpha:1.0f];
    cell.backgroundColor = [UIColor colorWithRed:0.05f green:0.06f blue:0.09f alpha:1.0f];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[BMAudioPlayer sharedPlayer] playQueue:_trackPaths startIndex:indexPath.row];
    self.tabBarController.selectedIndex = 2;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView; (void)indexPath;
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        NSString *path = [_trackPaths objectAtIndex:indexPath.row];
        if ([[[BMAudioPlayer sharedPlayer] currentFilePath] isEqualToString:path]) {
            [[BMAudioPlayer sharedPlayer] stop];
        }
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        [self reloadLocalLibrary];
    }
}

@end
