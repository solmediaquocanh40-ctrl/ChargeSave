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
- (NSArray *)exceptApps { return CGPrefs()[K_EXCEPT] ?: @[]; }
// 0.3.3: Vùng bị giới hạn thay cho bộ trạng thái từng app cũ. Khoá freezePerApp
// vẫn nằm trong prefs để tweak đọc tương thích, nhưng trang này không sửa nữa.
- (NSArray *)zoneApps { return CGPrefs()[K_ZONE_APPS] ?: @[]; }
// App khoá cứng KHÔNG được đưa vào vùng giới hạn (thêm Lịch so với danh sách
// hiện ở mục 0 — khớp danh sách khoá cứng đầy đủ phía tweak).
- (NSArray *)zoneBlockedBids {
    return @[@"com.apple.mobilephone", @"com.apple.MobileSMS", @"vn.com.vng.zingalo",
             @"com.facebook.Messenger", @"com.apple.mobilecal", @"com.apple.mobiletimer",
             @"com.apple.findmy"];
}
// Dòng thống kê dọn đệm hôm nay do tweak ghi ở cleanstats.plist (chỉ hiện khi
// file là của hôm nay và đã dọn được > 0 byte).
- (NSString *)cleanedTodayText {
    NSDictionary *st = [NSDictionary dictionaryWithContentsOfFile:CG_CLEANSTATS_PATH];
    if (![st isKindOfClass:[NSDictionary class]]) return nil;
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"yyyy-MM-dd";
    if (![st[@"date"] isEqualToString:[df stringFromDate:[NSDate date]]]) return nil;
    double mb = [st[@"bytesToday"] unsignedLongLongValue] / 1048576.0;
    if (mb <= 0) return nil;
    return [NSString stringWithFormat:@"Hôm nay đã dọn đệm: %.1f MB", mb];
}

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
    NSString *foot = @"Chạm vào một app để đưa vào / gỡ khỏi Vùng bị giới hạn. App trong vùng giới hạn KHÔNG bị đóng băng và KHÔNG bị đóng: mỗi khi bạn rời khỏi app, ChargeGuard chỉ dọn tầng bộ nhớ đệm thuần của nó — nội dung thư mục tmp và bộ nhớ đệm mạng/WebKit do hệ thống quản lý — không đụng dữ liệu, không đụng file đã tải; tin nhắn, đăng nhập và mọi file trong app giữ nguyên. App khoá cứng (Điện thoại, Tin nhắn, Zalo, Messenger, Lịch, Đồng hồ, Tìm iPhone) không đưa vào vùng này được. App ở vùng thường chỉ bị đóng băng khi hồ sơ ở mức Siêu.";
    NSString *today = [self cleanedTodayText];
    if (today) foot = [foot stringByAppendingFormat:@"\n%@", today];
    return foot;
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
    // 0.3.3: dòng phụ chỉ còn vùng của app (thường / giới hạn) + ghi chú miễn trừ.
    BOOL inZone = [[self zoneApps] containsObject:bid];
    NSMutableString *sub = [NSMutableString stringWithString:
        inZone ? @"Vùng giới hạn — dọn đệm khi thoát" : @"Vùng thường"];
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
    // 0.3.3: app khoá cứng không được vào vùng giới hạn — giải thích rõ thay vì im lặng.
    if ([[self zoneBlockedBids] containsObject:bid]) {
        CGShowAlert(self, @"Không đưa vào vùng giới hạn được",
            @"App này thuộc nhóm khoá cứng (liên lạc / hệ thống sống còn): nó phải luôn được sống để nhận cuộc gọi, tin nhắn và thông báo ngay lập tức, nên ChargeGuard không đưa nó vào Vùng bị giới hạn ở bất kỳ đâu.");
        return;
    }
    NSMutableArray *zone = [[self zoneApps] mutableCopy];
    BOOL nowIn;
    if ([zone containsObject:bid]) { [zone removeObject:bid]; nowIn = NO; }
    else { [zone addObject:bid]; nowIn = YES; }
    CGSetPref(K_ZONE_APPS, zone);
    [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
    if (nowIn) {
        // Xác nhận trực quan ngắn: hiện dấu tích ~1 giây rồi tự tắt.
        UITableViewCell *cell = [tv cellForRowAtIndexPath:ip];
        cell.accessoryType = UITableViewCellAccessoryCheckmark;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (ip.row < (NSInteger)self.apps.count)
                [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
        });
    }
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
