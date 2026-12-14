# Alarm+ — iOS 26 MVP

Ứng dụng báo thức native, giao diện riêng, không có backend, quảng cáo hoặc analytics. SwiftUI, AlarmKit, AVFoundation. Yêu cầu iPhone chạy iOS 26.0 trở lên; iPhone 15 Pro Max hỗ trợ phần cứng.

## Build IPA trên Windows

1. Cài Git for Windows: https://git-scm.com/download/win
2. Đăng nhập GitHub, tạo repository PRIVATE trống tên alarm-plus (không tạo README).
3. Mở PowerShell trong folder AlarmPlus được tạo bởi bootstrap. Thực hiện:

    git init -b main
    git add .
    git commit -m "feat(alarm): initialize AlarmPlus iOS MVP"
    git remote add origin https://github.com/YOUR_USERNAME/alarm-plus.git
    git push -u origin main

   Nếu lỗi identity, thiết lập git config user.name và git config user.email. Thay YOUR_USERNAME bằng GitHub username. Đăng nhập Git qua Git Credential Manager; không lưu mật khẩu trong source.
4. Vào repository > Actions > Build AlarmPlus IPA. Workflow chạy khi push main hoặc bấm Run workflow. GitHub có thể tính quota/phí macOS runner theo tài khoản; kiểm tra Billing trước.
5. Chờ job xanh, mở Artifacts > AlarmPlus-unsigned, tải ZIP artifact rồi giải nén lấy AlarmPlus-unsigned.ipa. Đây là app chưa ký, KHÔNG cài trực tiếp từ Files.
6. Kiểm tra hash bằng PowerShell: Get-FileHash .\AlarmPlus-unsigned.ipa -Algorithm SHA256
   So sánh với SHA256.txt trong artifact.

## Cài đặt qua AltStore Classic miễn phí

- Kiểm tra iPhone > Cài đặt > Cài đặt chung > Giới thiệu > Phiên bản iOS: cần 26 trở lên.
- Hướng dẫn Windows chính thức: https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows
- Tải AltServer từ https://altstore.io/ ; cài iTunes và iCloud theo hướng dẫn AltStore (bản desktop Apple khi yêu cầu).
- Kết nối cáp iPhone với PC, Trust This Computer. Chạy AltServer, chọn icon AltServer ở khay hệ thống > Install AltStore > iPhone.
- Đăng nhập Apple ID trực tiếp trong AltServer. Không gửi Apple ID, mật khẩu, mã 2FA cho AI, GitHub, hoặc người khác.
- Trên iPhone có thể cần tin cậy developer trong Cài đặt > Cài đặt chung > VPN & Quản lý thiết bị; bật Chế độ nhà phát triển trong Quyền riêng tư & Bảo mật nếu iOS yêu cầu. Khởi động lại và xác nhận theo màn hình.
- Chuyển IPA sang Files (iCloud Drive, USB hoặc dịch vụ tin cậy). AltStore > My Apps > dấu + > chọn IPA. Để iPhone và PC cùng Wi-Fi, AltServer đang chạy, hoặc kết nối cáp.
- Mở Alarm+, cấp quyền AlarmKit, tạo báo thức thử sau 2–3 phút và kiểm tra.
- Tài khoản miễn phí: sideload thường hết hạn 7 ngày, vào AltStore > My Apps > Refresh All trước khi hết hạn. Xem https://faq.altstore.io/altstore-classic/your-altstore
- Kiểm tra app còn hiệu lực sau refresh. Không giả định báo thức vẫn hoạt động sau khi chứng chỉ hết hạn.

## Tính năng bản 0.1

