// CGAppListViewController.h - 0.3.0: chỉnh riêng từng app cho engine đóng băng nền.
// 3 trạng thái mỗi app (khoá freezePerApp): 0 đóng băng ngay khi rời màn hình,
// 1 theo mức chung (mặc định), 2 không bao giờ. Kèm danh sách khoá cứng và
// danh sách app máy đã tự học (gỡ tay được).
#import <UIKit/UIKit.h>

@interface CGAppListViewController : UITableViewController
@end
