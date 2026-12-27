# ABC App

Ứng dụng Flutter dùng chung Supabase/API `abc-backend`. Hai mục **Mua hàng (F03)** và **Bán hàng (F04)** chỉ giữ thao tác hằng ngày trên điện thoại, dùng chung quy tắc nghiệp vụ với web. Kho, Cảnh báo, Kiểm kê, Lô & Hủy vẫn truy cập được; tab đã mở giữ trạng thái khi chuyển mục.

## Chạy ứng dụng

```powershell
cd abc-app
flutter pub get
flutter run

# Điện thoại thật: thay IP/domain backend, giữ hậu tố /api.
flutter run --dart-define=API_BASE_URL=http://192.168.1.40:5000/api
```

Backend chạy theo README `abc-backend`. Mặc định: Android emulator `http://10.0.2.2:5000/api`; Web/desktop/iOS simulator `http://localhost:5000/api`. Đặt `API_BASE_URL` cho mọi nền tảng nếu cần. Không có override thì Android có thể thử LAN cho GET; GET thành công mới chuyển host cho các request sau. Request ghi không tự gửi lại khi lỗi mạng.

Đăng nhập bằng tài khoản hiện có. Token/cửa hàng dùng chung `ApiClient`. Backend xác thực lại membership, quyền, người thao tác và trạng thái chứng từ.

## Cấu trúc code mua hàng / bán hàng

- `lib/features/purchases/screens/`: danh sách ở `purchases_screen.dart`; tạo đơn, chi tiết đơn, nhận hàng, chi tiết phiếu và trả NCC nằm trong các file màn hình riêng.
- `lib/features/purchases/services/purchases_service.dart`: API mua hàng và NCC.
- `lib/features/sales/screens/`: danh sách đơn, giỏ hàng, thanh toán/chi tiết đơn, chọn khách và tạo khách được tách theo màn hình; in hóa đơn ở `sale_receipt.dart`.
- `lib/features/sales/services/sales_service.dart`: API bán hàng và khách hàng.
- `lib/features/commerce/services/commerce_service.dart`: kết nối API chung, phân trang, ca thanh toán và tra cứu tồn kho.
- `lib/features/commerce/widgets/`: nhóm hiển thị (`commerce_display.dart`), nhập liệu (`commerce_fields.dart`), danh sách/chọn bản ghi (`commerce_list.dart`), chọn sản phẩm (`variant_picker.dart`), tải chi tiết (`remote_detail.dart`) và mở ca (`shift_panel.dart`).
- `lib/features/commerce/support/`: xử lý thao tác bất đồng bộ, định dạng, điều hướng/hộp xác nhận và kiểm tra quyền. Kiểu dữ liệu, tiền và kiểm tra payload dùng chung ở `commerce/models/commerce_models.dart`.

Mỗi màn giữ state và widget riêng ngay trong file của màn đó. Import trực tiếp phần cần dùng; tránh gom toàn bộ màn hình, API hoặc widget vào một file chung.

## Phạm vi mobile

- **Mua hàng:** tạo đề nghị mua → chủ cửa hàng duyệt giá/số lượng/điều khoản → nhận hàng có căn cứ giao nhận → chủ cửa hàng trả tiền NCC.
- **Bán hàng:** chọn/quét sản phẩm → thanh toán tiền mặt hoặc QR tự động → xem/in lại đơn.
- Quản lý NCC và danh mục cung cấp, nhập Excel/CSV, đối soát công nợ, sửa đơn/phiếu, đóng phần giao thiếu và quản lý ca chi tiết thực hiện trên web.
- Khách hàng mặc định là khách vãng lai; mở mục chọn khách khi cần. Cài đặt in nằm trong nút **Cài đặt in**.

## F03 — Mua hàng & thanh toán NCC

| Chức năng | Truy cập |
| --- | --- |
| Đặt mua từ sản phẩm có sẵn của NCC, chọn ngày giao và giá | Đơn mua → Tạo đơn mua |
| Chủ cửa hàng duyệt đơn nháp, ghi thỏa thuận/hạn thanh toán | Chi tiết đơn mua |
| Hủy đơn / đóng phần thiếu có lý do | Chi tiết đơn mua; nhân viên chỉ hủy nháp |
| Nhận đủ/một phần, nhập số lô/HSD, trả ngay hoặc nợ | Chi tiết đơn → Nhận hàng |
| Kiểm tra tổng tiền/đã trả/còn nợ trước khi nhập kho | Màn nhận hàng |
| Xem hàng thực nhận và lịch sử trả tiền | Phiếu nhận → Chi tiết |
| Trả thêm/trả hết, gửi tổng đã trả cho API | Chi tiết phiếu → Thanh toán thêm NCC |
| Mở ca khi có trả tiền NCC | Ngay trong màn nhận hàng/thanh toán |

