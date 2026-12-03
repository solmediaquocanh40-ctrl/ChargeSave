# ChargeGuard 0.3.3

Giới hạn mức sạc pin, sạc thông minh và tiết kiệm pin khi tắt màn hình cho máy jailbreak iOS 14–18 (rootless là chính, vẫn build kèm rootful và roothide). Cài xong có **cả trang trong Cài đặt lẫn app ngoài màn hình chính** — hai nơi dùng chung một kho cài đặt, chỉnh ở đâu cũng ăn.

## Có gì mới ở 0.3.3
- **Vùng bị giới hạn — giới hạn app bằng dọn bộ nhớ đệm, không đóng băng:** trong app (tab Thêm → Chỉnh riêng từng app), chạm vào app để đưa vào / gỡ khỏi **Vùng bị giới hạn**. App trong vùng **không bị đóng băng, không bị đóng**; mỗi khi bạn rời khỏi app, ChargeGuard chờ 10 giây rồi chỉ dọn **tầng bộ nhớ đệm thuần** của app đó: nội dung thư mục tmp và các kho cache do hệ thống quản lý (NSURLCache + cache của framework WebKit). **Cam kết không đụng dữ liệu và file đã tải** — Documents, dữ liệu ứng dụng, file đã tải, tin nhắn và đăng nhập giữ nguyên (mọi thư mục con khác của Library/Caches cũng không bị đụng vì có app để lẫn file tải ở đó). App khoá cứng (Điện thoại, Tin nhắn, Zalo, Messenger, Lịch, Đồng hồ, Tìm iPhone) không đưa vào vùng này được. Trang danh sách app hiện luôn dòng "Hôm nay đã dọn đệm: X MB" để bạn kiểm chứng.
- **Đóng băng thu hẹp còn mức Siêu:** từ 0.3.3 chỉ hồ sơ Siêu mới đóng băng app nền (sau 3 phút; tự siết khi nóng còn 1 phút). Mức Tiết kiệm không đóng băng app nào nữa. Trạng thái từng app "đóng hẳn" (đóng app thay vì đóng băng) đã gỡ; khoá trạng thái cũ vẫn được đọc tương thích (giá trị "không bao giờ" còn hiệu lực, các giá trị khác hiểu như theo mức chung).

## Có gì mới ở 0.3.2
- **Daemon phản ứng ngay khi đổi cài đặt:** daemon nay nghe tín hiệu đổi prefs (app và trang Cài đặt phát mỗi lần ghi) và kiểm tra ngay lập tức — ghim sạc/giới hạn đổi xong ăn liền, không còn chờ nhịp 60/300 giây như 0.3.0/0.3.1. Nhịp thích ứng chống nóng giữ nguyên.
- **Trả lại 6 nền màu cũ trong app:** tab Thêm có hàng "Nền màu cũ" (Đen tuyền, Ngọc lục bảo, Xanh dương, Tím, Cam, Hồng) song song với 5 theme mới; chọn ảnh nền lỗi nay báo rõ lý do và ghi log thay vì im lặng.
- **6 tuỳ chọn "Mát và mượt hơn" (bật/tắt từng cái):** tự siết đóng băng khi pin nóng (mặc định bật — rút ngắn chờ đóng băng còn 3/1 phút), giảm sáng theo nhiệt, đêm mát (đóng băng mediaanalysisd khi sạc đêm, mặc định tắt), đóng hẳn từng app thay vì đóng băng, tăng tốc hiệu ứng trong SpringBoard (thử nghiệm), giảm hiệu ứng kính mờ ở mức Tiết kiệm/Siêu.

