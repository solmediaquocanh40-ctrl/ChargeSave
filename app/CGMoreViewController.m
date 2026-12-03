#import "CGMoreViewController.h"
#import "CGAppUtil.h"
#import "CGTheme.h"
#import "CGAppListViewController.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <sys/stat.h>
#include <spawn.h>

extern char **environ;

@interface CGMoreViewController () <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property (nonatomic, strong) UISwitch *nightSwitch;
@end

// 0.3.2: ghi một dòng vào log chung của ChargeGuard, đúng định dạng của
// daemon ("MM-dd HH:mm:ss nội dung", thêm thẻ [app]) — các nhánh lỗi của
// chọn/lưu ảnh nền từ nay luôn có dấu vết, không im lặng nữa (bài học #49).
static void CGAppLog(NSString *msg) {
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"MM-dd HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"%@ [app] %@\n", [df stringFromDate:[NSDate date]], msg];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:CG_LOG_PATH];
    if (!fh) {
        [@"" writeToFile:CG_LOG_PATH atomically:YES encoding:NSUTF8StringEncoding error:nil];
        chmod([CG_LOG_PATH fileSystemRepresentation], 0666);
        fh = [NSFileHandle fileHandleForWritingAtPath:CG_LOG_PATH];
    }
    if (fh) { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
}

@implementation CGMoreViewController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [CGTheme applyToTableView:self.tableView];
    [CGTheme applyAccentToWindow:self.view.window];
    [self.tableView reloadData];
}

static NSArray *CGKnownKeys(void) {
    return @[K_ENABLED, K_LIMIT, K_HYST, K_TEMP_ON, K_TEMP_MAX, K_TEMP_EMERG, K_FULL_ONCE,
             K_SCHED_ON, K_SCHED_HOUR, K_SCHED_MIN_BEFORE, K_NOTIFY, K_LOWBAT_ON, K_LOWBAT_LEVEL, K_LOG,
             K_AUTO_ON, K_PULSE_ON, K_PULSE_TEMP, K_PULSE_ON_MIN, K_PULSE_OFF_MIN, K_PULSE_NIGHT_ON,
             K_PULSE_NIGHT_START, K_PULSE_NIGHT_END, K_STORAGE_ON, K_STORAGE_LEVEL, K_STORAGE_HOURS,
             K_BOOST_UNTIL, K_BOOST_MINUTES, K_CAL_ON, K_CAL_BEFORE, K_CABLE_ON, K_CABLE_COUNT,
             K_OUTAGE_ON, K_OUTAGE_MIN, K_ALARM_ON, K_NATIVE_OK, K_HOME_WIFI, K_HOME_LIMIT, K_AWAY_FULL,
             K_SAVE_ON, K_SAVE_DELAY, K_SAVE_CHARGING, K_PROFILE, K_S_CPU, K_S_CPU_LEVEL, K_S_FREEZE,
             K_S_BT, K_S_LOC, K_S_AIRDROP, K_S_LPM, K_EXCEPT, @"exceptText",
             K_FLOOR, K_NOTIFY_FAIL,
             K_COOL_ON, K_COOL_TEMP, K_COOL_SLOW, K_COOL_APPS, K_COOL_LPM,
             K_COOL_DIM, K_COOL_DIMLV, K_COOL_AIR, K_COOL_NOTIFY,
             K_FREEZE_PER_APP, K_GAME_APPS, K_LEARNED_APPS, @"gameText", K_ZONE_APPS,
             K_SAVE_SCREENOFF_CPU, K_SAVE_BATT_GATE, K_SAVE_NIGHT_ON, K_SAVE_NIGHT_START, K_SAVE_NIGHT_END,
             K_SELF_GUARD, K_SELF_TEMP,
             K_HEAT_TIGHTEN, K_HEAT_TIGHTEN_TEMP, K_BRIGHT_HEAT, K_BRIGHT_HEAT_CAP,
             K_NIGHT_COOL, K_ANIM_SPEED, K_ANIM_SPEED_VAL, K_REDUCE_BLUR,
             K_APP_THEME, K_THEME_NIGHT_ON, K_THEME_NIGHT_START, K_THEME_NIGHT_END, K_THEME_NIGHT_MODE];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 4; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)sec {
    if (sec == 0) return 12;   // 5 theme + đêm (công tắc, theme đêm, 2 giờ) + nền màu cũ + ảnh nền (chọn, xoá)
    if (sec == 1) return 1;
    if (sec == 2) return 4;
    return 3;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)sec {
    return @[@"Giao diện app", @"App nền & vùng giới hạn", @"Dữ liệu", @"Hệ thống"][sec];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)sec {
    if (sec == 0) return @"Theme chỉ đổi bảng màu nền và điểm nhấn, bố cục giữ nguyên. Đen OLED dùng nền đen tuyền — điểm ảnh OLED tắt hẳn nên theme này tự nó cũng đỡ hao pin. Chọn ảnh nền ở dưới sẽ quay về hệ nền cũ và bỏ qua theme.";
    if (sec == 1) return @"Từ 0.3.3, giới hạn từng app dùng Vùng bị giới hạn (khoá zoneApps): app trong vùng không bị đóng băng, không bị đóng — mỗi khi bạn rời khỏi app, ChargeGuard chỉ dọn tầng bộ nhớ đệm thuần của nó (thư mục tmp và bộ nhớ đệm mạng/WebKit do hệ thống quản lý), không đụng dữ liệu và file đã tải. Đóng băng app nền chỉ còn ở mức hồ sơ Siêu. Danh sách trắng khoá cứng không có ở đây vì không chỉnh được ở bất kỳ đâu.";
    if (sec == 3) return @"ChargeGuard 0.3.3 — daemon chống nóng, đóng băng app nền giữ nguyên thông báo, giới hạn sạc, sạc xung, lưu kho pin, làm mát khi sạc. Mọi cài đặt ở đây đồng bộ với trang ChargeGuard trong Cài đặt.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *p = CGPrefs();
    if (ip.section == 0) {
        if (ip.row < 5 || ip.row == 5) {
            UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"sub"];
            if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"sub"];
            cell.accessoryView = nil;
            cell.textLabel.textColor = [UIColor labelColor];
            cell.detailTextLabel.numberOfLines = 2;
            if (ip.row < 5) {
                cell.textLabel.text = [CGTheme appThemeNames][ip.row];
                cell.detailTextLabel.text = [CGTheme appThemeDescriptions][ip.row];
                cell.accessoryType = ([CGTheme appTheme] == ip.row) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            } else {
                cell.textLabel.text = @"Tự chuyển theme tối vào ban đêm";
                cell.detailTextLabel.text = @"Tới khung giờ đêm, app tự dùng theme tối bạn chọn ở dưới; sáng ra trả về theme chính.";
                if (!self.nightSwitch) {
                    self.nightSwitch = [UISwitch new];
                    [self.nightSwitch addTarget:self action:@selector(nightSwitchChanged) forControlEvents:UIControlEventValueChanged];
                }
                self.nightSwitch.on = CGB(p, K_THEME_NIGHT_ON, NO);
                cell.accessoryView = self.nightSwitch;
                cell.accessoryType = UITableViewCellAccessoryNone;
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            }
            return cell;
        }
        UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"v1"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"v1"];
        cell.accessoryView = nil;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.textLabel.textColor = [UIColor labelColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        if (ip.row == 6) {
            cell.textLabel.text = @"Theme tối dùng ban đêm";
            NSInteger nm = CGI(p, K_THEME_NIGHT_MODE, 2);
            if (nm < 0 || nm > 4) nm = 2;
            cell.detailTextLabel.text = [CGTheme appThemeNames][nm];
        } else if (ip.row == 7) {
            cell.textLabel.text = @"Giờ bắt đầu đêm";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%d:00", CGI(p, K_THEME_NIGHT_START, 22)];
        } else if (ip.row == 8) {
            cell.textLabel.text = @"Giờ kết thúc đêm";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%d:00", CGI(p, K_THEME_NIGHT_END, 6)];
        } else if (ip.row == 9) {
            // 0.3.2: trả lại hàng chọn 6 nền màu cũ (mode 1-6 của hệ nền cũ).
            cell.textLabel.text = @"Nền màu cũ";
            if ([CGTheme hasDesignTheme]) {
                cell.detailTextLabel.text = @"Đang dùng theme mới";
            } else {
                NSInteger m = [CGTheme mode];
                cell.detailTextLabel.text = (m >= 1 && m <= 6) ? [CGTheme modeNames][m] : @"Chưa chọn";
            }
        } else if (ip.row == 10) {
            cell.textLabel.text = @"Chọn ảnh nền từ thư viện…";
            cell.textLabel.textColor = [UIColor systemBlueColor];
            cell.accessoryType = UITableViewCellAccessoryNone;
        } else {
            cell.textLabel.text = @"Xoá ảnh nền";
            cell.textLabel.textColor = [UIColor systemRedColor];
            cell.accessoryType = UITableViewCellAccessoryNone;
        }
        return cell;
    }
    if (ip.section == 1) {
        UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"sub"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"sub"];
        cell.accessoryView = nil;
        cell.textLabel.textColor = [UIColor labelColor];
        cell.textLabel.text = @"Chỉnh riêng từng app";
        NSArray *learned = [p[K_LEARNED_APPS] isKindOfClass:[NSArray class]] ? p[K_LEARNED_APPS] : @[];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"Đưa app vào Vùng bị giới hạn để dọn đệm khi thoát app; đóng băng chỉ còn ở mức Siêu. Máy đã học %lu app.", (unsigned long)learned.count];
        cell.detailTextLabel.numberOfLines = 2;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.textLabel.textColor = [UIColor labelColor];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if (ip.section == 2) {
        cell.textLabel.text = @[@"Xuất file cài đặt", @"Nhập file cài đặt", @"Xuất báo cáo pin tháng này", @"Chia sẻ log"][ip.row];
        cell.textLabel.textColor = [UIColor systemBlueColor];
    } else {
        cell.textLabel.text = @[@"Respring", @"Khôi phục mọi thứ", @"Đặt lại mọi cài đặt về mặc định"][ip.row];
        if (ip.row == 2) cell.textLabel.textColor = [UIColor systemRedColor];
        if (ip.row == 1) cell.textLabel.textColor = [UIColor systemOrangeColor];
    }
    return cell;
}

