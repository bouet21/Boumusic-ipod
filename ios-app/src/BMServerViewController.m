#import "BMServerViewController.h"
#import "BMJsonParser.h"

/* =========================================================================
 * Pantalla de Ajustes del Servidor (Tailscale Funnel HTTPS o LAN HTTP)
 * ========================================================================= */
@implementation BMServerSettingsViewController

- (id)initWithTarget:(id)target action:(SEL)action {
    self = [super init];
    if (self) {
        self.title = @"Servidor Funnel";
        _onSavedTarget = target;
        _onSavedAction = action;
    }
    return self;
}

- (void)dealloc {
    [_urlField release];
    [_tokenField release];
    [_statusLabel release];
    [super dealloc];
}

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 416)];
    v.backgroundColor = [UIColor colorWithRed:0.06f green:0.07f blue:0.10f alpha:1.0f];
    self.view = v;
    [v release];

    UILabel *lbl1 = [[UILabel alloc] initWithFrame:CGRectMake(16, 16, 288, 20)];
    lbl1.text = @"URL de Tailscale Funnel o LAN:";
    lbl1.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    lbl1.backgroundColor = [UIColor clearColor];
    lbl1.font = [UIFont boldSystemFontOfSize:13.0f];
    [self.view addSubview:lbl1];
    [lbl1 release];

    _urlField = [[UITextField alloc] initWithFrame:CGRectMake(16, 40, 288, 34)];
    _urlField.borderStyle = UITextBorderStyleRoundedRect;
    _urlField.placeholder = @"https://tu-pc.tailnet.ts.net";
    _urlField.text = [BMHttpClient savedServerUrl];
    _urlField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _urlField.autocorrectionType = UITextAutocorrectionTypeNo;
    _urlField.keyboardType = UIKeyboardTypeURL;
    _urlField.returnKeyType = UIReturnKeyNext;
    _urlField.delegate = self;
    [self.view addSubview:_urlField];

    UILabel *lbl2 = [[UILabel alloc] initWithFrame:CGRectMake(16, 86, 288, 20)];
    lbl2.text = @"Token secreto (opcional en LAN):";
    lbl2.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    lbl2.backgroundColor = [UIColor clearColor];
    lbl2.font = [UIFont boldSystemFontOfSize:13.0f];
    [self.view addSubview:lbl2];
    [lbl2 release];

    _tokenField = [[UITextField alloc] initWithFrame:CGRectMake(16, 110, 288, 34)];
    _tokenField.borderStyle = UITextBorderStyleRoundedRect;
    _tokenField.placeholder = @"Tu clave del servidor";
    _tokenField.text = [BMHttpClient savedAuthToken];
    _tokenField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _tokenField.autocorrectionType = UITextAutocorrectionTypeNo;
    _tokenField.secureTextEntry = YES;
    _tokenField.returnKeyType = UIReturnKeyDone;
    _tokenField.delegate = self;
    [self.view addSubview:_tokenField];

    UIButton *testBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    testBtn.frame = CGRectMake(16, 160, 138, 38);
    [testBtn setTitle:@"Probar Ping" forState:UIControlStateNormal];
    [testBtn addTarget:self action:@selector(testConnection) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:testBtn];

    UIButton *saveBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    saveBtn.frame = CGRectMake(166, 160, 138, 38);
    [saveBtn setTitle:@"Guardar" forState:UIControlStateNormal];
    [saveBtn addTarget:self action:@selector(saveAndClose) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:saveBtn];

    _statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 210, 288, 70)];
    _statusLabel.backgroundColor = [UIColor clearColor];
    _statusLabel.textColor = [UIColor lightGrayColor];
    _statusLabel.font = [UIFont systemFontOfSize:12.0f];
    _statusLabel.numberOfLines = 4;
    _statusLabel.text = @"Soporta HTTPS TLS 1.2 (mbedTLS) para Tailscale Funnel (https://...ts.net) y HTTP local (http://192.168.1.x:8765).";
    [self.view addSubview:_statusLabel];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationController.navigationBar.barStyle = UIBarStyleBlack;
    UIBarButtonItem *closeBtn = [[UIBarButtonItem alloc] initWithTitle:@"Cerrar"
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(closeModal)];
    self.navigationItem.leftBarButtonItem = closeBtn;
    [closeBtn release];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == _urlField) {
        [_tokenField becomeFirstResponder];
    } else {
        [textField resignFirstResponder];
    }
    return YES;
}