## Có gì mới ở 0.3.1
- **Sửa lỗi mất icon app + mất mục Cài đặt** (chốt từ mổ file .deb thật): Info.plist của app trước đây đặt ở gốc thư mục app nên Theos không chép vào .app — app thiếu Info.plist thì uicache không đăng ký được, đây là nguyên nhân gốc của lỗi icon kéo dài từ 0.2.0 (không phải lỗi uicache như chẩn đoán cũ). Nay Info.plist nằm trong app/Resources/ đúng quy ước Theos (như TweakPacker/SpaceScope). Đồng thời postinst tự chuẩn hoá quyền đọc (a+rX) cho app, bundle Cài đặt và file entry — bản build qua zip từng mang quyền 660 khiến Cài đặt (user mobile) không đọc được.

## Có gì mới ở 0.3.0
- **Daemon chống nóng (trả lời trực tiếp việc 0.2.3 làm máy nóng):** bỏ nhịp cố định 15 giây 24/7. Daemon giờ tự đổi nhịp theo tình trạng: đang sạc gần mức giới hạn hoặc gần ngưỡng nhiệt mới quét 15 giây; sạc bình thường 60 giây; chạy pin 5 phút; máy nóng quá ngưỡng bạn đặt (mặc định 42°C) thì tự giảm tải xuống nhịp chậm nhất. File trạng thái chỉ ghi khi có gì thay đổi thật; lịch sử pin lấy mẫu 15 phút thay vì 5 phút. App hiện dòng "Daemon hôm nay (chống nóng): thức X lần • ghi Y lần" để bạn tự kiểm chứng.
- **Đóng băng app nền thật sự (mức Tiết kiệm / Siêu):** app rời màn hình quá thời gian của mức (Tiết kiệm 10 phút, Siêu 3 phút) bị đóng băng tiến trình — không tốn CPU, mạng, định vị — mở lại là chạy tiếp ngay từ chỗ cũ. **Thông báo không bị ảnh hưởng**: Điện thoại, Tin nhắn, Zalo, Messenger được khoá cứng trong code là không bao giờ bị đóng băng, và đường push của mọi app đi qua hệ thống chứ không qua app bị đóng băng.
- **Mượt như không cài:** app đang mở không bao giờ bị ghìm; app đang phát nhạc/video, dẫn đường, ghi âm, tải dở hoặc đang trong cuộc gọi được miễn đóng băng tới khi xong việc; app mở từ 5 lần/ngày được máy tự học vào danh sách luôn được sống; chỉnh được riêng từng app (đóng băng ngay / theo mức chung / không bao giờ) trong app; đang chơi game trong danh sách game thì toàn bộ tiết kiệm tạm nghỉ.
- **Tiết kiệm thông minh hơn:** CPU app nền ghìm thêm một nấc khi khoá màn hình; chỉ siết chặt khi pin dưới ngưỡng bạn đặt (mặc định 50%); khung giờ đêm tự nâng lên mức Siêu.
- **5 theme cho app:** Theo hệ thống, Kính khói, Đen OLED (nền đen tuyền, tự nó cũng đỡ hao pin), Xanh pin, Xanh dương sâu — kèm tự chuyển theme tối vào ban đêm theo khung giờ bạn đặt.
- **Giao diện chuyên nghiệp:** mọi nhóm trong Cài đặt đều có chú thích cơ chế ngay dưới nhóm; app có thẻ hao pin chờ %/giờ (tính từ lịch sử thật trên máy), thẻ app đang đóng băng, và bộ đếm của daemon.

## Có gì mới ở 0.2.3
- **Nhãn số thanh trượt đổi cách gắn lần nữa**: bỏ móc vào class hệ thống (0.2.2 không ăn), controller tự gắn nhãn cho từng ô của chính trang mình qua cellForRow/willDisplayCell, kèm số liệu chẩn đoán trong phần chép log để biết chính xác đã gắn được bao nhiêu ô.
- **Đăng ký icon app**: script cài đặt luôn dựng lại toàn bộ sổ đăng ký app (uicache -a) sau khi đăng ký riêng — bản trước kẹt ở lỗi "Unable to unregister" đường dẫn preboot cũ mà không ai xử lý tiếp.

