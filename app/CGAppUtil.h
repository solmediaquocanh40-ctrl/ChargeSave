// CGAppUtil.h - hàm dùng chung trong app ChargeGuard (đọc/ghi cùng kho cài đặt
// và file trạng thái với daemon, tweak và trang Cài đặt).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <notify.h>
#include <math.h>
#import "../Shared/CGShared.h"

static inline NSDictionary *CGPrefs(void) {
    return [NSDictionary dictionaryWithContentsOfFile:CG_PREFS_PATH] ?: @{};
}
static inline NSDictionary *CGStatus(void) {
    return [NSDictionary dictionaryWithContentsOfFile:CG_STATUS_PATH] ?: @{};
}
static inline void CGSetPref(NSString *key, id val) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)val, (__bridge CFStringRef)CG_DOMAIN);
    CFPreferencesAppSynchronize((__bridge CFStringRef)CG_DOMAIN);
    notify_post(CG_PREFS_NOTIFY);
}
static inline BOOL CGB(NSDictionary *p, NSString *k, BOOL def) { return p[k] ? [p[k] boolValue] : def; }
static inline int CGI(NSDictionary *p, NSString *k, int def) { return p[k] ? [p[k] intValue] : def; }

static inline NSString *CGStateText(NSDictionary *s) {
    if (!s.count) return @"Chưa có dữ liệu từ daemon";
    if ([s[S_EMERG] boolValue]) return @"Vệ sĩ nhiệt đang ngắt sạc";
    if ([s[S_HOLDING] boolValue]) {
        if ([s[S_STORAGE] boolValue]) return @"Đang giữ ở chế độ lưu kho";
        if ([s[S_PULSE] boolValue]) return @"Sạc xung — đang nghỉ";
        return @"Đang giữ ở mức giới hạn";
    }
    if ([s[S_BOOST] boolValue]) return @"Đang sạc cấp tốc";
    if ([s[S_CHARGING] boolValue]) return @"Đang sạc";
    if ([s[S_EXTERNAL] boolValue]) return @"Đã cắm sạc, không sạc";
    return @"Không cắm sạc";
}

// 0.3.0: tổng giờ đã giữ ở giới hạn, tính theo khoảng cách mốc giờ thật giữa các
// mẫu liên tiếp (bản cũ giả định mỗi mẫu 5 phút — daemon 0.3.0 lấy mẫu 15 phút).
static inline double CGHeldHours(NSArray *h) {
    if (![h isKindOfClass:[NSArray class]]) return 0;
    double hours = 0;
    for (NSUInteger i = 0; i + 1 < h.count; i++) {
        NSArray *a = h[i], *b = h[i + 1];
        if (![a isKindOfClass:[NSArray class]] || ![b isKindOfClass:[NSArray class]]) continue;
        if (a.count < 4 || b.count < 1) continue;
        if (!([a[3] intValue] & 4)) continue; // cờ đang giữ
        double gap = [b[0] doubleValue] - [a[0] doubleValue];
        if (gap > 0 && gap <= 1800) hours += gap / 3600.0;
    }
    return hours;
}

// 0.3.0: hao pin chờ (%/giờ) trong cửa sổ gần nhất, chỉ tính mẫu KHÔNG cắm sạc.
// Trả về NAN khi chưa đủ dữ liệu (ít hơn 2 mẫu hoặc khoảng đo dưới 30 phút).
static inline double CGDrainPerHour(NSArray *h, double windowSec) {
    if (![h isKindOfClass:[NSArray class]] || h.count < 2) return NAN;
    double now = [[NSDate date] timeIntervalSince1970];
    NSArray *first = nil, *last = nil;
    for (NSArray *row in h) {
        if (![row isKindOfClass:[NSArray class]] || row.count < 4) continue;
        double t = [row[0] doubleValue];
        if (t < now - windowSec) continue;
        if ([row[3] intValue] & 1) continue; // đang cắm nguồn ngoài
        if (!first) first = row;
        last = row;
    }
    if (!first || !last || first == last) return NAN;
    double dt = ([last[0] doubleValue] - [first[0] doubleValue]) / 3600.0;
    if (dt < 0.5) return NAN;
    return ([first[1] doubleValue] - [last[1] doubleValue]) / dt;
}

static inline void CGShowAlert(UIViewController *vc, NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
static inline void CGShare(UIViewController *vc, NSArray *items) {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    share.popoverPresentationController.sourceView = vc.view;
    share.popoverPresentationController.sourceRect = CGRectMake(vc.view.bounds.size.width / 2, vc.view.bounds.size.height / 2, 1, 1);
    [vc presentViewController:share animated:YES completion:nil];
}
