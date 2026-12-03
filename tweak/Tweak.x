// ChargeGuard 0.3.3 - tweak trong SpringBoard: tiết kiệm pin khi tắt màn hình,
// thông báo của daemon, hồ sơ sạc theo Wi-Fi, sạc đầy theo Lịch, ghi nhận mất điện,
// báo động rút sạc, và các biện pháp làm mát phía hệ thống khi sạc nóng.
// 0.3.0: thêm engine ĐÓNG BĂNG APP NỀN theo mức hồ sơ (Tiết kiệm 10 phút / Siêu
// 3 phút) với danh sách trắng khoá cứng trong code, miễn đóng băng theo hoạt động,
// tự học app hay dùng, nới khi chơi game; vòng kiểm tra định kỳ giãn 120 giây và
// chỉ chạy khi có tính năng bật (bản cũ 30 giây vô điều kiện — một nguồn nóng máy).
// 0.3.3: đóng băng CHỈ còn ở mức Siêu; giới hạn từng app chuyển sang VÙNG BỊ
// GIỚI HẠN — app trong vùng không bị đóng băng/không bị đóng, mỗi khi rời khỏi
// app thì tweak chỉ dọn tầng đệm thuần của nó (tmp + cache mạng/WebKit do hệ
// thống quản lý), không đụng dữ liệu và file đã tải. Trạng thái từng app
// "đóng hẳn" (SIGTERM) đã gỡ hẳn.
// (Chỉnh kích thước icon đã gỡ khỏi ChargeGuard từ 0.2.1 để làm tweak riêng.)
// Wi-Fi và push notification KHÔNG bị đụng tới. Chữ trong app KHÔNG bị đụng tới:
// phần tiết kiệm chỉ giảm CPU/đóng băng tiến trình nền, không chạm vào hiển thị.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <EventKit/EventKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <notify.h>
#include <signal.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

// SDK iOS của Theos KHÔNG có sẵn <libproc.h> (build 0.2.0 đầu chết đúng lỗi này)
// nên tự khai báo đúng phần libproc cần dùng. Struct đặt tên riêng CGProcTaskInfo
// để tránh mọi nguy cơ trùng khai báo; nhân hệ thống chỉ quan tâm kích thước và
// vị trí các trường đầu (virtual/resident/total_user/total_system), khớp bản gốc.
#ifndef PROC_ALL_PIDS
#define PROC_ALL_PIDS 1
#endif
#ifndef PROC_PIDTASKINFO
#define PROC_PIDTASKINFO 4
#endif
struct CGProcTaskInfo {
    uint64_t pti_virtual_size;
    uint64_t pti_resident_size;
    uint64_t pti_total_user;
    uint64_t pti_total_system;
    uint64_t pti_total_idle;
    uint64_t pti_faults;
    uint32_t pti_pageins;
    uint32_t pti_cow_faults;
    uint32_t pti_messages_sent;
    uint32_t pti_messages_received;
    uint32_t pti_syscalls_mach;
    uint32_t pti_syscalls_unix;
    uint32_t pti_csw;
    uint32_t pti_threadnum;
    uint32_t pti_numrunning;
    int32_t  pti_priority;
};
int proc_listpids(uint32_t type, uint32_t typeinfo, void *buffer, int buffersize);
int proc_pidinfo(int pid, int flavor, uint64_t arg, void *buffer, int buffersize);
#import "../Shared/CGShared.h"

#ifndef PRIO_DARWIN_PROCESS
#define PRIO_DARWIN_PROCESS 4
#endif
#ifndef PRIO_DARWIN_BG
#define PRIO_DARWIN_BG 0x1000
#endif

#define FROZEN_LIST @"/var/tmp/chargeguard.frozen"

// ---------- Khai báo class riêng của hệ thống ----------
@interface BluetoothManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)powered;
- (void)setPowered:(BOOL)powered;
- (BOOL)enabled;
- (void)setEnabled:(BOOL)enabled;
@end
@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
- (int)pid;
- (id)processState;
@end
@interface SBApplicationController : NSObject
+ (instancetype)sharedInstance;
- (NSArray *)runningApplications;
@end
// ---------- Trạng thái ----------
static BOOL gScreenOff = NO;
static BOOL gActive = NO;                 // đang ở chế độ tiết kiệm
static dispatch_source_t gDelayTimer = nil;
static NSMutableArray<NSNumber *> *gFrozen;     // pid đã SIGSTOP
static NSMutableArray<NSNumber *> *gThrottled;  // pid đã hạ ưu tiên
static BOOL gDidBT = NO, gBTWas = NO;
static BOOL gDidLoc = NO, gLocWas = NO;
static BOOL gDidLPM = NO;
static BOOL gDidAirDrop = NO; static id gAirDropWas = nil;
static double gLastHeldNotified = 0;
static BOOL gLowBatNotified = NO;
static BOOL gFailNotified = NO;
static BOOL gEmergNotified = NO;
static int gLastCableNotice = 0;
static NSString *gLastAnomalyNotice = @"";
static NSString *gLastCtxSSID = nil;
static BOOL gOutagePending = NO;
static double gOutageStart = 0;
static BOOL gAlarmArmed = NO;
// 0.3.0: trạng thái engine đóng băng app nền (khai báo ở đây vì RestoreAll /
// RecoverFromCrash ở phía trên cũng cần thả các app engine đang giữ)
static NSMutableDictionary<NSString *, NSNumber *> *gBgSince = nil;      // bid -> mốc rơi xuống nền
static NSMutableDictionary<NSString *, NSDictionary *> *gFrozenApps = nil; // bid -> {pid, since}
static NSString *gFrontBid = nil;
static BOOL gMediaPlaying = NO;
static BOOL gEngineDead = NO;   // không đọc được trạng thái app -> engine tự tắt hẳn
static void UnfreezeEngineApps(NSString *why);

// 0.2.1: trạng thái làm mát phía SpringBoard
static BOOL gCoolWasActive = NO;
static BOOL gCoolDidLPM = NO;
static BOOL gCoolDidAirplane = NO;
static float gCoolPrevBright = -1;
static NSMutableArray<NSNumber *> *gCoolThrottled = nil;

// 0.3.2: trạng thái các tuỳ chọn "mát và mượt hơn"
static BOOL gHeatTightened = NO;    // đang tự siết thời gian chờ đóng băng vì pin nóng
static BOOL gBrightHeatActive = NO; // đang hạ trần độ sáng vì pin nóng (brightHeat)
static float gBrightHeatPrev = -1;  // độ sáng trước khi brightHeat hạ trần
static double gAnimFactor = 1.0;    // hệ số tốc độ hiệu ứng đã nạp (1.0 = tắt/nguyên bản)
static BOOL gBlurApplied = NO;      // ChargeGuard đang giữ Giảm trong suốt = BẬT
static BOOL gBlurOrig = NO;         // giá trị Giảm trong suốt gốc của người dùng
static BOOL gBlurHaveOrig = NO;     // đã ghi lại giá trị gốc hay chưa
static BOOL gBlurSymLogged = NO;    // đã log việc thiếu API Giảm trong suốt hay chưa

static void CGLog(NSString *fmt, ...) {
    NSDictionary *p = [NSDictionary dictionaryWithContentsOfFile:CG_PREFS_PATH];
    if (p[K_LOG] && ![p[K_LOG] boolValue]) return;
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *df = [NSDateFormatter new]; df.dateFormat = @"MM-dd HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"%@ [tweak] %@\n", [df stringFromDate:[NSDate date]], s];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:CG_LOG_PATH];
    if (!fh) {
        [@"" writeToFile:CG_LOG_PATH atomically:YES encoding:NSUTF8StringEncoding error:nil];
        chmod([CG_LOG_PATH fileSystemRepresentation], 0666);
        fh = [NSFileHandle fileHandleForWritingAtPath:CG_LOG_PATH];
    }
    if (fh) { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
}

static NSDictionary *Prefs(void) { return [NSDictionary dictionaryWithContentsOfFile:CG_PREFS_PATH] ?: @{}; }
static BOOL PB(NSDictionary *p, NSString *k, BOOL def) { return p[k] ? [p[k] boolValue] : def; }
static NSDictionary *Status(void) { return [NSDictionary dictionaryWithContentsOfFile:CG_STATUS_PATH] ?: @{}; }

static void SetPref(NSString *key, id val) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)val, (__bridge CFStringRef)CG_DOMAIN);
    CFPreferencesAppSynchronize((__bridge CFStringRef)CG_DOMAIN);
}

// ---------- Thông báo đơn giản (hiện được cả khi khóa máy) ----------
static void ShowNotice(NSString *title, NSString *msg) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CFOptionFlags f = 0;
        CFUserNotificationDisplayNotice(8.0, kCFUserNotificationNoteAlertLevel, NULL, NULL, NULL,
                                        (__bridge CFStringRef)title, (__bridge CFStringRef)msg, CFSTR("OK"));
        (void)f;
    });
}

// ---------- Danh sách app ----------
static NSArray *RunningApps(void) {
    Class c = objc_getClass("SBApplicationController");
    if (!c) return @[];
    id ctl = ((id (*)(id, SEL))objc_msgSend)(c, @selector(sharedInstance));
    if (![ctl respondsToSelector:@selector(runningApplications)]) return @[];
    return [ctl runningApplications] ?: @[];
}

static void SaveFrozenList(void) {
    NSArray *a = gFrozen.count ? [gFrozen copy] : @[];
    [a writeToFile:FROZEN_LIST atomically:YES];
}