- Tạo, sửa, xóa, bật/tắt báo thức; giờ, tên, ngày lặp, một lần.
- Smart Skip: sáng (00:00–11:59), chiều (12:00–23:59), cả ngày tại ngày địa phương; có khôi phục thủ công.
- Import file âm thanh từ Files, hiển thị waveform thực, kéo hai đầu, slider, nghe thử, trích đoạn 1–29 giây sang CAF trong Library/Sounds. Đoạn nhạc dùng lại được từ báo thức đã lưu.
- Local JSON có version, ghi atomic, journal trước khi sửa lịch hệ thống, đăng ký thay thế trước khi hủy lịch cũ, retry khi lỗi. Không có timer nền để khôi phục.
- Không hỗ trợ Snooze, timer, chronometer hoặc widget Live Activity ở bản này. Countdown/Snooze phải bổ sung widget, test trên thiết bị. Không có quyền sửa báo thức Apple Clock.

## Hạn chế quan trọng

AlarmKit công khai hỗ trợ lịch lặp theo tuần và một lần, chưa có API exception riêng một ngày được xác minh. Smart Skip thay lịch weekly theo các ngày không bị bỏ, đăng ký sẵn 4 lần cố định cho thứ bị bỏ trong 4 tuần kế tiếp. Ví dụ bỏ sáng thứ Hai: 07:15 thứ Ba vẫn theo weekly; bốn thứ Hai tiếp theo có lịch cố định. Mở app vào ngày bất kỳ sau ngày skip để lập lại lịch weekly không giới hạn.
Đây là giải pháp dự phòng hữu hạn, KHÔNG phải cam kết phục hồi lặp vô thời hạn khi app không bao giờ được mở. Nếu mở lại sau 4 tuần, các thứ bị loại có thể đã không reo. Múi giờ thay đổi khi app bị đóng có thể ảnh hưởng fixed date. Nên kiểm tra ngay khi đổi timezone.
Báo thức một lần bị bỏ qua sẽ hết hạn tại giờ đã chọn; Undo trước giờ sẽ khôi phục. Các báo thức đang tắt không bị bật lại.
Nếu đăng ký vượt quota hoặc quyền bị từ chối, UI hiện lỗi và khóa thao tác cho tới khi retry hoặc hủy giao dịch hoàn tất. AlarmKit không có transaction nguyên tử: lỗi hoặc gián đoạn giữa schedule/cancel có thể để lịch trùng hoặc thiếu. Không sử dụng bản này làm báo thức duy nhất trước khi kiểm tra.
Định dạng CAF và độ dài 29 giây là lựa chọn thận trọng cho MVP, phải kiểm thử âm custom thực tế trên iPhone và bản iOS được cài. Không hỗ trợ âm thanh DRM từ Apple Music. File đoạn nhạc đã tạo tồn tại trong sandbox; xóa báo thức chưa tự thu gom clip mồ côi.
Source được soạn nhưng chưa compile bởi Xcode, chưa chạy test Swift thực tế, chưa ký/chạy trên iPhone. GitHub Actions là bước xác minh đầu tiên.

## Kiến trúc

Domain là Swift thuần; Planner tính slot O(A * (D + W + P)) với A số alarm, D <= 7 ngày, W = 4 tuần dự phòng, P số đăng ký cũ tìm tuyến tính. Tối ưu hash index nếu thực tế có nhiều alarm. AlarmStore là MainActor, khóa busy cho mutation, journal JSON v1, reconcile theo system ID. AlarmKit tự chạy alert; AVFoundation tách audio trên Task.detached theo block 8192 frame, tránh tải toàn bộ PCM vào RAM. Log OSLog, không log tên/file riêng tư. Không có remote metrics; build log và thử nghiệm trên thiết bị là chỉ số xác nhận.
DR: giữ source và IPA đã kiểm nghiệm, không xóa app nếu muốn giữ dữ liệu. Mất app/mất dữ liệu chưa có backup tự động; phiên bản kế tiếp cần export/import JSON + clip và migration rõ ràng. Nếu file version khác hoặc decode lỗi, fail closed và không ghi đè.

## Nguồn chính thức

- AlarmKit: https://developer.apple.com/documentation/alarmkit
- Scheduling: https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
- GitHub macOS runner: https://github.com/actions/runner-images
- AltStore Windows: https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows
