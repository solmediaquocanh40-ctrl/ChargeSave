#import "CGTheme.h"
#import "CGAppUtil.h"

static NSString * const kModeKey = @"CGThemeMode";

@implementation CGTheme

+ (NSInteger)mode { return [[NSUserDefaults standardUserDefaults] integerForKey:kModeKey]; }
+ (void)setMode:(NSInteger)mode {
    [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kModeKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
+ (NSArray<NSString *> *)modeNames {
    return @[@"Theo hệ thống", @"Đen tuyền", @"Ngọc lục bảo", @"Xanh dương", @"Tím", @"Cam", @"Hồng", @"Ảnh tuỳ chọn"];
}
+ (NSString *)imagePath { return @"/var/mobile/Documents/ChargeGuard-theme.jpg"; }

+ (BOOL)saveBackgroundImage:(UIImage *)img {
    NSData *data = UIImageJPEGRepresentation(img, 0.85);
    return [data writeToFile:[self imagePath] atomically:YES];
}
+ (void)removeBackgroundImage {
    [[NSFileManager defaultManager] removeItemAtPath:[self imagePath] error:nil];
}

+ (UIColor *)backgroundColorForMode:(NSInteger)mode {
    switch (mode) {
        case 1: return [UIColor blackColor];
        case 2: return [UIColor colorWithRed:0.02 green:0.16 blue:0.12 alpha:1];
        case 3: return [UIColor colorWithRed:0.03 green:0.10 blue:0.24 alpha:1];
        case 4: return [UIColor colorWithRed:0.13 green:0.05 blue:0.22 alpha:1];
        case 5: return [UIColor colorWithRed:0.25 green:0.11 blue:0.02 alpha:1];
        case 6: return [UIColor colorWithRed:0.24 green:0.05 blue:0.13 alpha:1];
        default: return nil;
    }
}
+ (UIColor *)accentForMode:(NSInteger)mode {
    switch (mode) {
        case 2: return [UIColor colorWithRed:0.10 green:0.85 blue:0.60 alpha:1];
        case 3: return [UIColor colorWithRed:0.35 green:0.65 blue:1.0 alpha:1];
        case 4: return [UIColor colorWithRed:0.75 green:0.55 blue:1.0 alpha:1];
        case 5: return [UIColor colorWithRed:1.0 green:0.62 blue:0.25 alpha:1];
        case 6: return [UIColor colorWithRed:1.0 green:0.45 blue:0.65 alpha:1];
        default: return [UIColor systemGreenColor];
    }
}

#pragma mark - 0.3.0: theme theo thiết kế (khoá chung appTheme)

+ (BOOL)hasDesignTheme { return CGPrefs()[K_APP_THEME] != nil; }
+ (NSInteger)appTheme {
    NSInteger t = CGI(CGPrefs(), K_APP_THEME, 0);
    return (t < 0 || t > 4) ? 0 : t;
}
+ (NSInteger)effectiveAppTheme {
    NSDictionary *p = CGPrefs();
    NSInteger base = [self appTheme];
    if (!CGB(p, K_THEME_NIGHT_ON, NO)) return base;
    int startH = CGI(p, K_THEME_NIGHT_START, 22);
    int endH = CGI(p, K_THEME_NIGHT_END, 6);
    if (startH == endH) return base;
    NSInteger h = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
    BOOL night = (startH < endH) ? (h >= startH && h < endH) : (h >= startH || h < endH);
    if (!night) return base;
    NSInteger nm = CGI(p, K_THEME_NIGHT_MODE, 2);
    return (nm < 0 || nm > 4) ? 2 : nm;
}
+ (NSArray<NSString *> *)appThemeNames {
    return @[@"Theo hệ thống", @"Kính khói", @"Đen OLED", @"Xanh pin", @"Xanh dương sâu"];
}
+ (NSArray<NSString *> *)appThemeDescriptions {
    return @[@"Máy để sáng thì app sáng, máy để tối thì app tối. Chuẩn Apple, khỏi chọn lại.",
             @"Nền khói tối + chữ ngà, đúng phong cách các app PC của anh. Dịu mắt khi xem ban đêm.",
             @"Nền đen tuyền: điểm ảnh OLED tắt hẳn nên theme này tự nó cũng đỡ hao pin trên màn hình OLED.",
             @"Nền xanh lá đậm, điểm nhấn xanh pin. Nhìn là biết đang ở chế độ chăm pin.",
             @"Nền xanh biển đậm, dịu và sang, hợp xem biểu đồ ban đêm."];
}
+ (UIColor *)themeBackgroundColor {
    switch ([self effectiveAppTheme]) {
        case 1: return [UIColor colorWithRed:0.13 green:0.13 blue:0.14 alpha:1];
        case 2: return [UIColor blackColor];
        case 3: return [UIColor colorWithRed:0.02 green:0.16 blue:0.12 alpha:1];
        case 4: return [UIColor colorWithRed:0.03 green:0.10 blue:0.24 alpha:1];
        default: return nil;
    }
}
+ (UIColor *)themeCardColor {
    switch ([self effectiveAppTheme]) {
        case 1: return [UIColor colorWithRed:0.20 green:0.20 blue:0.21 alpha:1];
        case 2: return [UIColor colorWithRed:0.07 green:0.07 blue:0.07 alpha:1];
        case 3: return [UIColor colorWithRed:0.05 green:0.24 blue:0.18 alpha:1];
        case 4: return [UIColor colorWithRed:0.06 green:0.16 blue:0.34 alpha:1];
        default: return nil;
    }
}
+ (UIColor *)themeTextColor {
    switch ([self effectiveAppTheme]) {
        case 1: return [UIColor colorWithRed:0.93 green:0.91 blue:0.85 alpha:1];
        case 2: case 3: case 4: return [UIColor colorWithWhite:0.95 alpha:1];
        default: return [UIColor labelColor];
    }
}
+ (UIColor *)themeSubtextColor {
    switch ([self effectiveAppTheme]) {
        case 1: return [UIColor colorWithRed:0.65 green:0.64 blue:0.60 alpha:1];
        case 2: case 3: case 4: return [UIColor colorWithWhite:0.65 alpha:1];
        default: return [UIColor secondaryLabelColor];
    }
}
+ (UIColor *)themeAccentColor {
    switch ([self effectiveAppTheme]) {
        case 1: return [UIColor colorWithRed:0.55 green:0.85 blue:0.65 alpha:1];
        case 3: return [UIColor colorWithRed:0.10 green:0.85 blue:0.60 alpha:1];
        case 4: return [UIColor colorWithRed:0.35 green:0.65 blue:1.0 alpha:1];
        default: return [UIColor systemGreenColor];
    }
}

+ (void)applyToTableView:(UITableView *)tv {
    if ([self hasDesignTheme]) {
        // Lớp theme thiết kế thắng hệ mode/ảnh cũ; chỉ đổi nền + điểm nhấn,
        // giữ nguyên bố cục như thiết kế Phần 7 đã duyệt.
        tv.backgroundView = nil;
        tv.backgroundColor = [self themeBackgroundColor] ?: [UIColor systemGroupedBackgroundColor];
        return;
    }
    NSInteger mode = [self mode];
    if (mode == 7) {
        UIImage *img = [UIImage imageWithContentsOfFile:[self imagePath]];
        if (img) {
            UIImageView *bg = [[UIImageView alloc] initWithImage:img];
            bg.contentMode = UIViewContentModeScaleAspectFill;
            bg.clipsToBounds = YES;
            UIView *dim = [[UIView alloc] initWithFrame:bg.bounds];
            dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];
            dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [bg addSubview:dim];
            tv.backgroundView = bg;
            tv.backgroundColor = [UIColor clearColor];
            return;
        }
    }
    UIColor *c = [self backgroundColorForMode:mode];
    tv.backgroundView = nil;
    tv.backgroundColor = c ?: [UIColor systemGroupedBackgroundColor];
}

+ (void)applyAccentToWindow:(UIWindow *)window {
    window.tintColor = [self hasDesignTheme] ? [self themeAccentColor] : [self accentForMode:[self mode]];
}

@end
