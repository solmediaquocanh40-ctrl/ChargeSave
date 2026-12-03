// CGShared.h - hằng số dùng chung cho daemon, tweak, bảng Cài đặt và app (0.3.0)
#ifndef CGSHARED_H
#define CGSHARED_H

#import <Foundation/Foundation.h>

// Domain tùy chọn (file nằm ở /var/mobile/Library/Preferences/<domain>.plist)
#define CG_DOMAIN        @"com.chargeguard.prefs"
#define CG_PREFS_PATH    @"/var/mobile/Library/Preferences/com.chargeguard.prefs.plist"
#define CG_PREFS_NOTIFY  "com.chargeguard/prefsChanged"

// File trạng thái do daemon ghi, các phần khác đọc (ở /var/tmp;
// 0.3.0: daemon chỉ ghi khi có thay đổi thật và gõ nhịp thích ứng, không còn 15 giây/lần)
#define CG_STATUS_PATH   @"/var/tmp/chargeguard.status.plist"
#define CG_RESTORE_FLAG  @"/var/tmp/chargeguard.restore"

// 0.2.0: log chuyển về Documents cho bền (gỡ tweak / khởi động lại vẫn còn),
// trạng thái riêng của daemon (phương thức ngắt sạc đã thắng...) nằm ở file riêng
// do daemon sở hữu, lịch sử sạc và sổ mất điện cũng ở Documents.
#define CG_LOG_PATH      @"/var/mobile/Documents/ChargeGuard.log"
#define CG_LOG_PATH_OLD  @"/var/tmp/chargeguard.log"
#define CG_DAEMON_STATE  @"/var/mobile/Library/ChargeGuardState.plist"
#define CG_HISTORY_PATH  @"/var/mobile/Documents/ChargeGuard-history.plist"
#define CG_OUTAGE_PATH   @"/var/mobile/Documents/ChargeGuard-outages.plist"
// 0.3.0: danh sách app đang bị đóng băng nền do tweak ghi (mảng các dict
// {bundleID, pid, since}), app đọc để hiện thẻ "App đang đóng băng";
// sổ đếm số lần mở app trong ngày phục vụ "tự học app hay dùng" (tweak ghi).
#define CG_FROZEN_PATH   @"/var/mobile/Documents/ChargeGuard/frozen.plist"
#define CG_LEARN_PATH    @"/var/mobile/Documents/ChargeGuard-learn.plist"
// 0.3.3: sổ thống kê dọn bộ nhớ đệm của Vùng bị giới hạn do tweak ghi, app đọc
// để hiện "Hôm nay đã dọn đệm: X MB" (khoá: date / bytesToday / perApp).
#define CG_CLEANSTATS_PATH @"/var/mobile/Documents/ChargeGuard/cleanstats.plist"

// ---- Khóa cài đặt: giới hạn sạc ----
#define K_ENABLED        @"enabled"          // BOOL, công tắc tổng
#define K_LIMIT          @"limit"            // int 10-100 (0.2.0: thanh trượt tự do)
#define K_HYST           @"hysteresis"       // int, sạc lại khi thấp hơn giới hạn bấy nhiêu %
#define K_TEMP_ON        @"tempOn"           // BOOL
#define K_TEMP_MAX       @"tempMax"          // int, độ C
#define K_TEMP_EMERG     @"tempEmerg"        // int, độ C: vệ sĩ nhiệt khẩn cấp (0.2.3)
#define K_FULL_ONCE      @"fullOnceStamp"    // double, mốc thời gian lúc bấm "Sạc đầy một lần"
#define K_SCHED_ON       @"schedOn"          // BOOL
#define K_SCHED_HOUR     @"schedHour"        // int 0-23, giờ cho sạc đầy
#define K_SCHED_MIN_BEFORE @"schedBefore"    // int, bắt đầu sạc đầy trước giờ này bấy nhiêu phút
#define K_NOTIFY         @"notifyLimit"      // BOOL, thông báo khi chạm giới hạn
#define K_LOWBAT_ON      @"lowBatOn"         // BOOL
#define K_LOWBAT_LEVEL   @"lowBatLevel"      // int %
#define K_LOG            @"logOn"            // BOOL