Đọc cần `inventory.read` + `finance.read`; ghi thêm `inventory.receive`. Mua hàng chỉ có hai tab **Đơn mua** và **Phiếu nhận**, với tìm kiếm và lọc trạng thái. Mã đơn/ngày đặt/mã phiếu tự điền. Tiền trả ngay mặc định 0; chỉ hiện mở ca khi có trả tiền. Mỗi sản phẩm một lô trong một đợt nhận; chia nhiều lô trong cùng phiếu thực hiện trên web.

Nhận hàng preview → confirm cần `PURCHASE_DRAFT_SECRET` ở backend. Chuẩn bị NCC và danh mục cung cấp trên web trước khi tạo đơn ở app. App không tự chạy migration/seed.

## F04 — Bán hàng tại quầy

1. Bấm **Bán hàng tại quầy**. Nếu chưa có ca, mở ca ngay tại đây; ca đã mở chỉ hiện thông báo sẵn sàng thanh toán.
2. Chọn SKU theo tên/SKU/mã vạch; lọc danh mục/còn tồn, xem lô; quét camera trên nền tảng hỗ trợ.
3. Sửa lượng, mặc định khách vãng lai. Mở mục chọn khách nếu cần chọn/tạo khách.
4. Bấm **Tiếp tục thanh toán**. App tự kiểm tra giá/khuyến mãi và tạo đơn nháp trong cùng thao tác.
5. Kiểm tra tổng chính thức. Nếu tổng đổi, app báo trước khi thu tiền; giữ đơn nháp để xử lý tiếp.
6. Tiền mặt tính tiền thừa. Chuyển khoản mở mã QR và tự kiểm tra mỗi 5 giây khi app đang hoạt động; chỉ backend xác nhận đã nhận đủ mới hoàn tất đơn. Không có ô xác nhận ngân hàng thủ công. Đơn giảm 100% không cần nhập tiền khách đưa.
7. Xem/in lại hóa đơn từ đơn hoàn tất. Lịch sử thanh toán thu gọn mặc định; cài đặt in nằm trong **Cài đặt in**.

Đọc cần `orders.read`. Tạo khách/mở ca/tạo đơn/thu tiền/hủy thêm `orders.create`. Chọn SKU/xem lô thêm `inventory.read`. Chỉ người tạo đơn thao tác thanh toán/hủy nháp trong ca gốc đang mở; backend xác thực lại.

Giá, khuyến mãi, tồn tốt, FEFO và tiền do backend quyết định. Nháp không giữ chỗ/trừ kho. Khi nhận một phần tiền hoặc cần đối soát, app ẩn QR toàn bộ đơn và không yêu cầu khách chuyển lại. Đổi/trả/hoàn tiền thuộc F05/F06; quản lý chương trình khuyến mãi và đóng ca thuộc module riêng.

Chủ cửa hàng mở **Quản lý → Ngân hàng nhận tiền**, hoặc nút cùng tên trong **Bán hàng**, để nhập ngân hàng, số tài khoản và tên chủ tài khoản. Nhân viên không thấy mục cấu hình. Các khóa PayOS và khóa mã hóa chỉ nằm ở backend. Tài khoản nhận tiền phải khớp kết nối thanh toán phía máy chủ; nhập ngân hàng không tự tạo kết nối cho tài khoản khác. Webhook phía backend vẫn cần cấu hình để xử lý khi app đã đóng.

Chuông thông báo hiển thị số chưa đọc, yêu cầu chủ thêm ngân hàng và các đơn cần đối soát. Chạm thông báo mở cấu hình ngân hàng hoặc chi tiết đơn tương ứng; chỉ đánh dấu đã đọc sau khi API thành công.

Mọi đường vào nhận hàng dùng chung màn xem trước có thời điểm thực nhận, số phiếu giao/căn cứ giao nhận, ghi chú và chia lô. Nhân viên giữ giá đã duyệt và không chi tiền NCC. Chủ cửa hàng ghi nhận khoản trả tiền mặt kèm thời điểm, ghi chú, số đã trả dự kiến và mã lần trả; số còn phải trả lấy sau giảm trừ trả hàng. Mất kết nối cho phép kiểm tra lịch sử hoặc gửi lại đúng mã lần trả, không tạo một khoản chi mới.

