// CGAppListViewController.m - xem phần .h. Danh sách app lấy qua
// LSApplicationWorkspace (API riêng, mọi lời gọi đều có guard respondsToSelector;
// không đọc được thì trang hiện lời giải thích thay vì danh sách trống im lặng).
#import "CGAppListViewController.h"
#import "CGAppUtil.h"
#import "CGTheme.h"
#import <objc/message.h>

@interface CGAppListViewController ()
@property (nonatomic, strong) NSArray *apps;   // mảng dict {bid, name}
@property (nonatomic, assign) BOOL listOK;
@end

@implementation CGAppListViewController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Chỉnh riêng từng app";
    [self loadApps];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [CGTheme applyToTableView:self.tableView];
    [self.tableView reloadData];
}

// Danh sách trắng khoá cứng — trùng khớp với CGHardWhitelisted trong tweak.
- (NSArray *)hardBids {
    return @[@"com.apple.mobilephone", @"com.apple.MobileSMS", @"vn.com.vng.zingalo",
             @"com.facebook.Messenger", @"com.apple.mobiletimer", @"com.apple.findmy"];
}
- (NSArray *)hardNames {
    return @[@"Điện thoại", @"Tin nhắn", @"Zalo", @"Messenger", @"Đồng hồ (Báo thức)", @"Tìm iPhone"];
}