// ---- Khóa cài đặt 0.2.0: sạc thông minh ----
#define K_AUTO_ON        @"autoOn"           // BOOL, chế độ tự động toàn phần (tự chọn thông số theo sức khoẻ pin)
#define K_PULSE_ON       @"pulseOn"          // BOOL, sạc xung (ngắt/nhả theo nhịp cho mát pin)
#define K_PULSE_TEMP     @"pulseTemp"        // int °C, nóng tới đây thì bắt đầu xung khi đang sạc lên
#define K_PULSE_ON_MIN   @"pulseOnMin"       // int phút sạc trong một nhịp
#define K_PULSE_OFF_MIN  @"pulseOffMin"      // int phút nghỉ trong một nhịp
#define K_PULSE_NIGHT_ON @"pulseNightOn"     // BOOL, ban đêm luôn xung dù chưa nóng
#define K_PULSE_NIGHT_START @"pulseNightStart" // int giờ 0-23
#define K_PULSE_NIGHT_END   @"pulseNightEnd"   // int giờ 0-23
#define K_STORAGE_ON     @"storageOn"        // BOOL, chế độ pin lưu kho khi cắm sạc lâu
#define K_STORAGE_LEVEL  @"storageLevel"     // int 40-70 %
#define K_STORAGE_HOURS  @"storageHours"     // int giờ cắm liên tục thì về lưu kho
#define K_BOOST_UNTIL    @"boostUntil"       // double, sạc cấp tốc tới mốc thời gian này
#define K_BOOST_MINUTES  @"boostMinutes"     // int phút cho nút sạc cấp tốc
#define K_CAL_ON         @"calOn"            // BOOL, sạc đầy theo sự kiện Lịch (tweak ghi cờ dưới đây)
#define K_CAL_BEFORE     @"calBefore"        // int phút trước sự kiện thì sạc đầy
#define K_CAL_FULL_STAMP @"calFullStamp"     // double, tweak đặt khi sắp có sự kiện
#define K_CABLE_ON       @"cableOn"          // BOOL, cảnh báo cáp/củ sạc chập chờn
#define K_CABLE_COUNT    @"cableCount"       // int số lần ngắt-nối trong 10 phút thì kết luận cáp dỏm
#define K_OUTAGE_ON      @"outageOn"         // BOOL, ghi nhận mất điện (phần tweak lo)
#define K_OUTAGE_MIN     @"outageMin"        // int phút mất tối thiểu mới ghi
#define K_ALARM_ON       @"alarmOn"          // BOOL, báo động khi bị rút sạc (phần tweak lo)
#define K_NATIVE_OK      @"nativeOverride"   // BOOL, vẫn dùng ChargeGuard dù máy có giới hạn sạc gốc

// ---- Khóa cài đặt 0.2.0: hồ sơ theo nơi chốn (phần tweak ghi mức hiệu lực) ----
#define K_HOME_WIFI      @"homeWifi"         // NSString tên Wi-Fi nhà
#define K_HOME_LIMIT     @"homeLimit"        // int % khi ở nhà
#define K_AWAY_FULL      @"awayFull"         // BOOL, ra khỏi nhà thì sạc đầy
#define K_CTX_LIMIT      @"ctxLimit"         // int %, 0 = không áp dụng (tweak ghi)
#define K_CTX_STAMP      @"ctxStamp"         // double, mốc lúc tweak ghi (quá 10 phút thì bỏ qua)

// ---- Khóa cài đặt: tiết kiệm khi tắt màn hình ----
#define K_SAVE_ON        @"saveOn"           // BOOL, công tắc tổng phần tiết kiệm
#define K_SAVE_DELAY     @"saveDelay"        // int phút sau khi khóa mới bắt đầu
#define K_SAVE_CHARGING  @"saveWhileCharging"// BOOL, vẫn tiết kiệm khi đang sạc
#define K_PROFILE        @"profile"          // 0 tùy chỉnh, 1 nhẹ, 2 cân bằng, 3 mạnh
#define K_S_CPU          @"sCPU"             // giảm CPU nền
#define K_S_CPU_LEVEL    @"sCPULevel"        // int % CPU nền: app ngốn hơn mức này mới bị đóng băng (0.2.3)
#define K_S_FREEZE       @"sFreeze"          // đóng băng app nền (0.2.0: chỉ app ngốn CPU nếu bật sCPU)
#define K_S_BT           @"sBluetooth"
#define K_S_LOC          @"sLocation"
#define K_S_AIRDROP      @"sAirDrop"
#define K_S_LPM          @"sLowPower"        // bật Chế độ nguồn điện thấp khi khóa
#define K_EXCEPT         @"exceptApps"       // NSArray bundle id ngoại lệ
// Hai khoá sBGRefresh / sRaiseToWake của 0.1.0 bị loại hẳn: không có cơ chế
// hệ thống đáng tin để tweak đọc/ghi chúng, để lại chỉ tổ gây hiểu lầm.