## Có gì mới ở 0.2.2
- **Sửa lỗi trang Cài đặt không tải được** ở 0.2.1: cách gắn nhãn số cho thanh trượt bằng class con biên dịch sẵn làm cả gói Cài đặt lỗi khi nạp. 0.2.2 gắn số bằng móc runtime — không thấy class hệ thống thì tự bỏ qua, trang Cài đặt vẫn chạy với thanh trượt gốc.
- Script cài đặt ghi kết quả đăng ký app (uicache) vào log để chẩn đoán từ xa nếu app vẫn chưa hiện icon.

## Có gì mới ở 0.2.1
- **Sửa lỗi không hiện icon app** sau khi cài (bản 0.2.0 thiếu bước đăng ký app với hệ thống).
- **Mọi thanh trượt trong Cài đặt hiện số** ở mép phải, kéo tới đâu số chạy tới đó.
- **Mới: Làm mát khi sạc** — pin nóng tới ngưỡng bạn chọn thì máy tự làm mát: sạc chậm theo nhịp 3–1, giảm CPU app nền ngốn, bật Chế độ nguồn điện thấp, tuỳ chọn giảm độ sáng và (thử nghiệm) chế độ máy bay khi nóng hơn nữa. Pin nguội hoặc rút sạc là mọi thứ khôi phục nguyên trạng.
- **Mức an toàn tối thiểu** giờ cho chọn 5–30% (trước đây cố định 20%), thêm công tắc riêng cho thông báo "máy không cho ngắt sạc".
- **Gỡ chỉnh kích thước icon** khỏi ChargeGuard — tính năng này sẽ thành một tweak riêng.

## ChargeGuard làm được gì

**Giới hạn sạc (daemon chạy quyền root)**
- Ngưng sạc ở mức tự chọn **10–100%** (thanh trượt), có độ lệch để không ngắt–nối liên tục. Daemon tự thử nhiều cách ngắt sạc (khoá SMC, thuộc tính IORegistry), **tự kiểm chứng cách nào chạy thật mới dùng**, và **nhớ cách đã thắng** cho lần sau. Máy nào không cho ngắt thì báo rõ "không hỗ trợ", máy vẫn sạc bình thường.
- An toàn là trên hết: mặc định TẮT; pin dưới 20% luôn được sạc; daemon bị tắt là sạc được mở lại ngay.
- **Vệ sĩ nhiệt:** pin nóng quá ngưỡng thường thì tạm ngừng, nóng quá ngưỡng khẩn cấp (tự chọn) thì ngắt ngay kể cả đang sạc đầy một lần.
- **Sạc xung:** sạc một đoạn, nghỉ một đoạn theo nhịp phút tự chọn — tự chạy khi pin nóng hoặc trong khung giờ đêm bạn đặt.
- **Chế độ lưu kho:** cắm sạc liên tục nhiều giờ thì tự giữ ở mức lưu kho 40–70%.
- **Sạc đầy một lần**, **sạc cấp tốc** (bỏ qua giới hạn trong số phút tự chọn, hết giờ tự tắt), **lịch sạc đầy trước giờ dậy**, **sạc đầy theo sự kiện trong Lịch**.
- **Hồ sơ theo nơi chốn:** ở Wi-Fi nhà thì giữ một mức riêng, ra ngoài thì tuỳ chọn sạc đầy.
- **Chế độ tự động toàn phần:** tự chọn mức giữ theo sức khoẻ pin (pin khoẻ giữ 80, pin chai giữ thấp hơn).
- Máy có giới hạn sạc gốc của Apple (iPhone đời mới, iOS 17+) thì ChargeGuard tự nhường, trừ khi bạn cho phép dùng tiếp.
- **Cảnh báo cáp/củ chập chờn** (ngắt–nối liên tục), **phát hiện pin bất thường** (tụt % đột ngột, nhiệt nhảy vọt), **ghi nhận mất điện** khi sạc bị ngắt lúc máy đang khoá, **báo động rút sạc**.