- (id)proxyForBid:(NSString *)bid {
    Class ws = objc_getClass("LSApplicationWorkspace");
    if (!ws || ![ws respondsToSelector:@selector(defaultWorkspace)]) return nil;
    id def = ((id (*)(id, SEL))objc_msgSend)(ws, @selector(defaultWorkspace));
    SEL sel = NSSelectorFromString(@"applicationProxyForIdentifier:");
    if (![def respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(def, sel, bid);
}

static NSString *CGProxyStr(id proxy, SEL sel) {
    if (!proxy || ![proxy respondsToSelector:sel]) return nil;
    return ((NSString * (*)(id, SEL))objc_msgSend)(proxy, sel);
}

- (NSString *)nameForBid:(NSString *)bid fallback:(NSString *)fallback {
    NSString *n = CGProxyStr([self proxyForBid:bid], @selector(localizedName));
    return n.length ? n : (fallback ?: bid);
}

- (void)loadApps {
    self.listOK = NO;
    Class ws = objc_getClass("LSApplicationWorkspace");
    if (!ws || ![ws respondsToSelector:@selector(defaultWorkspace)]) return;
    id def = ((id (*)(id, SEL))objc_msgSend)(ws, @selector(defaultWorkspace));
    if (![def respondsToSelector:@selector(allApplications)]) return;
    NSArray *proxies = ((id (*)(id, SEL))objc_msgSend)(def, @selector(allApplications));
    if (![proxies isKindOfClass:[NSArray class]]) return;
    NSMutableArray *out = [NSMutableArray array];
    for (id proxy in proxies) {
        NSString *type = CGProxyStr(proxy, @selector(applicationType));
        if (![type isEqualToString:@"User"]) continue;
        NSString *bid = CGProxyStr(proxy, @selector(bundleIdentifier));
        if (!bid.length || [bid isEqualToString:@"com.chargeguard.app"]) continue;
        NSString *name = CGProxyStr(proxy, @selector(localizedName));
        [out addObject:@{@"bid": bid, @"name": name.length ? name : bid}];
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];
    self.apps = out;
    self.listOK = YES;
}

- (NSArray *)learnedApps { return CGPrefs()[K_LEARNED_APPS] ?: @[]; }
- (NSDictionary *)perApp { return CGPrefs()[K_FREEZE_PER_APP] ?: @{}; }
- (NSArray *)exceptApps { return CGPrefs()[K_EXCEPT] ?: @[]; }

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)sec {
    if (sec == 0) return (NSInteger)[self hardBids].count;
    if (sec == 1) return MAX(1, (NSInteger)[self learnedApps].count);
    return self.listOK ? MAX(1, (NSInteger)self.apps.count) : 1;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)sec {
    return @[@"Luôn được sống — khoá cứng", @"App máy đã tự học", @"Tất cả app"][sec];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)sec {
    if (sec == 0) return @"Các app này KHÔNG bao giờ bị đóng băng, khoá cứng ngay trong code của tweak — không tắt được ở bất kỳ đâu. Thông báo và cuộc gọi của chúng đi qua đường push hệ thống nên vẫn tới ngay.";
    if (sec == 1) return @"App mở từ 5 lần/ngày được máy tự thêm vào đây và luôn được sống. Vuốt sang trái để gỡ một app khỏi danh sách đã học (app sẽ quay về theo mức chung).";
    return @"Chạm vào một app để đổi trạng thái: Theo mức chung (mặc định) → Đóng băng ngay khi rời màn hình → Không bao giờ → Đóng hẳn khi tới lượt (app bị đóng hoàn toàn thay vì đóng băng, mở lại sẽ nạp lại từ đầu) → quay vòng. App đang phát nhạc, dẫn đường, tải dở hoặc đang gọi vẫn được miễn mọi xử lý cho tới khi xong việc, bất kể trạng thái ở đây.";
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"s"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"s"];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.textColor = [UIColor labelColor];
    if (ip.section == 0) {
        cell.textLabel.text = [self hardNames][ip.row];
        cell.detailTextLabel.text = @"Khoá cứng — luôn được sống";
        return cell;
    }
    if (ip.section == 1) {
        NSArray *learned = [self learnedApps];
        if (!learned.count) {
            cell.textLabel.text = @"Chưa có app nào được học";
            cell.detailTextLabel.text = @"Mở một app từ 5 lần trong ngày là máy tự học vào đây";
        } else {
            NSString *bid = learned[ip.row];
            cell.textLabel.text = [self nameForBid:bid fallback:bid];
            cell.detailTextLabel.text = @"Đã học — luôn được sống (vuốt trái để gỡ)";
        }
        return cell;
    }
    if (!self.listOK) {
        cell.textLabel.text = @"Không đọc được danh sách app";
        cell.detailTextLabel.text = @"Hệ thống không cho app đọc LSApplicationWorkspace trên bản này. Bạn vẫn chỉnh được ngoại lệ bằng bundle id trong Cài đặt > ChargeGuard.";
        return cell;
    }
    if (!self.apps.count) {
        cell.textLabel.text = @"Không có app nào";
        cell.detailTextLabel.text = nil;
        return cell;
    }
    NSDictionary *app = self.apps[ip.row];
    NSString *bid = app[@"bid"];
    cell.textLabel.text = app[@"name"];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    int state = [self perApp][bid] ? [[self perApp][bid] intValue] : 1;
    NSString *stateText = state == 0 ? @"Đóng băng ngay khi rời màn hình"
                        : state == 2 ? @"Không bao giờ đóng băng"
                        : state == 3 ? @"Đóng hẳn khi tới lượt" : @"Theo mức chung";
    NSMutableString *sub = [NSMutableString stringWithString:stateText];
    if ([[self learnedApps] containsObject:bid]) [sub appendString:@" • đã học — luôn sống"];
    if ([[self exceptApps] containsObject:bid]) [sub appendString:@" • ngoại lệ trong Cài đặt — luôn sống"];
    cell.detailTextLabel.text = sub;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section != 2 || !self.listOK || !self.apps.count) return;
    NSDictionary *app = self.apps[ip.row];
    NSString *bid = app[@"bid"];
    NSMutableDictionary *per = [[self perApp] mutableCopy];
    int cur = per[bid] ? [per[bid] intValue] : 1;
    int next = (cur + 1) % 4;   // 0.3.2: vòng 4 trạng thái, thêm "đóng hẳn" (3)
    per[bid] = @(next);
    CGSetPref(K_FREEZE_PER_APP, per);
    [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section == 1 && [self learnedApps].count > 0;
}
- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete || ip.section != 1) return;
    NSMutableArray *learned = [[self learnedApps] mutableCopy];
    [learned removeObjectAtIndex:ip.row];
    CGSetPref(K_LEARNED_APPS, learned);
    [tv reloadData];
}

@end
