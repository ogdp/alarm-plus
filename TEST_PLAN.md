# Test plan

## CI
- swift test: kiểm tra thứ Hai skip full day; lịch thứ Ba vẫn giữ; 4 thứ Hai dự phòng đều 07:15; ngày hôm sau mở app restore weekly; ranh giới 12:00; báo thức disabled; one-time bị bỏ; registration ID ổn định.
- Xcode build arm64 iPhone, validate Info.plist, IPA unzip test và SHA256.

## Trên iPhone (chưa thực hiện)
- Cấp/từ chối quyền, cấp lại từ Settings; test trạng thái pending và retry.
- Báo thức +3 phút khi khóa màn hình; Silent và Focus; force quit; airplane mode; reboot.
- Thêm, sửa, toggle, xóa; giờ 00:00, 11:59, 12:00, 23:59, qua nửa đêm.
- Daily 07:15, 12:30, weekly một thứ; skip sáng, chiều, cả ngày; verify AlarmKit registrations; Undo; skip nhiều lần; disabled không bật.
- Hôm sau không mở app: báo thức daily phải reo. Kiểm tra lại đúng thứ bị loại trong 4 tuần. Mở app sau ngày skip, xác nhận weekly đầy đủ. Thử đổi timezone và DST.
- One-time: không reo lại sau khi đã reo/đã skip; undo trước giờ.
- Import MP3/WAV/M4A, file lỗi, file quá lớn, DRM, ngắt import, chọn vùng biên; nghe thử và so với âm phát trên iPhone.
- Sideload hết hạn/refresh trước hạn. Kiểm tra bản nâng cấp giữ nội dung.
- Stress lịch nhiều báo thức; ghi nhận AlarmKit error và thử retry. Test crash giữa register/cancel, kiểm tra journal và số ID. Ghi màn hình thời gian dự kiến và thực tế, không suy đoán tỷ lệ thành công.
- Nếu fail bất kỳ test khóa màn hình, custom audio hoặc skip ngày sau: dùng Apple Clock làm dự phòng, không ship.

## Cổng nghiệm thu
1. CI xanh.
2. iPhone cài thành công và cấp quyền.
3. Kiểm thử lặp, khóa màn hình và skip với app bị force quit trên máy thật.
4. Không dùng làm báo thức quan trọng nếu chưa hoàn tất.