**Tiết kiệm pin khi tắt màn hình (phần SpringBoard)**
- Khoá máy sau số phút bạn chọn thì: giảm CPU app nền, đóng băng app nền, tắt Bluetooth/định vị/AirDrop, bật nguồn điện thấp — mở màn hình là khôi phục hết.
- Bản 0.2.0 **đo CPU nền thật của từng app** và chỉ đóng băng app ngốn trên ngưỡng bạn đặt; app ngoan chỉ bị giảm ưu tiên. Pin đang nóng thì không đóng băng. Đang gọi, đang phát nhạc, đang cắm sạc (nếu bạn chọn) thì không đụng vào.
- Phần này chỉ chạm vào tiến trình, **không đụng vào hiển thị — chữ trong app không bị mờ**.

**App ngoài màn hình chính**
- Tab Tổng quan: % pin, trạng thái, nhiệt độ, chu kỳ, sức khoẻ pin, phương thức ngắt sạc, **dự báo tuổi thọ pin**, tổng giờ đã giữ ở giới hạn, sổ mất điện; bật/tắt và kéo mức ngưng sạc ngay tại đây; nút sạc đầy một lần, sạc cấp tốc, khôi phục.
- Tab Biểu đồ: biểu đồ % pin và nhiệt độ 24 giờ (daemon ghi mẫu mỗi ~5 phút), **đo củ/cáp sạc trong 60 giây** và chấm điểm, lưu lịch sử các lần đo.
- Tab Cài đặt: **chọn nền app** (màu có sẵn hoặc ảnh của bạn), xuất/nhập file cài đặt, **báo cáo pin hằng tháng**, chia sẻ log, respring, đặt lại mặc định.

**Trang trong Cài đặt** — đầy đủ mọi công tắc và thông số (tất cả đều gắn số chọn được: mức %, nhiệt °C, phút/giờ, số lần), dòng trạng thái chẩn đoán, nút respring, đặt lại mặc định, xuất/nhập cài đặt, chép log kèm chẩn đoán (model máy, bản iOS, phương thức ngắt sạc).

**Làm mát khi sạc (0.2.1):** một công tắc tổng + ngưỡng °C tự chọn. Daemon lo sạc chậm theo nhịp; phía SpringBoard lo giảm CPU app nền, nguồn điện thấp, độ sáng và chế độ máy bay. Mọi thay đổi đều tự khôi phục khi pin nguội.

## Giới hạn thật (nói trước cho rõ)
- Ngắt sạc được hay không phụ thuộc vào máy: daemon tự dò và tự kiểm chứng, không chạy được thì báo rõ chứ không giả vờ.
- Đo củ/cáp: số watt là ước tính phía pin, không phải số in trên củ sạc.
- Dự báo tuổi thọ pin là ước tính thô từ tốc độ thêm chu kỳ, chỉ để tham khảo.
- Đọc tên Wi-Fi và Lịch trong SpringBoard phụ thuộc quyền hệ thống cấp cho tiến trình hệ thống; không đọc được thì tính năng tương ứng nằm yên, có ghi trong log.

## Build
Đẩy toàn bộ thư mục lên repo GitHub (giữ thư mục .github), nhớ đặt file workflow vào `.github/workflows/build.yml`. Tab Actions build 3 bản: ChargeGuard-0.3.3-rootful, -rootless, -roothide. **Mỗi lần build lại phải đẩy commit mới** — nút Re-run chỉ chạy lại workflow của commit cũ.

## Dùng
Cài .deb bằng Sileo, respring. Vào Cài đặt > ChargeGuard hoặc mở app ChargeGuard ngoài màn hình.
Log: `Documents/ChargeGuard.log` (gỡ tweak vẫn còn). Trạng thái: `/var/tmp/chargeguard.status.plist`. Lịch sử sạc: `Documents/ChargeGuard-history.plist`.