// ---- Khóa cài đặt 0.2.1 ----
// Chỉnh kích thước icon ĐÃ GỠ khỏi ChargeGuard theo yêu cầu của anh Quoc
// (sẽ làm thành tweak riêng); hai khoá iconOn/iconScale cũ không còn ai đọc.
#define K_FLOOR          @"floorLevel"       // int 5-30 %: mức an toàn tối thiểu, dưới mức này không bao giờ giữ sạc (0.2.0 là hằng số 20 trong daemon, 0.2.1 cho chọn)
#define K_NOTIFY_FAIL    @"notifyFail"       // BOOL, báo khi máy không cho ngắt sạc

// ---- Khóa cài đặt 0.2.1: làm mát khi sạc ----
#define K_COOL_ON        @"coolEnabled"      // BOOL, công tắc tổng làm mát khi sạc
#define K_COOL_TEMP      @"coolTemp"         // int °C, nóng từ mức này thì làm mát
#define K_COOL_SLOW      @"coolSlowCharge"   // BOOL, sạc chậm theo nhịp 3-1 khi nóng (daemon)
#define K_COOL_APPS      @"coolApps"         // BOOL, giảm CPU app nền ngốn khi nóng (tweak)
#define K_COOL_LPM       @"coolLPM"          // BOOL, bật Chế độ nguồn điện thấp khi nóng (tweak)
#define K_COOL_DIM       @"coolDimScreen"    // BOOL, giảm độ sáng màn hình khi nóng (tweak)
#define K_COOL_DIMLV     @"coolDimLevel"     // int %, mức sáng tối đa khi làm mát
#define K_COOL_AIR       @"coolAirplane"     // BOOL, nóng hơn ngưỡng +3°C thì bật chế độ máy bay (tweak, thử nghiệm)
#define K_COOL_NOTIFY    @"coolNotify"       // BOOL, thông báo khi làm mát bắt đầu/kết thúc

// ---- Khóa cài đặt 0.3.0: đóng băng app nền + mượt mà + tự bảo vệ + theme ----
// Hồ sơ (K_PROFILE) mang nghĩa mới từ 0.3.0: 2 Cân bằng = mức "Tiết kiệm",
// 3 Mạnh = mức "Siêu" (đóng băng sau 3 phút + ngưỡng CPU thấp hơn).
// 0.3.3: ĐÓNG BĂNG CHỈ CÒN Ở MỨC SIÊU — mức Tiết kiệm không đóng băng app
// nào nữa; giới hạn từng app chuyển sang Vùng bị giới hạn (K_ZONE_APPS) với
// cơ chế dọn bộ nhớ đệm thuần khi thoát app, không đóng băng/không đóng app.
#define K_FREEZE_PER_APP @"freezePerApp"    // NSDictionary bundleID -> trạng thái cũ (0.3.3: giao diện không còn sửa khoá này; tweak đọc tương thích: 2 = không bao giờ đóng băng, 0 và 3 hiểu như 1 theo mức chung — hành vi đóng hẳn của giá trị 3 đã gỡ)
#define K_GAME_APPS      @"gameApps"        // NSArray bundle id game: game đang mở thì nới toàn bộ cơ chế siết
#define K_LEARNED_APPS   @"learnedApps"     // NSArray bundle id do tweak tự học (mở >= 5 lần/ngày), luôn được sống
#define K_SAVE_SCREENOFF_CPU @"saveScreenOffCPU" // BOOL, mặc định BẬT: khi tắt màn hình thì hạ ngưỡng CPU nền một nấc
#define K_SAVE_BATT_GATE @"saveBatteryGate" // int 0-80 %, mặc định 50: pin trên mức này thì chỉ siết nhẹ; 0 = luôn siết theo mức đã chọn
#define K_SAVE_NIGHT_ON  @"saveNightOn"     // BOOL: ban đêm tự lên mức Siêu
#define K_SAVE_NIGHT_START @"saveNightStart" // int 0-23, mặc định 22
#define K_SAVE_NIGHT_END   @"saveNightEnd"   // int 0-23, mặc định 6
#define K_SELF_GUARD     @"selfGuard"       // BOOL, mặc định BẬT: daemon tự giảm tải khi máy nóng
#define K_SELF_TEMP      @"selfTemp"        // int °C 38-48, mặc định 42: nhiệt pin tới đây daemon giãn nhịp tối đa
#define K_APP_THEME      @"appTheme"        // int 0-4: 0 hệ thống, 1 kính khói, 2 đen OLED, 3 xanh pin, 4 xanh dương sâu (mặc định 0)
#define K_THEME_NIGHT_ON @"themeNightOn"    // BOOL: tự chuyển theme tối vào ban đêm (app)
#define K_THEME_NIGHT_START @"themeNightStart" // int 0-23, mặc định 22
#define K_THEME_NIGHT_END   @"themeNightEnd"   // int 0-23, mặc định 6
#define K_THEME_NIGHT_MODE  @"themeNightMode"  // int 0-4: theme tối dùng ban đêm, mặc định 2 (đen OLED)