- (void)closeModal {
    [self dismissModalViewControllerAnimated:YES];
}

- (void)saveAndClose {
    [BMHttpClient saveServerUrl:_urlField.text];
    [BMHttpClient saveAuthToken:_tokenField.text];
    if (_onSavedTarget && _onSavedAction && [_onSavedTarget respondsToSelector:_onSavedAction]) {
        [_onSavedTarget performSelector:_onSavedAction];
    }
    [self dismissModalViewControllerAnimated:YES];
}

- (void)testConnection {
    [_urlField resignFirstResponder];
    [_tokenField resignFirstResponder];
    [BMHttpClient saveServerUrl:_urlField.text];
    [BMHttpClient saveAuthToken:_tokenField.text];
    _statusLabel.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    _statusLabel.text = @"Conectando (TLS 1.2 / HTTP)...";
    [self performSelectorInBackground:@selector(bgPing) withObject:nil];
}

- (void)bgPing {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int status = 0;
    NSString *err = nil;
    NSData *data = [BMHttpClient getPath:@"/api/ping" statusCode:&status error:&err];
    NSString *msg = nil;
    if (data) {
        NSDictionary *json = [BMJsonParser parseData:data];
        NSNumber *tracks = [json objectForKey:@"tracks"];
        msg = [NSString stringWithFormat:@"OK: Conectado (%d canciones en servidor)", tracks ? [tracks intValue] : 0];
    } else {
        msg = err ? [NSString stringWithFormat:@"ERROR: %@", err] : @"ERROR: Sin respuesta";
    }
    [self performSelectorOnMainThread:@selector(onPingResult:) withObject:msg waitUntilDone:NO];
    [pool release];
}

- (void)onPingResult:(NSString *)msg {
    _statusLabel.textColor = [msg hasPrefix:@"OK:"]
        ? [UIColor colorWithRed:0.0f green:0.92f blue:0.50f alpha:1.0f]
        : [UIColor colorWithRed:1.0f green:0.42f blue:0.42f alpha:1.0f];
    _statusLabel.text = msg;
}

@end

/* =========================================================================
 * Explorador de Servidor (Tailscale Funnel / LAN) + Descarga Offline al iPod
 * ========================================================================= */
@implementation BMServerViewController

- (id)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"Servidor";
        _currentPath = [@"" retain];
        _dirs = [[NSMutableArray alloc] init];
        _files = [[NSMutableArray alloc] init];
        _isBusy = NO;
        _isSearchMode = NO;
    }
    return self;
}

- (void)dealloc {
    [_currentPath release];
    [_dirs release];
    [_files release];
    [_searchBar release];
    [_statusBanner release];
    [_activeDownloadName release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationController.navigationBar.barStyle = UIBarStyleBlack;
    self.tableView.backgroundColor = [UIColor colorWithRed:0.05f green:0.06f blue:0.09f alpha:1.0f];
    self.tableView.separatorColor = [UIColor colorWithRed:0.16f green:0.19f blue:0.25f alpha:1.0f];

    UIBarButtonItem *settingsBtn = [[UIBarButtonItem alloc] initWithTitle:@"Ajustes"
                                                                    style:UIBarButtonItemStyleBordered
                                                                   target:self
                                                                   action:@selector(openSettings)];
    self.navigationItem.leftBarButtonItem = settingsBtn;
    [settingsBtn release];

    UIBarButtonItem *dlAllBtn = [[UIBarButtonItem alloc] initWithTitle:@"Bajar todo"
                                                                 style:UIBarButtonItemStyleDone
                                                                target:self
                                                                action:@selector(downloadCurrentFolder)];
    self.navigationItem.rightBarButtonItem = dlAllBtn;
    [dlAllBtn release];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 74)];
    header.backgroundColor = [UIColor colorWithRed:0.08f green:0.09f blue:0.13f alpha:1.0f];

    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    _searchBar.barStyle = UIBarStyleBlack;
    _searchBar.placeholder = @"Buscar en el servidor...";
    _searchBar.delegate = self;
    [header addSubview:_searchBar];

    _statusBanner = [[UILabel alloc] initWithFrame:CGRectMake(8, 46, 304, 24)];
    _statusBanner.backgroundColor = [UIColor clearColor];
    _statusBanner.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
    _statusBanner.font = [UIFont boldSystemFontOfSize:11.0f];
    _statusBanner.text = @"Pulsa Ajustes para configurar Tailscale Funnel";
    [header addSubview:_statusBanner];

    self.tableView.tableHeaderView = header;
    [header release];

    if ([[BMHttpClient savedServerUrl] length] > 0) {
        [self loadFolder:@""];
    }
}