- (void)nightSwitchChanged { CGSetPref(K_THEME_NIGHT_ON, @(self.nightSwitch.on)); }

// 0.3.2: bảng chọn 6 nền màu cũ (modeNames 1-6). Chọn một màu = quay về hệ
// nền cũ: gỡ khoá theme thiết kế khỏi prefs chung (đúng như nhánh chọn ảnh
// nền vẫn làm), đặt mode màu, áp dụng ngay lên bảng.
- (void)pickOldColor {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Nền màu cũ" message:@"Chọn một màu nền kiểu cũ. Chọn màu sẽ bỏ theme mới và quay về hệ nền cũ." preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *names = [CGTheme modeNames];
    for (NSInteger i = 1; i <= 6; i++) {
        NSInteger ii = i;
        [a addAction:[UIAlertAction actionWithTitle:names[ii] style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            CFPreferencesSetAppValue((__bridge CFStringRef)K_APP_THEME, NULL, (__bridge CFStringRef)CG_DOMAIN);
            CFPreferencesAppSynchronize((__bridge CFStringRef)CG_DOMAIN);
            [CGTheme setMode:ii];
            [CGTheme applyToTableView:self.tableView];
            [CGTheme applyAccentToWindow:self.view.window];
            [self.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pickNightTheme {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Theme tối dùng ban đêm" message:@"Ban đêm app sẽ tự chuyển sang theme này." preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSInteger i = 0; i < 5; i++) {
        NSInteger ii = i;
        [a addAction:[UIAlertAction actionWithTitle:[CGTheme appThemeNames][ii] style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            CGSetPref(K_THEME_NIGHT_MODE, @(ii));
            [self.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pickHourForKey:(NSString *)key title:(NSString *)title {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (int h = 0; h < 24; h++) {
        int hh = h;
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%d:00", hh] style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            CGSetPref(key, @(hh));
            [self.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0) {
        if (ip.row < 5) {
            CGSetPref(K_APP_THEME, @(ip.row));
            [CGTheme applyToTableView:self.tableView];
            [CGTheme applyAccentToWindow:self.view.window];
            [self.tableView reloadData];
        } else if (ip.row == 6) {
            [self pickNightTheme];
        } else if (ip.row == 7) {
            [self pickHourForKey:K_THEME_NIGHT_START title:@"Giờ bắt đầu đêm"];
        } else if (ip.row == 8) {
            [self pickHourForKey:K_THEME_NIGHT_END title:@"Giờ kết thúc đêm"];
        } else if (ip.row == 9) {
            [self pickOldColor];
        } else if (ip.row == 10) {
            PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] initWithPhotoLibrary:[PHPhotoLibrary sharedPhotoLibrary]];
            cfg.filter = [PHPickerFilter imagesFilter];
            cfg.selectionLimit = 1;
            PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
            picker.delegate = self;
            [self presentViewController:picker animated:YES completion:nil];
        } else if (ip.row == 11) {
            [CGTheme removeBackgroundImage];
            if ([CGTheme mode] == 7) [CGTheme setMode:0];
            [CGTheme applyToTableView:self.tableView];
            [self.tableView reloadData];
        }
        return;
    }
    if (ip.section == 1) {
        [self.navigationController pushViewController:[CGAppListViewController new] animated:YES];
        return;
    }
    if (ip.section == 2) {
        if (ip.row == 0) [self exportSettings];
        else if (ip.row == 1) [self importSettings];
        else if (ip.row == 2) [self exportReport];
        else [self shareLog];
        return;
    }
    // Hệ thống
    if (ip.row == 0) [self respring];
    else if (ip.row == 1) {
        [@"1" writeToFile:CG_RESTORE_FLAG atomically:YES encoding:NSUTF8StringEncoding error:nil];
        chmod([CG_RESTORE_FLAG fileSystemRepresentation], 0666);
        notify_post("com.chargeguard/restore");
        CGShowAlert(self, @"Khôi phục", @"Đã gửi lệnh khôi phục.");
    } else [self resetDefaults];
}

#pragma mark - Ảnh nền

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *r = results.firstObject;
    if (!r) return;
    [r.itemProvider loadObjectOfClass:[UIImage class] completionHandler:^(id<NSItemProviderReading> obj, NSError *err) {
        if (![obj isKindOfClass:[UIImage class]]) {
            // 0.3.2: KHÔNG im lặng nữa (bài học #49) — báo cho người dùng và
            // ghi log kèm lý do, để lần sau nhìn log là biết kẹt ở đâu.
            NSString *why = err ? (err.localizedDescription ?: @"lỗi không rõ") : @"dữ liệu trả về không phải ảnh";
            dispatch_async(dispatch_get_main_queue(), ^{
                CGAppLog([NSString stringWithFormat:@"chọn ảnh nền: tải ảnh thất bại (%@)", why]);
                CGShowAlert(self, @"Ảnh nền", [NSString stringWithFormat:@"Không tải được ảnh đã chọn (%@). Thử chọn một ảnh khác.", why]);
            });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([CGTheme saveBackgroundImage:(UIImage *)obj]) {
                // Chọn ảnh nền = quay về hệ nền cũ: gỡ khoá theme thiết kế.
                CFPreferencesSetAppValue((__bridge CFStringRef)K_APP_THEME, NULL, (__bridge CFStringRef)CG_DOMAIN);
                CFPreferencesAppSynchronize((__bridge CFStringRef)CG_DOMAIN);
                [CGTheme setMode:7];
                [CGTheme applyToTableView:self.tableView];
                [self.tableView reloadData];
            } else {
                CGAppLog(@"chọn ảnh nền: lưu ảnh thất bại (saveBackgroundImage không ghi được file)");
                CGShowAlert(self, @"Ảnh nền", @"Không lưu được ảnh.");
            }
        });
    }];
}

#pragma mark - Xuất / nhập / báo cáo / log

- (void)exportSettings {
    NSDictionary *cur = CGPrefs();
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *k in CGKnownKeys()) if (cur[k]) out[k] = cur[k];
    out[@"_chargeguard"] = @"settings";
    out[@"_version"] = @"0.3.3";
    NSData *data = [NSJSONSerialization dataWithJSONObject:out options:NSJSONWritingPrettyPrinted error:nil];
    NSString *path = @"/var/mobile/Documents/ChargeGuard-settings.json";
    if (![data writeToFile:path atomically:YES]) { CGShowAlert(self, @"Xuất cài đặt", @"Không ghi được file."); return; }
    chmod([path fileSystemRepresentation], 0666);
    CGShare(self, @[[NSURL fileURLWithPath:path]]);
}

- (void)importSettings {
    // Không dùng UTType.data dạng property: header SDK của Theos không khai báo
    // (build 0.2.0 lần 2 chết đúng lỗi này) — tạo bằng identifier cho chắc.
    UTType *json = [UTType typeWithIdentifier:@"public.json"];
    UTType *anyData = [UTType typeWithIdentifier:@"public.data"];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[json ?: anyData] asCopy:YES];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSData *data = [NSData dataWithContentsOfURL:urls.firstObject];
    id obj = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![obj isKindOfClass:[NSDictionary class]]) { CGShowAlert(self, @"Nhập cài đặt", @"File không đúng định dạng."); return; }
    int n = 0;
    for (NSString *k in CGKnownKeys()) {
        id v = obj[k];
        if (v && v != [NSNull null]) { CGSetPref(k, v); n++; }
    }
    CGShowAlert(self, @"Nhập cài đặt", [NSString stringWithFormat:@"Đã nhập %d mục cài đặt.", n]);
}

- (void)exportReport {
    NSDictionary *s = CGStatus();
    NSDictionary *p = CGPrefs();
    NSDateFormatter *mf = [NSDateFormatter new];
    mf.dateFormat = @"MM/yyyy";
    NSMutableString *r = [NSMutableString stringWithFormat:@"BÁO CÁO PIN — %@\nChargeGuard 0.3.3\n\n", [mf stringFromDate:[NSDate date]]];
    [r appendFormat:@"Sức khoẻ pin: %@%% • Chu kỳ hiện tại: %@\n", [s[S_HEALTH] intValue] > 0 ? s[S_HEALTH] : @"?", s[S_CYCLES] ?: @"?"];
    int base = CGI(p, K_STAT_CYCLES0, 0);
    if (base > 0) [r appendFormat:@"Chu kỳ đã thêm trong tháng: %d\n", [s[S_CYCLES] intValue] - base];
    NSArray *h = [NSArray arrayWithContentsOfFile:CG_HISTORY_PATH];
    double maxTemp = 0; long samples = 0;
    NSMutableArray *monthRows = [NSMutableArray array];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSInteger month = [cal component:NSCalendarUnitMonth fromDate:[NSDate date]];
    if ([h isKindOfClass:[NSArray class]]) {
        for (NSArray *row in h) {
            if (![row isKindOfClass:[NSArray class]] || row.count < 4) continue;
            NSDate *d = [NSDate dateWithTimeIntervalSince1970:[row[0] doubleValue]];
            if ([cal component:NSCalendarUnitMonth fromDate:d] != month) continue;
            samples++;
            [monthRows addObject:row];
            double t = [row[2] doubleValue] / 10.0;
            if (t > maxTemp) maxTemp = t;
        }
    }
    // 0.3.0: tính theo khoảng cách mốc giờ thật giữa các mẫu (daemon lấy mẫu 15
    // phút, không còn giả định 5 phút như bản cũ).
    [r appendFormat:@"Thời gian giữ ở giới hạn: %.1f giờ • Nhiệt độ pin cao nhất: %.1f°C\n", CGHeldHours(monthRows), maxTemp];
    NSArray *o = [NSArray arrayWithContentsOfFile:CG_OUTAGE_PATH];
    [r appendFormat:@"Số lần mất điện đã ghi: %lu\n", (unsigned long)([o isKindOfClass:[NSArray class]] ? o.count : 0)];
    [r appendFormat:@"Mức giới hạn đang đặt: %d%% • Ngắt sạc: %@\n", CGI(p, K_LIMIT, 90),
        [s[S_SUPPORTED] intValue] == 1 ? [NSString stringWithFormat:@"hoạt động (%@)", s[S_METHOD]] : @"chưa rõ"];
    NSString *path = @"/var/mobile/Documents/ChargeGuard-report.txt";
    [r writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    chmod([path fileSystemRepresentation], 0666);
    CGShare(self, @[[NSURL fileURLWithPath:path]]);
}

- (void)shareLog {
    NSString *path = CG_LOG_PATH;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) path = CG_LOG_PATH_OLD;
    if ([[NSFileManager defaultManager] fileExistsAtPath:path]) CGShare(self, @[[NSURL fileURLWithPath:path]]);
    else CGShowAlert(self, @"Log", @"Chưa có file log.");
}

#pragma mark - Hệ thống

- (void)respring {
    pid_t pid;
    const char *args1[] = {"/usr/bin/sbreload", NULL};
    if (posix_spawn(&pid, args1[0], NULL, NULL, (char *const *)args1, environ) != 0) {
        const char *args2[] = {"/usr/bin/killall", "-9", "SpringBoard", NULL};
        if (posix_spawn(&pid, args2[0], NULL, NULL, (char *const *)args2, environ) != 0) {
            CGShowAlert(self, @"Respring", @"Không tìm thấy sbreload trên máy.");
        }
    }
}

- (void)resetDefaults {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Đặt lại về mặc định"
        message:@"Mọi cài đặt của ChargeGuard sẽ bị xoá và quay về mặc định. Tiếp tục?"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đặt lại" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        NSDictionary *cur = CGPrefs();
        for (NSString *k in cur.allKeys) {
            CFPreferencesSetAppValue((__bridge CFStringRef)k, NULL, (__bridge CFStringRef)CG_DOMAIN);
        }
        CFPreferencesAppSynchronize((__bridge CFStringRef)CG_DOMAIN);
        notify_post(CG_PREFS_NOTIFY);
        CGShowAlert(self, @"Đã đặt lại", @"Mọi cài đặt đã về mặc định.");
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