// ---- Khóa cài đặt 0.3.2: mát và mượt hơn ----
#define K_HEAT_TIGHTEN   @"heatTighten"     // BOOL, mặc định BẬT: pin nóng thì rút ngắn thời gian chờ đóng băng nền của mức Siêu (3 phút -> 1 phút; 0.3.3: chỉ áp dụng cho Siêu vì Tiết kiệm không còn đóng băng)
#define K_HEAT_TIGHTEN_TEMP @"heatTightenTemp" // int °C 38-45, mặc định 40: ngưỡng nhiệt bắt đầu tự siết
#define K_BRIGHT_HEAT    @"brightHeat"      // BOOL, mặc định TẮT: pin nóng tới ngưỡng selfTemp thì hạ trần độ sáng màn hình
#define K_BRIGHT_HEAT_CAP @"brightHeatCap"  // int % 50-90, mặc định 70: trần độ sáng khi brightHeat đang áp dụng
#define K_NIGHT_COOL     @"nightCool"       // BOOL, mặc định TẮT: sạc lâu trong khung giờ đêm thì đóng băng mediaanalysisd (daemon lo)
#define K_ANIM_SPEED     @"animSpeed"       // BOOL, mặc định TẮT (thử nghiệm): tăng tốc hiệu ứng trong SpringBoard
#define K_ANIM_SPEED_VAL @"animSpeedVal"    // int 10-20 = hệ số 1.0x-2.0x, mặc định 14
#define K_REDUCE_BLUR    @"reduceBlur"      // BOOL, mặc định TẮT: ở mức Tiết kiệm/Siêu thì bật Giảm trong suốt của hệ thống

// ---- Khóa cài đặt 0.3.3: Vùng bị giới hạn (dọn bộ nhớ đệm thuần khi thoát app) ----
#define K_ZONE_APPS      @"zoneApps"        // NSArray<NSString*> bundle id trong Vùng bị giới hạn: không đóng băng, không đóng app; mỗi khi rời khỏi app, tweak chỉ dọn tầng đệm thuần của app đó (tmp + cache mạng/WebKit của hệ thống) — không đụng dữ liệu và file đã tải

// ---- Khóa thống kê (app ghi) ----
#define K_STAT_CYCLES0   @"statCyclesBase"   // int chu kỳ tại lần mở app đầu tiên của tháng
#define K_STAT_MONTH     @"statMonth"        // int tháng của mốc trên

// ---- Khóa trạng thái (daemon ghi) ----
#define S_PERCENT        @"percent"
#define S_CHARGING       @"charging"
#define S_EXTERNAL       @"external"
#define S_TEMP           @"tempC"
#define S_AMPS           @"amps"
#define S_CYCLES         @"cycles"
#define S_HEALTH         @"healthPct"
#define S_HOLDING        @"holding"          // đang giữ (đã ngắt sạc)
#define S_SUPPORTED      @"supported"        // 1 hỗ trợ ngắt sạc, 0 không, -1 chưa biết
#define S_METHOD         @"method"
#define S_MESSAGE        @"message"
#define S_TIME           @"time"
#define S_PULSE          @"pulse"            // 0.2.0: đang trong nhịp nghỉ của sạc xung
#define S_STORAGE        @"storageMode"      // 0.2.0: đang ở chế độ lưu kho
#define S_BOOST          @"boost"            // 0.2.0: đang sạc cấp tốc
#define S_EMERG          @"emergency"        // 0.2.0: vệ sĩ nhiệt đã kích hoạt
#define S_NATIVE         @"nativeLimit"      // 0.2.0: máy có vẻ đã bật giới hạn sạc gốc của Apple
#define S_CABLEWARN      @"cableWarn"        // 0.2.0: số lần chập chờn trong 10 phút gần nhất
#define S_ANOMALY        @"anomaly"          // 0.2.0: dấu hiệu pin bất thường (chuỗi, rỗng = không có)
#define S_COOL           @"cooling"          // 0.2.1: đang ở trạng thái làm mát khi sạc (pin nóng >= ngưỡng)
#define S_WAKE_COUNT     @"wakeCount"       // 0.3.0: số lần daemon thức (tick) trong ngày — bằng chứng chống nóng
#define S_WRITE_COUNT    @"writeCount"      // 0.3.0: số lần daemon thật sự ghi file trạng thái trong ngày

#endif