// 0.3.0: danh sách trắng KHOÁ CỨNG trong code — app liên lạc và app sống còn
// không bao giờ bị đóng băng ở bất kỳ đường nào, người dùng không gỡ được
// qua Cài đặt. Thông báo/cuộc gọi của các app này đi qua đường push hệ thống.
static BOOL CGHardWhitelisted(NSString *bid) {
    static NSSet *hard = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hard = [NSSet setWithObjects:@"com.apple.mobilephone", @"com.apple.MobileSMS",
                @"vn.com.vng.zingalo", @"com.facebook.Messenger",
                @"com.apple.mobiletimer", @"com.apple.findmy", nil];
    });
    return bid && [hard containsObject:bid];
}

static BOOL AppIsCandidate(SBApplication *app, NSArray *except, NSString **bidOut, int *pidOut) {
    NSString *bid = [app respondsToSelector:@selector(bundleIdentifier)] ? [app bundleIdentifier] : nil;
    if (!bid || [except containsObject:bid]) return NO;
    if (CGHardWhitelisted(bid)) return NO;                 // 0.3.0: khoá cứng trong code
    if ([bid hasPrefix:@"com.apple."]) return NO;          // không đụng app của Apple
    int pid = [app respondsToSelector:@selector(pid)] ? [app pid] : 0;
    if (pid <= 1) return NO;
    if (bidOut) *bidOut = bid;
    if (pidOut) *pidOut = pid;
    return YES;
}

// Đo %CPU nền của từng app bằng proc_pidinfo, hai mẫu cách nhau ~1.5 giây.
// Trả về nil nếu đo không được (mọi mẫu đều 0) để nơi gọi quay về cách cũ.
static NSDictionary *SampleAppCPU(NSArray *apps, NSArray *except) {
    NSMutableDictionary<NSNumber *, NSNumber *> *t0 = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSString *> *names = [NSMutableDictionary dictionary];
    for (SBApplication *app in apps) {
        NSString *bid; int pid;
        if (!AppIsCandidate(app, except, &bid, &pid)) continue;
        struct CGProcTaskInfo ti;
        if (proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &ti, sizeof(ti)) == (int)sizeof(ti)) {
            t0[@(pid)] = @(ti.pti_total_user + ti.pti_total_system);
            names[@(pid)] = bid;
        }
    }
    if (!t0.count) return nil;
    NSDate *start = [NSDate date];
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        double wall = -[start timeIntervalSinceNow];
        long cores = sysconf(_SC_NPROCESSORS_ONLN);
        if (cores < 1) cores = 1;
        for (NSNumber *pidN in t0) {
            struct CGProcTaskInfo ti;
            if (proc_pidinfo(pidN.intValue, PROC_PIDTASKINFO, 0, &ti, sizeof(ti)) != (int)sizeof(ti)) continue;
            uint64_t delta = (ti.pti_total_user + ti.pti_total_system) - [t0[pidN] unsignedLongLongValue];
            double pct = wall > 0 ? ((double)delta / (wall * 1e9) * 100.0 / cores) : 0;
            result[pidN] = @(pct);
        }
        dispatch_semaphore_signal(sem);
    });
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)));
    BOOL anyNonZero = NO;
    for (NSNumber *v in result.allValues) if ([v doubleValue] > 0.01) { anyNonZero = YES; break; }
    if (!anyNonZero) { CGLog(@"đo CPU nền: mọi mẫu đều 0, quay về cách đóng băng cũ"); return nil; }
    result[@"__names"] = names;
    return result;
}

// ---------- Hành động ----------
static void ThrottleAndFreeze(NSDictionary *p) {
    BOOL doCPU = PB(p, K_S_CPU, NO), doFreeze = PB(p, K_S_FREEZE, NO);
    if (!doCPU && !doFreeze) return;
    NSArray *except = p[K_EXCEPT] ?: @[];
    NSArray *apps = RunningApps();

    // 0.2.0: bật cả giảm CPU lẫn đóng băng thì chỉ đóng băng app ngốn CPU thật,
    // các app còn lại chỉ bị giảm ưu tiên. Đo không được thì quay về cách cũ.
    NSDictionary *cpu = nil;
    if (doCPU && doFreeze) cpu = SampleAppCPU(apps, except);
    int level = p[K_S_CPU_LEVEL] ? [p[K_S_CPU_LEVEL] intValue] : 15;
    // 0.3.0: đường này chỉ chạy khi màn hình đã tắt — hạ ngưỡng CPU một nấc để
    // app ngốn vừa cũng bị xử lý (mặc định bật, tắt được trong Cài đặt).
    if (PB(p, K_SAVE_SCREENOFF_CPU, YES)) { level -= 5; if (level < 5) level = 5; }
    NSDictionary *names = cpu[@"__names"];

    for (SBApplication *app in apps) {
        NSString *bid; int pid;
        if (!AppIsCandidate(app, except, &bid, &pid)) continue;
        BOOL hog = YES; // không có số đo thì coi như trước (đóng băng hết ứng viên)
        if (cpu) {
            double pct = [cpu[@(pid)] doubleValue];
            hog = pct >= level;
            if (hog) CGLog(@"app ngốn CPU nền: %@ %.1f%% (ngưỡng %d%%)", bid, pct, level);
        }
        if (doFreeze && hog) {
            if (kill(pid, SIGSTOP) == 0) {
                [gFrozen addObject:@(pid)];
                CGLog(@"đóng băng %@ (%d)", bid, pid);
            }
        } else if (doCPU) {
            if (setpriority(PRIO_DARWIN_PROCESS, pid, PRIO_DARWIN_BG) == 0) {
                [gThrottled addObject:@(pid)];
            }
        }
    }
    (void)names;
    SaveFrozenList();
}

static void SetLowPower(BOOL on) {
    Class c = objc_getClass("_CDBatterySaver");
    if (!c) { CGLog(@"không có _CDBatterySaver"); return; }
    id inst = nil;
    if ([c respondsToSelector:@selector(batterySaver)]) inst = ((id (*)(id, SEL))objc_msgSend)(c, @selector(batterySaver));
    SEL sel = NSSelectorFromString(@"setPowerMode:error:");
    if (inst && [inst respondsToSelector:sel]) {
        ((BOOL (*)(id, SEL, long long, id *))objc_msgSend)(inst, sel, on ? 1 : 0, NULL);
        CGLog(@"low power mode -> %d", on);
    } else CGLog(@"không có setPowerMode:error:");
}

static void SetBluetooth(BOOL on) {
    dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
    Class c = objc_getClass("BluetoothManager");
    if (!c) return;
    BluetoothManager *m = [c sharedInstance];
    if ([m respondsToSelector:@selector(setPowered:)]) [m setPowered:on];
    if ([m respondsToSelector:@selector(setEnabled:)]) [m setEnabled:on];
}

static BOOL BluetoothIsOn(void) {
    dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
    Class c = objc_getClass("BluetoothManager");
    if (!c) return NO;
    BluetoothManager *m = [c sharedInstance];
    return [m respondsToSelector:@selector(powered)] ? [m powered] : NO;
}

static void ApplySavings(void) {
    NSDictionary *p = Prefs();
    gFrozen = [NSMutableArray array]; gThrottled = [NSMutableArray array];
    CGLog(@"BẬT tiết kiệm khi tắt màn hình");

    if (PB(p, K_S_BT, NO)) {
        gBTWas = BluetoothIsOn();
        if (gBTWas) { SetBluetooth(NO); gDidBT = YES; CGLog(@"tắt Bluetooth"); }
    }
    if (PB(p, K_S_LOC, NO)) {
        if ([CLLocationManager respondsToSelector:@selector(locationServicesEnabled)]) {
            gLocWas = [CLLocationManager locationServicesEnabled];
            if (gLocWas && [CLLocationManager respondsToSelector:NSSelectorFromString(@"setLocationServicesEnabled:")]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)([CLLocationManager class], NSSelectorFromString(@"setLocationServicesEnabled:"), NO);
                gDidLoc = YES; CGLog(@"tắt Dịch vụ định vị");
            }
        }
    }
    if (PB(p, K_S_AIRDROP, NO)) {
        id old = (__bridge_transfer id)CFPreferencesCopyAppValue(CFSTR("DiscoverableMode"), CFSTR("com.apple.sharingd"));
        gAirDropWas = old;
        if (![old isEqual:@"Off"]) {
            CFPreferencesSetAppValue(CFSTR("DiscoverableMode"), CFSTR("Off"), CFSTR("com.apple.sharingd"));
            CFPreferencesAppSynchronize(CFSTR("com.apple.sharingd"));
            gDidAirDrop = YES; CGLog(@"tắt AirDrop (thử nghiệm)");
        }
    }
    if (PB(p, K_S_LPM, NO)) {
        if (![[NSProcessInfo processInfo] isLowPowerModeEnabled]) { SetLowPower(YES); gDidLPM = YES; }
    }
    ThrottleAndFreeze(p);
    gActive = YES;
}

