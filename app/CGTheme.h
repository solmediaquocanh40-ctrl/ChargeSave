// CGTheme.h - nền cho app: màu có sẵn hoặc ảnh tuỳ chọn (kiểu đã làm cho TweakPacker).
// 0.3.0: thêm lớp THEME THEO THIẾT KẾ dùng khoá chung appTheme (CGShared.h):
// 0 hệ thống, 1 kính khói, 2 đen OLED, 3 xanh pin, 4 xanh dương sâu + tự chuyển
// theme tối vào ban đêm. Khi khoá appTheme có mặt, lớp này thắng hệ mode cũ;
// chưa có khoá thì hành vi cũ (mode + ảnh) giữ nguyên cho người dùng hiện tại.
#import <UIKit/UIKit.h>

@interface CGTheme : NSObject
+ (NSInteger)mode;                    // 0 hệ thống, 1 đen, 2 ngọc lục bảo, 3 xanh dương, 4 tím, 5 cam, 6 hồng, 7 ảnh
+ (void)setMode:(NSInteger)mode;
+ (NSArray<NSString *> *)modeNames;
+ (NSString *)imagePath;              // ảnh nền đã lưu (Documents)
+ (BOOL)saveBackgroundImage:(UIImage *)img;
+ (void)removeBackgroundImage;
+ (void)applyToTableView:(UITableView *)tv;
+ (void)applyAccentToWindow:(UIWindow *)window;

// ---- 0.3.0: theme theo thiết kế (Phần 7) ----
+ (BOOL)hasDesignTheme;               // khoá appTheme có trong prefs hay chưa
+ (NSInteger)appTheme;                // giá trị đã lưu 0-4 (mặc định 0)
+ (NSInteger)effectiveAppTheme;       // đã tính tự chuyển tối ban đêm
+ (NSArray<NSString *> *)appThemeNames;
+ (NSArray<NSString *> *)appThemeDescriptions;
+ (UIColor *)themeBackgroundColor;    // nil = theo hệ thống
+ (UIColor *)themeCardColor;
+ (UIColor *)themeTextColor;
+ (UIColor *)themeSubtextColor;
+ (UIColor *)themeAccentColor;
@end