Ảnh giao nhận (13/12/2026): màn **Nhận hàng** có **Chụp ảnh** và **Chọn ảnh**; tối đa 10 ảnh JPG/PNG/WebP, mỗi ảnh 5 MB. Có ảnh thì không bắt nhập mã phiếu giao/người giao. Chạm ảnh để phóng to, bỏ ảnh trước khi xem trước; ảnh chỉ gửi cùng token khi xác nhận nhập kho. Xem lại ở chi tiết phiếu hoặc màn xem/in, có người ghi nhận và giờ lưu. Camera/thư viện dùng `image_picker`, iOS đã bổ sung mô tả quyền giao nhận; Android giữ quyền camera hiện có. Đơn `FULL_ON_RECEIPT` tự tính trả đủ theo lượng thực nhận và chỉ chủ cửa hàng thực hiện. Xem [quy tắc và hướng dẫn kiểm tra](../nghiệp%20vụ/GA_02_ANH_GIAO_NHAN.md).

In khổ 58/80 mm qua hộp thoại hệ thống, có tùy chọn mở in một lần sau thanh toán và in lại thủ công. Lần đầu cần mạng tải phông tiếng Việt. Gọi lệnh in không chứng minh giấy đã in; kiểm tra máy in thực tế. In lỗi không thanh toán lại.

## Mất kết nối và kiểm tra

Khóa nút ghi khi xử lý. Confirm nhận hàng/tạo đơn/thanh toán mất kết nối cần tra cứu kết quả hoặc tải lại chứng từ trước khi thử tiếp; không retry ghi tự động. Tiền dùng `BigInt` theo đơn vị 1/100, giữ số thập phân chính xác.

```powershell
flutter test
dart analyze lib/features/commerce lib/features/purchases lib/features/sales lib/features/payments lib/features/notifications lib/features/home/home_screen.dart test/commerce_test.dart test/payment_workflow_test.dart
flutter build web
flutter build apk --debug
```

`test/commerce_test.dart` kiểm tra tiền/giới hạn, nhận một phần/chia lô, trả thêm NCC, payload API/multipart/snapshot, mất kết nối, chống gửi trùng, giỏ hàng/khuyến mãi và quyền. Chạy cùng test model F07/F08 hiện có. Test dùng mock, chưa thay cho kiểm tra Supabase/PostgreSQL, thiết bị và máy in thật.

`test/payment_workflow_test.dart` kiểm tra QR tự động, thanh toán một phần, hết hạn, đối soát, ngừng kiểm tra khi app vào nền, quyền ngân hàng/duyệt mua/giá nhận, gửi lại cùng mã khoản trả NCC và lỗi đánh dấu thông báo đã đọc.

`test/purchase_receipt_photos_test.dart` kiểm tra camera/thư viện, quyền, loại/dung lượng ảnh, bytes bất biến và SHA-256, multipart, nhận bằng ảnh không cần gõ căn cứ, giữ ảnh khi quay lại, bỏ ảnh, tự tính trả đủ và xem/tải lại ảnh. Chạy cùng hai bộ trên: **57 test đạt**, analyzer các file sửa không có vấn đề. Chưa kiểm tra camera trên điện thoại thật.

Trên DB thử: NCC/danh mục → PO → nhận hai đợt/chia lô → trả thêm → đối chiếu kho/nợ; tiếp theo bán tiền mặt/chuyển khoản/giảm 100% → đối chiếu đơn/tồn/payment/ledger. Thử rớt mạng sau confirm rồi tải lại để bảo đảm không ghi hai lần. Kiểm tra chọn file, camera và in 58/80 mm trên thiết bị đích.

## Kết quả kiểm tra 13/12/2026

- Toàn bộ 104 test đạt, gồm nghiệp vụ, model và golden. Test golden cần `FLUTTER_ROOT` trỏ tới Flutter SDK để nạp đúng font MaterialIcons; không cập nhật ảnh mẫu.
- `dart analyze` trên toàn bộ phần mã mua hàng/bán hàng/ngân hàng/thông báo và các file sửa liên quan: không có vấn đề.
- Build Web thành công.
- Build APK Android debug thành công: `build/app/outputs/flutter-apk/app-debug.apk`.
- Chưa kiểm thử chuyển tiền, webhook PayOS, camera native và máy in trên thiết bị thật.

## Kết quả kiểm tra 23/11/2026

- Flutter: 52 test đạt (31 test commerce mới và 21 test model hiện có).
- Backend liên quan: 91 test nghiệp vụ và 4 test Swagger F03/F04 đạt; TypeScript `tsc --noEmit` đạt.
- Analyzer không có lỗi/cảnh báo trong phần code mới. Toàn app còn 6 lint mức info có sẵn trong màn sản phẩm và `main.dart`.
- Build Web thành công; Android Dart bundle debug biên dịch thành công.
- Chưa có APK: tải Gradle 8.14 bị connection reset; thử Gradle có sẵn ở chế độ offline thiếu plugin Kotlin DSL. Cần hoàn tất tải build dependencies rồi chạy lại `flutter build apk --debug`.
- Chưa kiểm thử giao dịch trên DB thật, camera/chọn file native hoặc máy in thật.