- (void)openSettings {
    BMServerSettingsViewController *vc = [[BMServerSettingsViewController alloc] initWithTarget:self action:@selector(reloadRoot)];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentModalViewController:nav animated:YES];
    [nav release];
    [vc release];
}

- (void)reloadRoot {
    _isSearchMode = NO;
    _searchBar.text = @"";
    [self loadFolder:@""];
}

- (void)loadFolder:(NSString *)path {
    if (_isBusy) return;
    _isBusy = YES;
    _isSearchMode = NO;
    NSString *p = path ? path : @"";
    _statusBanner.text = ([p length] == 0) ? @"Cargando raiz..." : [NSString stringWithFormat:@"Cargando /%@...", p];
    [self performSelectorInBackground:@selector(bgLoadFolder:) withObject:p];
}

- (void)bgLoadFolder:(NSString *)path {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *api = ([path length] == 0)
        ? @"/api/list"
        : [NSString stringWithFormat:@"/api/list?path=%@", [BMHttpClient urlEncode:path]];
    int status = 0;
    NSString *err = nil;
    NSData *data = [BMHttpClient getPath:api statusCode:&status error:&err];
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    [res setObject:path forKey:@"path"];
    if (data) {
        id parsed = [BMJsonParser parseData:data];
        if ([parsed isKindOfClass:[NSDictionary class]]) {
            [res setObject:parsed forKey:@"json"];
        } else {
            [res setObject:@"Respuesta JSON invalida" forKey:@"error"];
        }
    } else {
        [res setObject:(err ? err : @"Error de red") forKey:@"error"];
    }
    [self performSelectorOnMainThread:@selector(onFolderLoaded:) withObject:res waitUntilDone:NO];
    [pool release];
}