static void RestoreAll(NSString *why) {
    if (!gActive && !gFrozen.count && !gThrottled.count && !gDidBT && !gDidLoc && !gDidLPM && !gDidAirDrop && !gFrozenApps.count) return;
    CGLog(@"KHÔI PHỤC (%@)", why);
    UnfreezeEngineApps(why);
    for (NSNumber *n in gFrozen) kill(n.intValue, SIGCONT);
    for (NSNumber *n in gThrottled) setpriority(PRIO_DARWIN_PROCESS, n.intValue, 0);
    gFrozen = nil; gThrottled = nil;
    [[NSFileManager defaultManager] removeItemAtPath:FROZEN_LIST error:nil];
    if (gDidBT && gBTWas) SetBluetooth(YES);
    gDidBT = NO;
    if (gDidLoc && gLocWas) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)([CLLocationManager class], NSSelectorFromString(@"setLocationServicesEnabled:"), YES);
    }
    gDidLoc = NO;
    if (gDidAirDrop) {
        CFPreferencesSetAppValue(CFSTR("DiscoverableMode"), (__bridge CFPropertyListRef)(gAirDropWas ?: @"Contacts Only"), CFSTR("com.apple.sharingd"));
        CFPreferencesAppSynchronize(CFSTR("com.apple.sharingd"));
    }
    gDidAirDrop = NO; gAirDropWas = nil;
    if (gDidLPM) SetLowPower(NO);
    gDidLPM = NO;
    gActive = NO;
}

// SpringBoard khởi động lại khi app còn bị đóng băng thì thả hết
static void RecoverFromCrash(void) {
    NSArray *left = [NSArray arrayWithContentsOfFile:FROZEN_LIST];
    for (NSNumber *n in left) { kill(n.intValue, SIGCONT); setpriority(PRIO_DARWIN_PROCESS, n.intValue, 0); }
    if (left.count) CGLog(@"khôi phục %lu app bị đóng băng từ lần trước", (unsigned long)left.count);
    [[NSFileManager defaultManager] removeItemAtPath:FROZEN_LIST error:nil];
    // 0.3.0: thả cả app do engine đóng băng nền đang giữ
    NSArray *eng = [NSArray arrayWithContentsOfFile:CG_FROZEN_PATH];
    if ([eng isKindOfClass:[NSArray class]]) {
        for (NSDictionary *rec in eng)
            if ([rec isKindOfClass:[NSDictionary class]]) kill([rec[@"pid"] intValue], SIGCONT);
        if (eng.count) CGLog(@"khôi phục %lu app bị đóng băng nền từ lần trước", (unsigned long)eng.count);
    }
    [[NSFileManager defaultManager] removeItemAtPath:CG_FROZEN_PATH error:nil];
}

// ---------- Điều kiện được phép tiết kiệm ----------
typedef void (^DoneBlock)(BOOL allowed);

static void CheckAllowed(NSDictionary *p, DoneBlock done) {
    NSDictionary *st = Status(); // pin và đang cắm sạc
    if (!PB(p, K_SAVE_CHARGING, NO) && [st[S_EXTERNAL] boolValue]) { CGLog(@"bỏ qua: đang cắm sạc"); done(NO); return; }
    // 0.2.0: chốt nhiệt cho phần tiết kiệm — pin đang nóng thì không đóng băng app
    if (PB(p, K_TEMP_ON, YES) && [st[S_TEMP] doubleValue] >= (p[K_TEMP_MAX] ? [p[K_TEMP_MAX] intValue] : 40)) {
        CGLog(@"bỏ qua: pin đang nóng (%.1f°C)", [st[S_TEMP] doubleValue]); done(NO); return;
    }
    Class tc = objc_getClass("TUCallCenter");
    if (tc && [tc respondsToSelector:@selector(sharedInstance)]) {
        id cc = ((id (*)(id, SEL))objc_msgSend)(tc, @selector(sharedInstance));
        SEL s = NSSelectorFromString(@"currentCallCount");
        if ([cc respondsToSelector:s] && ((long (*)(id, SEL))objc_msgSend)(cc, s) > 0) { CGLog(@"bỏ qua: đang gọi"); done(NO); return; }
    }
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    typedef void (*GetPlaying)(dispatch_queue_t, void (^)(Boolean));
    GetPlaying fn = h ? (GetPlaying)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") : NULL;
    if (!fn) { done(YES); return; }
    fn(dispatch_get_main_queue(), ^(Boolean playing) {
        if (playing) CGLog(@"bỏ qua: đang phát nhạc/video");
        done(!playing);
    });
}

// ---------- Màn hình tắt / bật ----------
static void CancelDelay(void) {
    if (gDelayTimer) { dispatch_source_cancel(gDelayTimer); gDelayTimer = nil; }
}

static void ScreenChanged(BOOL off) {
    if (off == gScreenOff) return;
    gScreenOff = off;
    NSDictionary *p = Prefs();
    CancelDelay();
    if (!off) {
        RestoreAll(@"mở màn hình");
        gOutagePending = NO; // có người đụng vào máy thì không tính là mất điện nữa
        return;
    }
    if (!PB(p, K_SAVE_ON, NO)) return;
    int mins = p[K_SAVE_DELAY] ? [p[K_SAVE_DELAY] intValue] : 2;
    CGLog(@"màn hình tắt, chờ %d phút", mins);
    gDelayTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(gDelayTimer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)mins * 60 * NSEC_PER_SEC), DISPATCH_TIME_FOREVER, NSEC_PER_SEC);
    dispatch_source_set_event_handler(gDelayTimer, ^{
        CancelDelay();
        if (!gScreenOff || gActive) return;
        NSDictionary *pp = Prefs();
        CheckAllowed(pp, ^(BOOL ok) { if (ok && gScreenOff && !gActive) ApplySavings(); });
    });
    dispatch_resume(gDelayTimer);
}

// ---------- 0.2.0: sạc đầy theo Lịch ----------
static EKEventStore *gCalStore = nil;
static BOOL gCalAsked = NO;
static void CheckCalendar(NSDictionary *p) {
    if (!PB(p, K_CAL_ON, NO)) return;
    @try {
        if (!gCalStore) gCalStore = [EKEventStore new];
        if (!gCalAsked) {
            gCalAsked = YES;
            [gCalStore requestAccessToEntityType:EKEntityTypeEvent completion:^(BOOL granted, NSError *err) {
                CGLog(@"quyền đọc Lịch: %@%@", granted ? @"được cấp" : @"BỊ TỪ CHỐI", err ? err.localizedDescription : @"");
            }];
            return;
        }
        if ([EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent] != EKAuthorizationStatusAuthorized) return;
        int before = p[K_CAL_BEFORE] ? [p[K_CAL_BEFORE] intValue] : 120;
        NSDate *now = [NSDate date];
        NSDate *to = [now dateByAddingTimeInterval:before * 60];
        NSPredicate *pred = [gCalStore predicateForEventsWithStartDate:now endDate:to calendars:nil];
        NSArray *events = [gCalStore eventsMatchingPredicate:pred];
        for (EKEvent *ev in events) {
            if (ev.allDay) continue;
            // sự kiện bắt đầu trong cửa sổ => đặt cờ sạc đầy cho daemon
            SetPref(K_CAL_FULL_STAMP, @([now timeIntervalSince1970]));
            CGLog(@"Lịch: sự kiện '%@' lúc %@ — đặt cờ sạc đầy", ev.title ?: @"", ev.startDate);
            break;
        }
    } @catch (NSException *e) {
        CGLog(@"Lịch: lỗi %@", e.reason);
    }
}

// ---------- 0.2.0: hồ sơ sạc theo Wi-Fi ----------
static NSString *CurrentSSID(void) {
    static void *lib = NULL;
    static CFArrayRef (*copyIfs)(void) = NULL;
    static CFDictionaryRef (*copyInfo)(CFStringRef) = NULL;
    if (!lib) {
        lib = dlopen("/System/Library/Frameworks/CaptiveNetwork.framework/CaptiveNetwork", RTLD_LAZY);
        if (lib) {
            copyIfs = (CFArrayRef (*)(void))dlsym(lib, "CNCopySupportedInterfaces");
            copyInfo = (CFDictionaryRef (*)(CFStringRef))dlsym(lib, "CNCopyCurrentNetworkInfo");
        }
    }
    if (!copyIfs || !copyInfo) return nil;
    NSArray *ifs = (__bridge_transfer NSArray *)copyIfs();
    for (NSString *ifn in ifs) {
        NSDictionary *info = (__bridge_transfer NSDictionary *)copyInfo((__bridge CFStringRef)ifn);
        NSString *ssid = info[@"SSID"];
        if (ssid.length) return ssid;
    }
    return nil;
}

static void CheckWiFiContext(NSDictionary *p) {
    NSString *home = p[K_HOME_WIFI];
    if (![home isKindOfClass:[NSString class]] || !home.length) return;
    NSString *ssid = CurrentSSID();
    if (!ssid) return;
    int ctx = 0;
    if ([ssid isEqualToString:home]) ctx = p[K_HOME_LIMIT] ? [p[K_HOME_LIMIT] intValue] : 80;
    else if (PB(p, K_AWAY_FULL, NO)) ctx = 100;
    int old = [p[K_CTX_LIMIT] intValue];
    if (ctx != old) {
        SetPref(K_CTX_LIMIT, @(ctx));
        SetPref(K_CTX_STAMP, @([[NSDate date] timeIntervalSince1970]));
        CGLog(@"Wi-Fi '%@' (nhà: '%@') => mức hiệu lực %@", ssid, home, ctx ? @(ctx) : @"thường");
    } else {
        SetPref(K_CTX_STAMP, @([[NSDate date] timeIntervalSince1970])); // gia hạn mốc
    }
    gLastCtxSSID = ssid;
}

