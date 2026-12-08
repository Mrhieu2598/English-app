# Học tiếng Anh (Android)

| | | |
|---|---|---|
| ![](screenshots/1-trang-chu.png) | ![](screenshots/2-chu-de.png) | ![](screenshots/3-the-tu.png) |
| ![](screenshots/5-noi-voi-ai.png) | ![](screenshots/6-bai-test.png) | ![](screenshots/8-cai-dat.png) |

App cá nhân để học tiếng Anh 1 tiếng mỗi tối:

- **Nhắc giờ học**: 19:30 bắn thông báo, chưa bấm "Bắt đầu học" thì cứ 10 phút nhắc lại. Mặc định nhắc mãi cho tới khi xác nhận; có thể đặt giờ chốt trong Cài đặt.
- **Từ vựng**: 100 từ TOEIC chia 10 chủ đề, có phiên âm IPA, nghe phát âm, hình minh hoạ (emoji, hoặc ảnh thật nếu có Pixabay key), ví dụ, nút đọc thử. Ôn tập ngắt quãng 1, 3, 7, 14, 30, 60 ngày.
- **Nói chuyện với AI**: nói vào micro, AI (Gemini) trả lời và đọc to, kèm ghi chú sửa lỗi bằng tiếng Việt. 8 tình huống.
- **Test**: Listening (nghe gõ lại, nghe chọn nghĩa) và Writing (điền từ, dịch từ, viết 2-3 câu cho AI chấm), chỉ dùng từ đã học.

Bản thiết kế: https://claude.ai/artifact/Fttp2tMVAFSs514txyVkNh

## Khoá ký APK (làm một lần)

Workflow ký APK bằng một khoá cố định để bản mới cài đè lên bản cũ được. Khoá nằm trong GitHub Secrets, không nằm trong code:

- `KEYSTORE_BASE64`: file `release.jks` mã hoá base64
- `KEYSTORE_PASSWORD`: mật khẩu của khoá (alias `hoctienganh`)

Thêm ở repo > Settings > Secrets and variables > Actions. Giữ bản sao `release.jks` và mật khẩu ở chỗ an toàn: mất khoá thì phải gỡ app cài lại.

## Cách 1: để GitHub build APK giúp (không cần cài gì)

1. Tạo repo mới trên GitHub (nên để **Private**).
2. Trong thư mục này chạy:
   ```bash
   git init
   git add .
   git commit -m "Khởi tạo app học tiếng Anh"
   git branch -M main
   git remote add origin https://github.com/<tên-bạn>/<tên-repo>.git
   git push -u origin main
   ```
3. Đợi khoảng 6-8 phút cho lần chạy "Build APK" ở tab **Actions** xong.
4. Mỗi lần chạy xong sẽ có một bản mới ở mục **Releases** (v1.0.1, v1.0.2, …) kèm file APK.
5. Cài và cập nhật trên điện thoại bằng **Obtainium** (thêm app bằng link repo), hoặc tải APK trong Releases về cài tay.

## Cài và tự cập nhật bằng Obtainium

1. Cài Obtainium từ https://github.com/ImranR98/Obtainium/releases (file `app-arm64-v8a-release.apk` cho đa số điện thoại).
2. Mở Obtainium > **Add App** > dán `https://github.com/Mrhieu2598/English-app` > **Add**.
3. Bấm **Install**. Lần sau có bản mới, Obtainium báo và cài đè, dữ liệu học vẫn giữ nguyên.

## Cách 2: build trên máy mình

1. Cài [Flutter](https://docs.flutter.dev/get-started/install) và Android Studio.
2. Cắm điện thoại, bật Gỡ lỗi USB, rồi chạy:
   ```bash
   flutter pub get
   flutter run            # chạy thử
   flutter build apk      # ra file build/app/outputs/flutter-apk/app-release.apk
   ```

## Lần đầu mở app

1. Cho phép **Thông báo** và **Micro**.
2. Vào **Cài đặt** > dán **Gemini API key** > Lưu. Lấy key miễn phí tại https://aistudio.google.com/apikey. (Không có key thì phần Từ vựng và Listening vẫn chạy, chỉ Nói và chấm Writing là cần.)
3. Bấm **Gửi thông báo thử ngay** để chắc thông báo hoạt động.
4. Máy Xiaomi/Oppo/Vivo/Samsung: Cài đặt máy > Ứng dụng > Học tiếng Anh > Pin: **Không hạn chế**, bật **Tự khởi động** nếu có. Không làm bước này thì nhắc nhở có thể bị trễ hoặc mất.

## Bảo mật API key

Key chỉ nhập trong app và lưu bằng `flutter_secure_storage` trên điện thoại. **Không bao giờ** dán key vào code rồi push lên GitHub. Nên đặt giới hạn chi tiêu cho key trong Google AI Studio.

Ở gói miễn phí, Google được dùng nội dung gửi lên để cải thiện sản phẩm, nên đừng nói chuyện riêng tư trong app.

## Test tự động

- `flutter test`: 29 test (lịch nhắc, cơ sở dữ liệu, đi qua mọi màn hình, chữ phóng to 130%). Chạy mỗi lần build.
- `integration_test/`: đi qua app trên máy ảo Android 14 thật, chạy trong workflow **Test** trên GitHub.
- Chụp lại ảnh giao diện: `flutter test test/screenshots_test.dart --update-goldens` (ảnh nằm trong `screenshots/`).

## Cấu trúc code

```
assets/words.json              kho 100 từ (thêm từ: sửa file này rồi gỡ app cài lại)
lib/main.dart                  khởi động app, thanh tab, mở màn hình xác nhận khi bấm thông báo
lib/models.dart                Word, ChatMessage
lib/services/
  reminder_service.dart        chuỗi thông báo nhắc học
  db.dart                      SQLite: từ, tiến độ ôn tập, buổi học, chat, test
  settings.dart                cài đặt + API key
  media_service.dart           IPA/âm thanh (Free Dictionary API), ảnh (Pixabay), đọc (TTS)
  speech_service.dart          nhận dạng giọng nói
  gemini_service.dart          hội thoại AI và chấm bài viết
lib/screens/                   các màn hình
```

## Cách nhắc giờ học hoạt động

App không chạy nền. Mỗi lần mở app, nó đặt sẵn một chuỗi thông báo hẹn giờ chính xác (19:30, 19:40, 19:50, …). Bấm "Bắt đầu học" thì app huỷ phần còn lại của hôm nay và đặt chuỗi cho ngày mai. Ở chế độ "nhắc mãi", chuỗi dài tối đa 200 lần (khoảng 33 tiếng); mở app là chuỗi được đặt lại.