- (void)onFolderLoaded:(NSDictionary *)res {
    _isBusy = NO;
    NSString *err = [res objectForKey:@"error"];
    if (err) {
        _statusBanner.text = err;
        return;
    }
    NSDictionary *json = [res objectForKey:@"json"];
    [_currentPath release];
    _currentPath = [[res objectForKey:@"path"] retain];

    [_dirs removeAllObjects];
    [_files removeAllObjects];
    NSArray *d = [json objectForKey:@"dirs"];
    NSArray *f = [json objectForKey:@"files"];
    if ([d isKindOfClass:[NSArray class]]) [_dirs addObjectsFromArray:d];
    if ([f isKindOfClass:[NSArray class]]) [_files addObjectsFromArray:f];

    NSString *shown = ([_currentPath length] == 0) ? @"/" : [NSString stringWithFormat:@"/%@", _currentPath];
    _statusBanner.text = [NSString stringWithFormat:@"%@ (%d carpetas, %d pistas)", shown, (int)[_dirs count], (int)[_files count]];
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    NSString *q = [searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([q length] == 0) {
        [self loadFolder:_currentPath];
        return;
    }
    if (_isBusy) return;
    _isBusy = YES;
    _isSearchMode = YES;
    _statusBanner.text = [NSString stringWithFormat:@"Buscando '%@'...", q];
    [self performSelectorInBackground:@selector(bgSearch:) withObject:q];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    searchBar.text = @"";
    [searchBar resignFirstResponder];
    [self loadFolder:_currentPath];
}

- (void)bgSearch:(NSString *)q {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *api = [NSString stringWithFormat:@"/api/search?q=%@", [BMHttpClient urlEncode:q]];
    int status = 0;
    NSString *err = nil;
    NSData *data = [BMHttpClient getPath:api statusCode:&status error:&err];
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    if (data) {
        id parsed = [BMJsonParser parseData:data];
        if ([parsed isKindOfClass:[NSDictionary class]]) {
            [res setObject:parsed forKey:@"json"];
        } else {
            [res setObject:@"Error leyendo resultados" forKey:@"error"];
        }
    } else {
        [res setObject:(err ? err : @"Error de busqueda") forKey:@"error"];
    }
    [self performSelectorOnMainThread:@selector(onSearchLoaded:) withObject:res waitUntilDone:NO];
    [pool release];
}

- (void)onSearchLoaded:(NSDictionary *)res {
    _isBusy = NO;
    NSString *err = [res objectForKey:@"error"];
    if (err) {
        _statusBanner.text = err;
        return;
    }
    NSDictionary *json = [res objectForKey:@"json"];
    [_dirs removeAllObjects];
    [_files removeAllObjects];
    NSArray *f = [json objectForKey:@"files"];
    if ([f isKindOfClass:[NSArray class]]) [_files addObjectsFromArray:f];
    _statusBanner.text = [NSString stringWithFormat:@"Resultados: %d canciones (toca para bajar)", (int)[_files count]];
    [self.tableView reloadData];
}

- (BOOL)isLocalFilePresent:(NSString *)fileName {
    NSString *dest = [[BMHttpClient musicDirectoryPath] stringByAppendingPathComponent:fileName];
    return [[NSFileManager defaultManager] fileExistsAtPath:dest];
}

- (void)downloadSingleTrack:(NSDictionary *)fileDict {
    if (_isBusy) return;
    _isBusy = YES;
    NSArray *batch = [NSArray arrayWithObject:fileDict];
    [self performSelectorInBackground:@selector(bgDownloadBatch:) withObject:batch];
}

- (void)downloadCurrentFolder {
    if (_isBusy || [_files count] == 0) return;
    _isBusy = YES;
    NSArray *batch = [NSArray arrayWithArray:_files];
    [self performSelectorInBackground:@selector(bgDownloadBatch:) withObject:batch];
}

- (void)bgDownloadBatch:(NSArray *)batch {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int okCount = 0;
    int failCount = 0;
    NSString *lastErr = nil;
    NSString *musicDir = [BMHttpClient musicDirectoryPath];

    for (NSUInteger i = 0; i < [batch count]; i++) {
        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        NSDictionary *f = [batch objectAtIndex:i];
        NSString *name = [f objectForKey:@"name"];
        NSString *relPath = [f objectForKey:@"path"];
        NSString *dest = [musicDir stringByAppendingPathComponent:name];

        if ([[NSFileManager defaultManager] fileExistsAtPath:dest]) {
            okCount++;
            [inner release];
            continue;
        }

        [_activeDownloadName release];
        _activeDownloadName = [[NSString stringWithFormat:@"(%d/%d) %@", (int)(i + 1), (int)[batch count], name] retain];
        [self performSelectorOnMainThread:@selector(updateStatusText:)
                               withObject:[NSString stringWithFormat:@"Bajando %@...", _activeDownloadName]
                            waitUntilDone:NO];

        NSString *api = [NSString stringWithFormat:@"/api/download?path=%@", [BMHttpClient urlEncode:relPath]];
        NSString *err = nil;
        BOOL ok = [BMHttpClient downloadApiPath:api toFilePath:dest delegate:self error:&err];
        if (ok) {
            okCount++;
        } else {
            failCount++;
            [lastErr release];
            lastErr = [err retain];
        }
        [inner release];
    }

    NSString *summary = (failCount == 0)
        ? [NSString stringWithFormat:@"Listo: %d descargadas a Biblioteca", okCount]
        : [NSString stringWithFormat:@"%d OK, %d error (%@)", okCount, failCount, lastErr ? lastErr : @"red"];
    [lastErr release];
    [self performSelectorOnMainThread:@selector(onDownloadFinished:) withObject:summary waitUntilDone:NO];
    [pool release];
}

- (void)downloadProgressBytes:(long long)downloaded totalBytes:(long long)total {
    NSString *txt;
    if (total > 0) {
        int pct = (int)((downloaded * 100LL) / total);
        txt = [NSString stringWithFormat:@"%d%% %@", pct, _activeDownloadName ? _activeDownloadName : @""];
    } else {
        double mb = (double)downloaded / (1024.0 * 1024.0);
        txt = [NSString stringWithFormat:@"%.1f MB %@", mb, _activeDownloadName ? _activeDownloadName : @""];
    }
    [self performSelectorOnMainThread:@selector(updateStatusText:) withObject:txt waitUntilDone:NO];
}

- (void)updateStatusText:(NSString *)txt {
    _statusBanner.text = txt;
}

- (void)onDownloadFinished:(NSString *)summary {
    _isBusy = NO;
    _statusBanner.text = summary;
    [self.tableView reloadData];
}

- (BOOL)hasParentRow {
    return (!_isSearchMode && [_currentPath length] > 0);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return ([self hasParentRow] ? 1 : 0) + (NSInteger)[_dirs count] + (NSInteger)[_files count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"BMSrvCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId] autorelease];
        cell.selectionStyle = UITableViewCellSelectionStyleGray;
        cell.textLabel.font = [UIFont boldSystemFontOfSize:14.0f];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:11.0f];
    }
    cell.backgroundColor = [UIColor colorWithRed:0.05f green:0.06f blue:0.09f alpha:1.0f];

    NSInteger row = indexPath.row;
    if ([self hasParentRow]) {
        if (row == 0) {
            cell.textLabel.text = @".. (Volver atras)";
            cell.textLabel.textColor = [UIColor colorWithRed:0.0f green:0.96f blue:0.83f alpha:1.0f];
            cell.detailTextLabel.text = @"Subir una carpeta";
            cell.detailTextLabel.textColor = [UIColor grayColor];
            cell.accessoryType = UITableViewCellAccessoryNone;
            return cell;
        }
        row--;
    }

    if (row < (NSInteger)[_dirs count]) {
        NSDictionary *d = [_dirs objectAtIndex:row];
        cell.textLabel.text = [NSString stringWithFormat:@"[DIR] %@", [d objectForKey:@"name"]];
        cell.textLabel.textColor = [UIColor colorWithRed:0.75f green:0.55f blue:1.0f alpha:1.0f];
        cell.detailTextLabel.text = @"Carpeta";
        cell.detailTextLabel.textColor = [UIColor grayColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    NSDictionary *f = [_files objectAtIndex:(row - [_dirs count])];
    NSString *name = [f objectForKey:@"name"];
    NSString *title = [f objectForKey:@"title"];
    NSString *artist = [f objectForKey:@"artist"];
    double mb = [[f objectForKey:@"size"] doubleValue] / (1024.0 * 1024.0);
    BOOL alreadyLocal = [self isLocalFilePresent:name];

    cell.textLabel.text = title ? title : name;
    cell.textLabel.textColor = alreadyLocal
        ? [UIColor colorWithRed:0.0f green:0.92f blue:0.50f alpha:1.0f]
        : [UIColor whiteColor];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ - %.1f MB%@",
                                 artist ? artist : @"",
                                 mb,
                                 alreadyLocal ? @" [EN IPOD]" : @" (toca para bajar)"];
    cell.detailTextLabel.textColor = [UIColor colorWithRed:0.65f green:0.70f blue:0.78f alpha:1.0f];
    cell.accessoryType = alreadyLocal ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [_searchBar resignFirstResponder];

    NSInteger row = indexPath.row;
    if ([self hasParentRow]) {
        if (row == 0) {
            NSString *parent = [_currentPath stringByDeletingLastPathComponent];
            [self loadFolder:parent];
            return;
        }
        row--;
    }

    if (row < (NSInteger)[_dirs count]) {
        NSDictionary *d = [_dirs objectAtIndex:row];
        [self loadFolder:[d objectForKey:@"path"]];
        return;
    }

    NSDictionary *f = [_files objectAtIndex:(row - [_dirs count])];
    [self downloadSingleTrack:f];
}

@end