// ---------- 0.2.1: Làm mát khi sạc — phần SpringBoard ----------
// Daemon lo phần sạc chậm theo nhịp; phần này lo các yếu tố phía hệ thống:
// giảm CPU app nền ngốn, Chế độ nguồn điện thấp, giảm độ sáng, chế độ máy bay.
// Mọi thay đổi đều được khôi phục nguyên trạng khi pin nguội hoặc rút sạc.
static BOOL SetAirplaneMode(BOOL on) {
    Class c = objc_getClass("SBTelephonyManager");
    if (!c) { CGLog(@"làm mát: không thấy SBTelephonyManager"); return NO; }
    id mgr = nil;
    if ([c respondsToSelector:@selector(sharedTelephonyManager)])
        mgr = ((id (*)(id, SEL))objc_msgSend)(c, @selector(sharedTelephonyManager));
    SEL sel = NSSelectorFromString(@"setIsInAirplaneMode:");
    if (mgr && [mgr respondsToSelector:sel]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(mgr, sel, on);
        CGLog(@"làm mát: chế độ máy bay -> %d", on);
        return YES;
    }
    CGLog(@"làm mát: SBTelephonyManager không có setIsInAirplaneMode:");
    return NO;
}

static float CurrentBrightness(void) {
    typedef float (*GetFn)(void);
    static GetFn getFn = NULL;
    if (!getFn) getFn = (GetFn)dlsym(RTLD_DEFAULT, "BKSDisplayBrightnessGet");
    return getFn ? getFn() : -1;
}

static BOOL SetBrightness(float level) {
    typedef void (*SetFn)(float, int);
    static SetFn setFn = NULL;
    if (!setFn) setFn = (SetFn)dlsym(RTLD_DEFAULT, "BKSDisplayBrightnessSet");
    if (!setFn) return NO;
    setFn(level, 0);
    return YES;
}

// Chỉ giảm ưu tiên CPU (không đóng băng) cho app nền ngốn CPU — an toàn khi máy đang mở.
static void CoolThrottleApps(NSDictionary *p) {
    NSArray *except = p[K_EXCEPT] ?: @[];
    NSArray *apps = RunningApps();
    NSDictionary *cpu = SampleAppCPU(apps, except);
    if (!cpu) return; // đo không được hoặc không app nào ngốn thật: không đụng gì
    int level = p[K_S_CPU_LEVEL] ? [p[K_S_CPU_LEVEL] intValue] : 15;
    if (!gCoolThrottled) gCoolThrottled = [NSMutableArray array];
    for (SBApplication *app in apps) {
        NSString *bid; int pid;
        if (!AppIsCandidate(app, except, &bid, &pid)) continue;
        if ([cpu[@(pid)] doubleValue] < level) continue;
        if (setpriority(PRIO_DARWIN_PROCESS, pid, PRIO_DARWIN_BG) == 0) {
            [gCoolThrottled addObject:@(pid)];
            CGLog(@"làm mát: giảm CPU %@ (%.1f%% nền)", bid, [cpu[@(pid)] doubleValue]);
        }
    }
}

static void HandleCooling(NSDictionary *p, NSDictionary *st) {
    BOOL active = PB(p, K_COOL_ON, NO) && [st[S_COOL] boolValue];
    double temp = [st[S_TEMP] doubleValue];
    int coolTemp = p[K_COOL_TEMP] ? [p[K_COOL_TEMP] intValue] : 40;

    if (active && !gCoolWasActive) {
        CGLog(@"làm mát phía hệ thống: BẬT (pin %.1f°C)", temp);
        if (PB(p, K_COOL_NOTIFY, YES))
            ShowNotice(@"ChargeGuard — Làm mát", [NSString stringWithFormat:@"Pin nóng %.0f°C, đang bật các biện pháp làm mát khi sạc.", temp]);
        if (PB(p, K_COOL_APPS, YES) && !gActive) CoolThrottleApps(p);
        if (PB(p, K_COOL_LPM, YES) && ![[NSProcessInfo processInfo] isLowPowerModeEnabled]) {
            SetLowPower(YES); gCoolDidLPM = YES;
        }
        if (PB(p, K_COOL_DIM, NO)) {
            float cur = CurrentBrightness();
            float lv = (p[K_COOL_DIMLV] ? [p[K_COOL_DIMLV] intValue] : 40) / 100.0f;
            if (cur > lv && SetBrightness(lv)) {
                gCoolPrevBright = cur;
                CGLog(@"làm mát: giảm độ sáng %.2f -> %.2f", cur, lv);
            }
        }
    }
    // Nóng hơn nữa (ngưỡng + 3°C) mới tính tới chế độ máy bay, và chỉ khi đã bật sẵn tuỳ chọn này
    if (active && !gCoolDidAirplane && PB(p, K_COOL_AIR, NO) && temp >= coolTemp + 3) {
        if (SetAirplaneMode(YES)) gCoolDidAirplane = YES;
    }
    if (!active && gCoolWasActive) {
        CGLog(@"làm mát phía hệ thống: TẮT, khôi phục mọi thứ");
        if (gCoolDidLPM) { SetLowPower(NO); gCoolDidLPM = NO; }
        if (gCoolPrevBright >= 0) { SetBrightness(gCoolPrevBright); gCoolPrevBright = -1; }
        if (gCoolDidAirplane) { SetAirplaneMode(NO); gCoolDidAirplane = NO; }
        for (NSNumber *pidN in gCoolThrottled) setpriority(PRIO_DARWIN_PROCESS, pidN.intValue, 0);
        [gCoolThrottled removeAllObjects];
        if (PB(p, K_COOL_NOTIFY, YES))
            ShowNotice(@"ChargeGuard — Làm mát", @"Pin đã nguội, đã tắt các biện pháp làm mát.");
    }
    gCoolWasActive = active;
}

// ---------- 0.3.0: Engine đóng băng app nền theo mức hồ sơ ----------
// Quyết định dựa trên trạng thái app (processState.visibility — đọc rất rẻ)
// cộng mốc thời gian app rơi xuống nền, kiểm tra mỗi 30 giây. KHÔNG quét
// proc_pidinfo ở đường này (đó là việc của vòng CPU riêng, đã giãn thưa).
// Mọi API riêng đều qua respondsToSelector: nếu không app nào đọc được trạng
// thái thì engine tự tắt hẳn và ghi log, không đoán bừa.
static int CGAppVisibility(SBApplication *app) {
    if (![app respondsToSelector:@selector(processState)]) return -1;
    id st = ((id (*)(id, SEL))objc_msgSend)(app, @selector(processState));
    if (!st || ![st respondsToSelector:@selector(visibility)]) return -1;
    return ((int (*)(id, SEL))objc_msgSend)(st, @selector(visibility)); // 1 = nền, 2 = trước mặt
}

static NSString *CGFrontmostBid(void) {
    id shared = [UIApplication sharedApplication];
    SEL sel = NSSelectorFromString(@"_accessibilityFrontMostApplication");
    if (![shared respondsToSelector:sel]) return nil;
    id app = ((id (*)(id, SEL))objc_msgSend)(shared, sel);
    if ([app respondsToSelector:@selector(bundleIdentifier)]) return [app bundleIdentifier];
    return nil;
}

static BOOL CGCallActiveNow(void) {
    Class tc = objc_getClass("TUCallCenter");
    if (tc && [tc respondsToSelector:@selector(sharedInstance)]) {
        id cc = ((id (*)(id, SEL))objc_msgSend)(tc, @selector(sharedInstance));
        SEL s = NSSelectorFromString(@"currentCallCount");
        if ([cc respondsToSelector:s]) return ((long (*)(id, SEL))objc_msgSend)(cc, s) > 0;
    }
    return NO;
}

// Đang phát nhạc/video nền thì engine tạm dừng toàn bộ (bảo thủ: chưa xác định
// chắc chắn được app nào đang phát thì không đóng băng app nào cả).
static void CGRefreshMediaPlaying(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    typedef void (*GetPlaying)(dispatch_queue_t, void (^)(Boolean));
    GetPlaying fn = h ? (GetPlaying)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") : NULL;
    if (!fn) { gMediaPlaying = NO; return; }
    fn(dispatch_get_main_queue(), ^(Boolean playing) { gMediaPlaying = playing; });
}

static void CGWriteFrozenFile(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *bid in gFrozenApps) {
        NSDictionary *rec = gFrozenApps[bid];
        [a addObject:@{@"bundleID": bid, @"pid": rec[@"pid"] ?: @0, @"since": rec[@"since"] ?: @0}];
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:[CG_FROZEN_PATH stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [a writeToFile:CG_FROZEN_PATH atomically:YES];
    chmod([CG_FROZEN_PATH fileSystemRepresentation], 0666);
}

static void CGUnfreezeApp(NSString *bid, NSString *why) {
    NSDictionary *rec = gFrozenApps[bid];
    if (!rec) return;
    kill([rec[@"pid"] intValue], SIGCONT);
    [gFrozenApps removeObjectForKey:bid];
    CGLog(@"thả đóng băng %@ (%@)", bid, why);
    CGWriteFrozenFile();
}

static void UnfreezeEngineApps(NSString *why) {
    if (!gFrozenApps.count) return;
    for (NSString *bid in [gFrozenApps allKeys]) {
        kill([gFrozenApps[bid][@"pid"] intValue], SIGCONT);
        CGLog(@"thả đóng băng %@ (%@)", bid, why);
    }
    [gFrozenApps removeAllObjects];
    CGWriteFrozenFile();
}

// Tự học app hay dùng: đếm số lần app ra trước mặt trong ngày; từ 5 lần/ngày
// thì app vào danh sách luôn được sống (hiện công khai trong khoá learnedApps).
static void CGCountActivation(NSString *bid) {
    if (!bid || CGHardWhitelisted(bid)) return;
    NSMutableDictionary *st = [NSMutableDictionary dictionaryWithContentsOfFile:CG_LEARN_PATH];
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"yyyy-MM-dd";
    NSString *today = [df stringFromDate:[NSDate date]];
    if (![st isKindOfClass:[NSMutableDictionary class]] || ![st[@"day"] isEqualToString:today])
        st = [@{@"day": today, @"counts": @{}} mutableCopy];
    NSMutableDictionary *counts = [st[@"counts"] mutableCopy] ?: [NSMutableDictionary dictionary];
    int n = [counts[bid] intValue] + 1;
    counts[bid] = @(n);
    st[@"counts"] = counts;
    [[NSFileManager defaultManager] createDirectoryAtPath:[CG_LEARN_PATH stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [st writeToFile:CG_LEARN_PATH atomically:YES];
    if (n >= 5) {
        NSMutableArray *learned = [NSMutableArray arrayWithArray:(Prefs()[K_LEARNED_APPS] ?: @[])];
        if (![learned containsObject:bid]) {
            [learned addObject:bid];
            SetPref(K_LEARNED_APPS, learned);
            CGLog(@"tự học: %@ mở %d lần/ngày -> thêm vào danh sách luôn được sống", bid, n);
        }
    }
}

static BOOL CGInHourWindow(int startH, int endH) {
    if (startH == endH) return NO;
    NSInteger h = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
    if (startH < endH) return h >= startH && h < endH;
    return h >= startH || h < endH;
}

// Mức hồ sơ hiệu lực: lịch đêm ép lên Siêu; pin còn trên ngưỡng cổng thì Siêu
// hạ xuống Cân bằng cho mượt (Phần 6 của thiết kế 0.3.0).
static int CGEffectiveProfile(NSDictionary *p) {
    int prof = p[K_PROFILE] ? [p[K_PROFILE] intValue] : 0;
    if (PB(p, K_SAVE_NIGHT_ON, NO) &&
        CGInHourWindow(p[K_SAVE_NIGHT_START] ? [p[K_SAVE_NIGHT_START] intValue] : 22,
                       p[K_SAVE_NIGHT_END] ? [p[K_SAVE_NIGHT_END] intValue] : 6))
        prof = 3;
    int gate = p[K_SAVE_BATT_GATE] ? [p[K_SAVE_BATT_GATE] intValue] : 50;
    if (gate > 0 && prof == 3 && [Status()[S_PERCENT] intValue] > gate) prof = 2;
    return prof;
}

// ---------- 0.3.3: Vùng bị giới hạn — dọn bộ nhớ đệm thuần khi thoát app ----------
// App trong vùng KHÔNG bị đóng băng, KHÔNG bị đóng. Mỗi khi người dùng rời
// khỏi app (app khác ra trước mặt, về màn hình chính, khoá máy), tweak hẹn
// 10 giây sau sẽ dọn đúng TẦNG ĐỆM THUẦN của app đó: nội dung thư mục tmp và
// các kho cache do HỆ THỐNG quản lý (NSURLCache + 3 thư mục WebKit framework
// đích danh). TUYỆT ĐỐI không đụng Documents, Library/Application Support,
// Library/Preferences, Library/WebKit và mọi thư mục con khác của
// Library/Caches — có app để lẫn file đã tải ở đó, người dùng cấm đụng.
// Mọi đường xoá đều kiểm tra tiền tố container trước khi xoá, không đoán bừa.
static NSMutableDictionary<NSString *, NSNumber *> *gZoneGen = nil;        // bid -> thế hệ lịch dọn (tăng = huỷ lịch cũ)
static NSMutableDictionary<NSString *, NSNumber *> *gZoneLastClean = nil;  // bid -> mốc lần dọn gần nhất (chặn 1 lần/5 phút)
static NSMutableDictionary<NSString *, NSString *> *gZoneContainers = nil; // bid -> đường container đã dò được
static NSString *gZoneFrontBid = nil;                                      // app trước mặt gần nhất engine thấy

static dispatch_queue_t CGZoneQueue(void) {
    static dispatch_queue_t q = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.chargeguard.zoneclean", DISPATCH_QUEUE_SERIAL); });
    return q;
}

// Dò đường container dữ liệu của app: ưu tiên LSApplicationProxy (API riêng,
// mọi lời gọi đều có guard respondsToSelector); không được thì quét thư mục
// Containers khớp MCMMetadataIdentifier trong file metadata của hệ thống.
// Dò được thì nhớ lại trong RAM. Không thấy thì trả nil — nơi gọi bỏ qua và
// ghi log, TUYỆT ĐỐI không đoán đường dẫn.
static NSString *CGZoneContainerForBid(NSString *bid) {
    if (!gZoneContainers) gZoneContainers = [NSMutableDictionary dictionary];
    if (gZoneContainers[bid]) return gZoneContainers[bid];
    NSString *found = nil;
    Class pc = objc_getClass("LSApplicationProxy");
    SEL mkSel = NSSelectorFromString(@"applicationProxyForIdentifier:");
    if (pc && [pc respondsToSelector:mkSel]) {
        id proxy = ((id (*)(id, SEL, id))objc_msgSend)(pc, mkSel, bid);
        SEL urlSel = NSSelectorFromString(@"dataContainerURL");
        if (proxy && [proxy respondsToSelector:urlSel]) {
            NSURL *u = ((NSURL * (*)(id, SEL))objc_msgSend)(proxy, urlSel);
            if ([u isKindOfClass:[NSURL class]] && u.path.length) found = u.path;
        }
    }
    if (!found) {
        NSString *base = @"/var/mobile/Containers/Data/Application";
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *entry in [fm contentsOfDirectoryAtPath:base error:nil]) {
            NSString *dir = [base stringByAppendingPathComponent:entry];
            NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:
                [dir stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"]];
            if ([meta[@"MCMMetadataIdentifier"] isEqualToString:bid]) { found = dir; break; }
        }
    }
    if (found) gZoneContainers[bid] = found;
    return found;
}

static unsigned long long CGZoneSizeOfPath(NSFileManager *fm, NSString *path) {
    NSDictionary *attr = [fm attributesOfItemAtPath:path error:nil];
    if (!attr) return 0;
    if (![attr.fileType isEqualToString:NSFileTypeDirectory]) return attr.fileSize;
    unsigned long long total = 0;
    NSDirectoryEnumerator *en = [fm enumeratorAtPath:path];
    NSString *rel;
    while ((rel = [en nextObject])) {
        NSDictionary *a = [fm attributesOfItemAtPath:[path stringByAppendingPathComponent:rel] error:nil];
        if (a && ![a.fileType isEqualToString:NSFileTypeDirectory]) total += a.fileSize;
    }
    return total;
}

// Xoá một file hoặc cả cây thư mục, trả số byte giải phóng được. Đường xoá
// PHẢI nằm trong container (kiểm tra tiền tố sau khi chuẩn hoá) mới xoá.
static unsigned long long CGZoneDeletePath(NSFileManager *fm, NSString *path, NSString *container) {
    NSString *std = [path stringByStandardizingPath];
    NSString *prefix = [[container stringByStandardizingPath] stringByAppendingString:@"/"];
    if (![std hasPrefix:prefix]) return 0;
    if (![fm fileExistsAtPath:std]) return 0;
    unsigned long long size = CGZoneSizeOfPath(fm, std);
    return [fm removeItemAtPath:std error:nil] ? size : 0;
}

static void CGZoneRecordClean(NSString *bid, unsigned long long bytes) {
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"yyyy-MM-dd";
    NSString *today = [df stringFromDate:[NSDate date]];
    NSMutableDictionary *st = [[NSDictionary dictionaryWithContentsOfFile:CG_CLEANSTATS_PATH] mutableCopy];
    if (!st || ![st[@"date"] isEqualToString:today])
        st = [@{@"date": today, @"bytesToday": @0, @"perApp": @{}} mutableCopy];
    st[@"bytesToday"] = @([st[@"bytesToday"] unsignedLongLongValue] + bytes);
    NSMutableDictionary *per = [st[@"perApp"] mutableCopy] ?: [NSMutableDictionary dictionary];
    per[bid] = @([per[bid] unsignedLongLongValue] + bytes);
    st[@"perApp"] = per;
    [[NSFileManager defaultManager] createDirectoryAtPath:[CG_CLEANSTATS_PATH stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [st writeToFile:CG_CLEANSTATS_PATH atomically:YES];
    chmod([CG_CLEANSTATS_PATH fileSystemRepresentation], 0666);
}

// Chạy trên hàng đợi riêng (không chặn luồng chính của SpringBoard).
static void CGZoneDoClean(NSString *bid) {
    if ([bid isEqualToString:@"com.chargeguard.app"]) return;
    if (CGHardWhitelisted(bid)) return;   // phòng thủ: giao diện app đã chặn sẵn
    NSString *container = CGZoneContainerForBid(bid);
    if (!container) { CGLog(@"dọn đệm: không tìm thấy container của %@", bid); return; }
    NSFileManager *fm = [NSFileManager defaultManager];
    unsigned long long freed = 0;
    // (1) tmp: xoá toàn bộ nội dung, giữ lại chính thư mục tmp.
    NSString *tmpDir = [container stringByAppendingPathComponent:@"tmp"];
    for (NSString *child in [fm contentsOfDirectoryAtPath:tmpDir error:nil])
        freed += CGZoneDeletePath(fm, [tmpDir stringByAppendingPathComponent:child], container);
    NSString *caches = [[container stringByAppendingPathComponent:@"Library"] stringByAppendingPathComponent:@"Caches"];
    // (2) kho NSURLCache theo bundle id: 3 file Cache.db + thư mục fsCachedData.
    NSString *own = [caches stringByAppendingPathComponent:bid];
    for (NSString *f in @[@"Cache.db", @"Cache.db-shm", @"Cache.db-wal"])
        freed += CGZoneDeletePath(fm, [own stringByAppendingPathComponent:f], container);
    freed += CGZoneDeletePath(fm, [own stringByAppendingPathComponent:@"fsCachedData"], container);
    // (3) kho NSURLCache kiểu cũ nằm thẳng trong Library/Caches.
    for (NSString *f in @[@"Cache.db", @"Cache.db-shm", @"Cache.db-wal"])
        freed += CGZoneDeletePath(fm, [caches stringByAppendingPathComponent:f], container);
    freed += CGZoneDeletePath(fm, [caches stringByAppendingPathComponent:@"fsCachedData"], container);
    // (4) cache của framework WebKit — CHỈ 3 tên đích danh này.
    for (NSString *f in @[@"com.apple.WebKit.Networking", @"com.apple.WebKit.WebContent", @"com.apple.WebKit.GPU"])
        freed += CGZoneDeletePath(fm, [caches stringByAppendingPathComponent:f], container);
    if (freed > 0) CGZoneRecordClean(bid, freed);
    CGLog(@"dọn đệm %@: giải phóng %.1f MB", bid, freed / 1048576.0);
}

static void CGZoneScheduleClean(NSString *bid) {
    if (!bid.length) return;
    if (!gZoneGen) gZoneGen = [NSMutableDictionary dictionary];
    if (!gZoneLastClean) gZoneLastClean = [NSMutableDictionary dictionary];
    double now = [[NSDate date] timeIntervalSince1970];
    if (now - [gZoneLastClean[bid] doubleValue] < 300) return;   // tối đa 1 lần dọn / 5 phút / app
    int gen = [gZoneGen[bid] intValue] + 1;
    gZoneGen[bid] = @(gen);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([gZoneGen[bid] intValue] != gen) return;             // lịch đã bị huỷ hoặc thay
        if ([CGFrontmostBid() isEqualToString:bid]) return;      // app đã quay lại trước mặt
        if (CGCallActiveNow()) return;                           // đang có cuộc gọi: bỏ qua lặng lẽ
        CGRefreshMediaPlaying();
        if (gMediaPlaying) return;                               // đang phát nhạc/video: bỏ qua lặng lẽ
        double t = [[NSDate date] timeIntervalSince1970];
        if (t - [gZoneLastClean[bid] doubleValue] < 300) return;
        gZoneLastClean[bid] = @(t);
        dispatch_async(CGZoneQueue(), ^{ CGZoneDoClean(bid); });
    });
}

// Theo dõi app trước mặt bằng cùng nguồn dữ liệu của engine đóng băng
// (CGFrontmostBid, nhịp 30 giây của vòng đóng băng). App rời trước mặt thì
// hẹn dọn đệm nếu nó thuộc vùng giới hạn; app quay lại thì huỷ lịch của nó.
static void CGZoneTrackFront(void) {
    NSString *front = CGFrontmostBid();
    BOOL same = (!front && !gZoneFrontBid) || (front && gZoneFrontBid && [front isEqualToString:gZoneFrontBid]);
    if (same) return;
    NSString *left = gZoneFrontBid;
    if (front && gZoneGen[front]) gZoneGen[front] = @([gZoneGen[front] intValue] + 1);
    gZoneFrontBid = [front copy];
    if (!left.length) return;
    NSDictionary *p = Prefs();
    NSArray *zone = [p[K_ZONE_APPS] isKindOfClass:[NSArray class]] ? p[K_ZONE_APPS] : @[];
    if ([zone containsObject:left]) CGZoneScheduleClean(left);
}

static void CGFreezeCheck(void) {
    CGZoneTrackFront();   // 0.3.3: dọn đệm vùng giới hạn chạy độc lập với engine đóng băng
    if (gEngineDead) return;
    NSDictionary *p = Prefs();
    if (!PB(p, K_SAVE_ON, NO) || !PB(p, K_S_FREEZE, NO)) { UnfreezeEngineApps(@"đã tắt tiết kiệm/đóng băng"); return; }
    if (CGCallActiveNow()) return;                 // đang có cuộc gọi: không đụng gì
    CGRefreshMediaPlaying();
    if (gMediaPlaying) return;                     // đang phát nhạc/video nền: tạm dừng đóng băng
    NSString *front = CGFrontmostBid();
    NSArray *games = [p[K_GAME_APPS] isKindOfClass:[NSArray class]] ? p[K_GAME_APPS] : @[];
    if (front && [games containsObject:front]) return; // game đang mở: nới toàn bộ cơ chế siết
    if (front && ![front isEqualToString:gFrontBid]) {
        CGCountActivation(front);
        gFrontBid = [front copy];
    }

    int prof = CGEffectiveProfile(p);
    // 0.3.3: ĐÓNG BĂNG CHỈ CÒN Ở MỨC SIÊU (theo quyết định của người dùng —
    // đóng băng lâu dễ làm app bị hệ thống giết giữa chừng rồi mở lại như bị
    // văng; giới hạn nhẹ nhàng chuyển sang Vùng bị giới hạn dọn đệm). Mức
    // dưới Siêu: thả hết app engine đang giữ, xoá mốc nền rồi nằm yên.
    if (prof < 3) {
        UnfreezeEngineApps(@"mức hiện tại không đóng băng (chỉ Siêu mới đóng băng)");
        [gBgSince removeAllObjects];
        return;
    }
    // 0.3.2: tự siết khi máy nóng — nhiệt lấy từ file trạng thái của daemon
    // (S_TEMP = tempC). Nóng tới ngưỡng thì rút ngắn chờ đóng băng của Siêu
    // còn 1 phút; nguội thì tự trả về bình thường. Chỉ ghi log khi trạng
    // thái siết thay đổi, không spam mỗi vòng kiểm tra. (0.3.3: chỉ còn áp
    // dụng cho Siêu vì Tiết kiệm không đóng băng nữa.)
    double cgTemp = [Status()[S_TEMP] doubleValue];
    int tightenTemp = p[K_HEAT_TIGHTEN_TEMP] ? [p[K_HEAT_TIGHTEN_TEMP] intValue] : 40;
    if (tightenTemp < 38) tightenTemp = 38;
    if (tightenTemp > 45) tightenTemp = 45;
    BOOL wantTighten = PB(p, K_HEAT_TIGHTEN, YES) && cgTemp >= tightenTemp;
    if (wantTighten != gHeatTightened) {
        gHeatTightened = wantTighten;
        if (wantTighten)
            CGLog(@"tự siết khi nóng: BẬT (pin %.1f°C, ngưỡng %d°C) — rút ngắn chờ đóng băng (Siêu còn 1 phút)", cgTemp, tightenTemp);
        else
            CGLog(@"tự siết khi nóng: TẮT (pin %.1f°C) — thời gian chờ đóng băng về bình thường", cgTemp);
    }
    int delayMin = 3;                              // 0.3.3: chỉ còn Siêu đóng băng, chờ 3 phút ở nền
    if (gHeatTightened) delayMin = 1;              // tự siết khi nóng: Siêu còn 1 phút
    NSArray *except = [p[K_EXCEPT] isKindOfClass:[NSArray class]] ? p[K_EXCEPT] : @[];
    NSArray *learned = [p[K_LEARNED_APPS] isKindOfClass:[NSArray class]] ? p[K_LEARNED_APPS] : @[];
    NSArray *zone = [p[K_ZONE_APPS] isKindOfClass:[NSArray class]] ? p[K_ZONE_APPS] : @[];
    NSDictionary *perApp = [p[K_FREEZE_PER_APP] isKindOfClass:[NSDictionary class]] ? p[K_FREEZE_PER_APP] : @{};
    double now = [[NSDate date] timeIntervalSince1970];
    NSArray *apps = RunningApps();
    NSMutableSet *seen = [NSMutableSet set];
    BOOL anyReadable = NO;

    for (SBApplication *app in apps) {
        NSString *bid = [app respondsToSelector:@selector(bundleIdentifier)] ? [app bundleIdentifier] : nil;
        if (!bid) continue;
        [seen addObject:bid];
        int pid = [app respondsToSelector:@selector(pid)] ? [app pid] : 0;
        BOOL never = CGHardWhitelisted(bid) || [except containsObject:bid] || [learned containsObject:bid]
                     || [zone containsObject:bid]   // 0.3.3: app vùng giới hạn không bao giờ bị đóng băng
                     || (perApp[bid] && [perApp[bid] intValue] == 2);
        if (never) {
            if (gFrozenApps[bid]) CGUnfreezeApp(bid, @"nằm trong danh sách luôn được sống");
            [gBgSince removeObjectForKey:bid];
            continue;
        }
        int vis = CGAppVisibility(app);
        if (vis >= 0) anyReadable = YES;
        if (vis == 2 || (front && [bid isEqualToString:front])) {
            if (gFrozenApps[bid]) CGUnfreezeApp(bid, @"app ra trước mặt");
            [gBgSince removeObjectForKey:bid];
            continue;
        }
        if (vis != 1 || pid <= 1) continue;              // không rõ trạng thái thì không đụng
        if ([bid hasPrefix:@"com.apple."]) continue;     // app hệ thống của Apple: engine không đóng băng
        if (gFrozenApps[bid]) {
            if ([gFrozenApps[bid][@"pid"] intValue] != pid) { // app đã khởi động lại với pid mới
                [gFrozenApps removeObjectForKey:bid];
                CGWriteFrozenFile();
            } else continue;
        }
        if (!gBgSince[bid]) { gBgSince[bid] = @(now); continue; }
        // 0.3.3: khoá freezePerApp cũ chỉ còn đọc tương thích — giá trị 2 đã
        // xử lý ở chuỗi miễn trừ ở trên; 0 và 3 hiểu như 1 (theo mức chung).
        // Hành vi đóng hẳn (SIGTERM) của giá trị 3 đã GỠ hẳn ở 0.3.3.
        int myDelay = delayMin;
        if (now - [gBgSince[bid] doubleValue] >= myDelay * 60.0) {
            if (kill(pid, SIGSTOP) == 0) {
                gFrozenApps[bid] = @{@"pid": @(pid), @"since": @(now)};
                CGLog(@"đóng băng nền %@ (%d) — ở nền %d phút, hồ sơ %d", bid, pid, myDelay, prof);
                CGWriteFrozenFile();
            }
        }
    }

    if (apps.count && !anyReadable) {
        gEngineDead = YES;
        CGLog(@"đóng băng nền: không đọc được trạng thái app (processState/visibility) trên bản iOS này — engine tự tắt, các cơ chế tiết kiệm cũ vẫn chạy");
        UnfreezeEngineApps(@"engine tự tắt");
        return;
    }
    BOOL dirty = NO;
    for (NSString *bid in [gFrozenApps allKeys]) if (![seen containsObject:bid]) { [gFrozenApps removeObjectForKey:bid]; dirty = YES; }
    for (NSString *bid in [gBgSince allKeys]) if (![seen containsObject:bid]) [gBgSince removeObjectForKey:bid];
    if (dirty) CGWriteFrozenFile();
}

// ---------- 0.3.2: Giảm sáng theo nhiệt ----------
// Pin nóng tới ngưỡng tự bảo vệ của daemon (selfTemp) thì hạ trần độ sáng
// màn hình xuống mức người dùng đặt; pin nguội dưới ngưỡng 2°C, hoặc tắt
// tuỳ chọn, thì trả lại đúng độ sáng trước đó. Dùng chung đường
// BKSDisplayBrightness với tính năng làm mát khi sạc: nếu làm mát đang giữ
// độ sáng (gCoolPrevBright >= 0) thì tính năng này không đụng vào nữa —
// khi cần khôi phục trong lúc làm mát đang giữ, nó bàn giao mức gốc cho
// phía làm mát trả hộ lúc kết thúc, không giành nhau.
static void HandleBrightHeat(NSDictionary *p, NSDictionary *st) {
    BOOL on = PB(p, K_BRIGHT_HEAT, NO);
    double temp = [st[S_TEMP] doubleValue];
    int selfTemp = p[K_SELF_TEMP] ? [p[K_SELF_TEMP] intValue] : 42;
    if (selfTemp < 38) selfTemp = 38;
    if (selfTemp > 48) selfTemp = 48;
    if (gBrightHeatActive && (!on || temp <= selfTemp - 2)) {
        if (gCoolPrevBright >= 0) {
            if (gBrightHeatPrev >= 0) gCoolPrevBright = gBrightHeatPrev; // làm mát trả về mức gốc khi xong
        } else if (gBrightHeatPrev >= 0) {
            SetBrightness(gBrightHeatPrev);
        }
        CGLog(@"giảm sáng theo nhiệt: TẮT, trả độ sáng về %.2f (pin %.1f°C)", gBrightHeatPrev, temp);
        gBrightHeatPrev = -1;
        gBrightHeatActive = NO;
        return;
    }
    if (!on || gBrightHeatActive) return;
    if (temp < selfTemp) return;
    if (gCoolPrevBright >= 0) return; // làm mát khi sạc đang giữ độ sáng — không giành
    float cur = CurrentBrightness();
    int capPct = p[K_BRIGHT_HEAT_CAP] ? [p[K_BRIGHT_HEAT_CAP] intValue] : 70;
    if (capPct < 50) capPct = 50;
    if (capPct > 90) capPct = 90;
    float cap = capPct / 100.0f;
    if (cur > cap && SetBrightness(cap)) {
        gBrightHeatPrev = cur;
        gBrightHeatActive = YES;
        CGLog(@"giảm sáng theo nhiệt: BẬT, hạ trần độ sáng %.2f -> %.2f (pin %.1f°C, ngưỡng %d°C)", cur, cap, temp, selfTemp);
    }
}

// ---------- 0.3.2: Giảm hiệu ứng kính mờ ở mức Tiết kiệm/Siêu ----------
// Bật Giảm trong suốt của hệ thống (API riêng của Accessibility, dò bằng
// dlsym — thiếu ký hiệu thì ghi log một lần rồi bỏ qua, không bao giờ sập).
// Giá trị gốc của người dùng được ghi lại ở lần áp dụng đầu tiên và trả lại
// nguyên vẹn khi rời mức Tiết kiệm/Siêu hoặc tắt tuỳ chọn.
typedef BOOL (*CGAXSGetFn)(void);
typedef void (*CGAXSSetFn)(BOOL);
static void HandleReduceBlur(NSDictionary *p) {
    static CGAXSGetFn axGet = NULL;
    static CGAXSSetFn axSet = NULL;
    static BOOL axTried = NO;
    if (!axTried) {
        axTried = YES;
        void *lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY);
        if (lib) {
            axGet = (CGAXSGetFn)dlsym(lib, "_AXSReduceTransparencyEnabled");
            axSet = (CGAXSSetFn)dlsym(lib, "_AXSSetReduceTransparencyEnabled");
        }
        if (!axGet || !axSet) {
            axGet = (CGAXSGetFn)dlsym(RTLD_DEFAULT, "_AXSReduceTransparencyEnabled");
            axSet = (CGAXSSetFn)dlsym(RTLD_DEFAULT, "_AXSSetReduceTransparencyEnabled");
        }
    }
    if (!axGet || !axSet) {
        if (!gBlurSymLogged) {
            gBlurSymLogged = YES;
            CGLog(@"giảm kính mờ: không thấy API Giảm trong suốt (_AXSReduceTransparencyEnabled) trên bản iOS này — bỏ qua tuỳ chọn này");
        }
        return;
    }
    int prof = CGEffectiveProfile(p);
    BOOL want = PB(p, K_REDUCE_BLUR, NO) && (prof == 2 || prof == 3);
    if (want && !gBlurApplied) {
        if (!gBlurHaveOrig) { gBlurOrig = axGet(); gBlurHaveOrig = YES; }
        axSet(YES);
        gBlurApplied = YES;
        CGLog(@"giảm kính mờ: BẬT Giảm trong suốt của hệ thống (hồ sơ %d, giá trị gốc của máy: %d)", prof, gBlurOrig);
    } else if (!want && gBlurApplied) {
        axSet(gBlurOrig);
        gBlurApplied = NO;
        CGLog(@"giảm kính mờ: TẮT, trả Giảm trong suốt về giá trị gốc (%d)", gBlurOrig);
    }
}

// ---------- 0.3.2: hệ số tăng tốc hiệu ứng ----------
// Nạp từ prefs ở %ctor và làm mới ở vòng định kỳ; móc UIView chỉ đọc biến
// này, không đọc file ở mỗi lần chạy hiệu ứng.
static void CGUpdateAnimFactor(NSDictionary *p) {
    if (!PB(p, K_ANIM_SPEED, NO)) { gAnimFactor = 1.0; return; }
    double f = (p[K_ANIM_SPEED_VAL] ? [p[K_ANIM_SPEED_VAL] intValue] : 14) / 10.0;
    if (f < 1.0) f = 1.0;
    if (f > 2.0) f = 2.0;
    gAnimFactor = f;
}

// ---------- Vòng kiểm tra định kỳ ----------
static void PeriodicTick(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:CG_RESTORE_FLAG]) {
        [fm removeItemAtPath:CG_RESTORE_FLAG error:nil];
        RestoreAll(@"nút Khôi phục");
    }
    NSDictionary *p = Prefs(), *st = Status();
    // 0.3.0: không tính năng nào bật thì vòng này nằm yên — bản cũ chạy đủ việc
    // mỗi 30 giây kể cả khi người dùng tắt hết (một nguồn nóng máy).
    BOOL anyFeature = PB(p, K_ENABLED, NO) || PB(p, K_SAVE_ON, NO) || PB(p, K_COOL_ON, NO) || PB(p, K_NOTIFY, NO)
        || PB(p, K_LOWBAT_ON, NO) || PB(p, K_CABLE_ON, NO) || PB(p, K_OUTAGE_ON, NO) || PB(p, K_ALARM_ON, NO)
        || PB(p, K_CAL_ON, NO) || PB(p, K_BRIGHT_HEAT, NO) || PB(p, K_REDUCE_BLUR, NO) || PB(p, K_ANIM_SPEED, NO)
        || ([p[K_HOME_WIFI] isKindOfClass:[NSString class]] && [p[K_HOME_WIFI] length] > 0);
    if (!anyFeature) return;
    double now = [[NSDate date] timeIntervalSince1970];

    // thông báo chạm giới hạn (như bản cũ)
    double held = [st[@"heldAt"] doubleValue];
    if (PB(p, K_NOTIFY, NO) && held > gLastHeldNotified && [st[S_HOLDING] boolValue]) {
        gLastHeldNotified = held;
        ShowNotice(@"ChargeGuard", [NSString stringWithFormat:@"Pin đã chạm giới hạn, đang giữ ở %@%%.", st[S_PERCENT]]);
    } else if (held > gLastHeldNotified) gLastHeldNotified = held;

    if (PB(p, K_LOWBAT_ON, NO)) {
        int lvl = p[K_LOWBAT_LEVEL] ? [p[K_LOWBAT_LEVEL] intValue] : 20;
        int pct = [st[S_PERCENT] intValue];
        BOOL ext = [st[S_EXTERNAL] boolValue];
        if (!ext && pct > 0 && pct <= lvl && !gLowBatNotified) {
            gLowBatNotified = YES;
            ShowNotice(@"ChargeGuard", [NSString stringWithFormat:@"Pin còn %d%%.", pct]);
        } else if (ext || pct > lvl + 3) gLowBatNotified = NO;
    }

    // 0.2.0: daemon báo không ngắt được sạc thì nói rõ cho người dùng, một lần mỗi lần khởi động
    // 0.2.1: có công tắc riêng (notifyFail, mặc định bật)
    if (PB(p, K_NOTIFY_FAIL, YES) && [st[S_SUPPORTED] intValue] == 0 && !gFailNotified) {
        gFailNotified = YES;
        ShowNotice(@"ChargeGuard", @"Máy này không cho phần mềm ngắt sạc, giới hạn sạc không hoạt động. Xem chi tiết trong Cài đặt > ChargeGuard.");
    }
    // 0.2.0: vệ sĩ nhiệt kích hoạt
    if ([st[S_EMERG] boolValue] && !gEmergNotified) {
        gEmergNotified = YES;
        ShowNotice(@"ChargeGuard — Vệ sĩ nhiệt", [NSString stringWithFormat:@"Pin nóng %@°C, đã ngắt sạc để bảo vệ pin.", st[S_TEMP]]);
    } else if (![st[S_EMERG] boolValue]) gEmergNotified = NO;
    // 0.2.0: cáp chập chờn
    if (PB(p, K_CABLE_ON, NO)) {
        int warn = [st[S_CABLEWARN] intValue];
        int threshold = (p[K_CABLE_COUNT] ? [p[K_CABLE_COUNT] intValue] : 5) * 2;
        if (warn >= threshold && warn != gLastCableNotice) {
            gLastCableNotice = warn;
            ShowNotice(@"ChargeGuard", [NSString stringWithFormat:@"Cáp/củ sạc chập chờn: %d lần ngắt-nối trong 10 phút. Nên thay cáp.", warn / 2]);
        }
    }
    // 0.2.0: pin bất thường
    NSString *anomaly = st[S_ANOMALY];
    if ([anomaly isKindOfClass:[NSString class]] && anomaly.length && ![anomaly isEqualToString:gLastAnomalyNotice]) {
        gLastAnomalyNotice = anomaly;
        ShowNotice(@"ChargeGuard", anomaly);
    }

    // 0.2.0: mất điện + báo động rút sạc — theo dõi nguồn sạc khi màn hình tắt
    static BOOL lastExt = NO; static BOOL extInit = NO;
    BOOL ext = [st[S_EXTERNAL] boolValue];
    if (!extInit) { lastExt = ext; extInit = YES; }
    if (ext != lastExt) {
        if (!ext && gScreenOff) {
            // bị ngắt sạc trong lúc máy đang ngủ
            if (PB(p, K_ALARM_ON, NO)) {
                gAlarmArmed = YES;
                ShowNotice(@"ChargeGuard — Báo động", @"Sạc vừa bị rút khi máy đang khoá!");
                for (int i = 0; i < 3; i++) AudioServicesPlaySystemSound(1005);
            }
            if (PB(p, K_OUTAGE_ON, NO) && !gOutagePending) {
                gOutagePending = YES; gOutageStart = now;
                CGLog(@"ngắt sạc khi máy ngủ: bắt đầu tính mất điện");
            }
        }
        if (ext && gOutagePending) {
            gOutagePending = NO;
            double mins = (now - gOutageStart) / 60.0;
            int minNeed = p[K_OUTAGE_MIN] ? [p[K_OUTAGE_MIN] intValue] : 5;
            if (mins >= minNeed) {
                NSMutableArray *recs = [NSMutableArray arrayWithContentsOfFile:CG_OUTAGE_PATH];
                if (!recs) recs = [NSMutableArray array];
                [recs addObject:@{@"start": @(gOutageStart), @"minutes": @((int)mins)}];
                while (recs.count > 100) [recs removeObjectAtIndex:0];
                [recs writeToFile:CG_OUTAGE_PATH atomically:YES];
                chmod([CG_OUTAGE_PATH fileSystemRepresentation], 0666);
                ShowNotice(@"ChargeGuard", [NSString stringWithFormat:@"Vừa mất điện khoảng %d phút (điện đã có lại).", (int)mins]);
                CGLog(@"mất điện %.0f phút, đã ghi sổ", mins);
            }
        }
        lastExt = ext;
    }

    CheckCalendar(p);
    CheckWiFiContext(p);
    HandleCooling(p, st);
    HandleBrightHeat(p, st);   // 0.3.2: chạy sau làm mát để nhường quyền giữ độ sáng
    HandleReduceBlur(p);       // 0.3.2
    CGUpdateAnimFactor(p);     // 0.3.2
}

// ---------- 0.3.2: Tăng tốc hiệu ứng trong SpringBoard (thử nghiệm) ----------
// Móc các biến thể animate theo thời lượng phổ biến của UIView: thời lượng
// được chia cho hệ số người dùng chọn (1.0x-2.0x, nạp vào gAnimFactor ở
// %ctor và vòng định kỳ). Tweak chỉ nạp vào SpringBoard (plist lọc +
// %ctor kiểm tra bundle id) nên hiệu ứng trong app không bị đụng.
static NSTimeInterval CGAnimDuration(NSTimeInterval d) {
    return gAnimFactor > 1.0 ? d / gAnimFactor : d;
}

%hook UIView
+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations {
    %orig(CGAnimDuration(duration), animations);
}
+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations completion:(void (^)(BOOL finished))completion {
    %orig(CGAnimDuration(duration), animations, completion);
}
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay options:(UIViewAnimationOptions)options animations:(void (^)(void))animations completion:(void (^)(BOOL finished))completion {
    %orig(CGAnimDuration(duration), delay, options, animations, completion);
}
%end

%ctor {
    @autoreleasepool {
        if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        CGLog(@"tweak 0.3.0 nạp vào SpringBoard");
        // 0.3.2: nạp hệ số tăng tốc hiệu ứng và ghi log một lần khi nạp.
        CGUpdateAnimFactor(Prefs());
        CGLog(@"tăng tốc hiệu ứng: %@ (hệ số %.1fx)", gAnimFactor > 1.0 ? @"BẬT" : @"tắt", gAnimFactor);
        RecoverFromCrash();
        gBgSince = [NSMutableDictionary dictionary];
        gFrozenApps = [NSMutableDictionary dictionary];
        gZoneGen = [NSMutableDictionary dictionary];
        gZoneLastClean = [NSMutableDictionary dictionary];
        gZoneContainers = [NSMutableDictionary dictionary];

        int tok1, tok2;
        notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &tok1, dispatch_get_main_queue(), ^(int t) {
            uint64_t state = 0; notify_get_state(t, &state);
            ScreenChanged(state != 0);
        });
        notify_register_dispatch("com.chargeguard/restore", &tok2, dispatch_get_main_queue(), ^(int t) {
            RestoreAll(@"thông báo từ Cài đặt");
        });

        // 0.3.0: vòng định kỳ giãn từ 30 giây lên 120 giây và tự nằm yên khi
        // không tính năng nào bật (xem PeriodicTick).
        dispatch_source_t tick = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(tick, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), 120 * NSEC_PER_SEC, 5 * NSEC_PER_SEC);
        dispatch_source_set_event_handler(tick, ^{ @autoreleasepool { PeriodicTick(); } });
        dispatch_resume(tick);
        // giữ tham chiếu cho timer sống suốt (gán vào biến static)
        static dispatch_source_t keep; keep = tick; (void)keep;

        // 0.3.0: nhịp riêng của engine đóng băng nền (30 giây, chỉ đọc trạng thái app)
        dispatch_source_t ftick = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(ftick, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), 30 * NSEC_PER_SEC, 5 * NSEC_PER_SEC);
        dispatch_source_set_event_handler(ftick, ^{ @autoreleasepool {
            @try { CGFreezeCheck(); } @catch (NSException *e) { CGLog(@"đóng băng nền: lỗi %@", e.reason); }
        } });
        dispatch_resume(ftick);
        static dispatch_source_t keepF; keepF = ftick; (void)keepF;
    }
}
