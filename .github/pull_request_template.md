<!--
PR template — abc-app (Flutter).
Điền đủ 6 mục. Mục không áp dụng ghi "Không áp dụng", đừng xoá mục.
Mục 5: dán output thật, không viết "đã test OK".
-->

## 1. Mục đích thay đổi

<!-- Vì sao cần PR này? Sửa lỗi gì, thêm năng lực gì? 1-3 câu. -->

## 2. Hạng mục / issue liên quan

- Hạng mục trong `IMPLEMENTATION_PLAN.md`: `MOB-xx`
- Issue: #

## 3. Những gì đã thực hiện

| Loại | Nội dung |
|---|---|
| Feature | `lib/features/...` |
| Screen | |
| Service / model | |
| Widget dùng chung | `lib/core/widgets/...` |

- [ ] Sửa lỗi
- [ ] Tính năng mới
- [ ] Refactor (không đổi hành vi)
- [ ] **Cần đổi API backend** → bắt buộc điền mục 6
- [ ] **Đổi golden test** (nếu có, đính kèm ảnh before/after)

## 4. Ảnh / video minh hoạ

<!-- BẮT BUỘC với mọi thay đổi UI: ảnh chụp màn hình trước/sau, hoặc video ngắn thao tác.
Nếu ảnh sẽ dùng cho báo cáo DOCX: chụp ở scale 2x để đạt >= 300 DPI tại đúng chiều rộng hiển thị. -->

## 5. Kết quả kiểm tra

```bash
flutter analyze
flutter test
```

- [ ] `flutter analyze` 0 issue
- [ ] `flutter test` pass hết (… / …)
- [ ] Đã chạy thử: emulator (10.0.2.2) / máy thật (LAN IP) — ghi rõ đã chạy cái nào

## 6. Rủi ro cần lưu ý

- **Phụ thuộc backend**: cần PR/deploy backend nào trước? Endpoint/field nào đổi?
- **Địa chỉ API**: `10.0.2.2` chỉ đúng trên emulator. Máy thật đổi mạng phải sửa LAN IP trong `lib/core/network/api_client.dart` — đã kiểm tra?
- **Widget trùng lặp**: có copy-paste widget rồi sửa riêng thay vì đặt ở `widgets/` không?
- **Định dạng tiền**: hiển thị theo decimal từ API, không parse float?
- **Thiết bị màn hình nhỏ**: layout có tràn (overflow) không?

## Checklist reviewer

- [ ] Không hard-code URL/token trong code
- [ ] Không sửa test cũ để pass
- [ ] Ảnh/video đính kèm khớp với mô tả ở mục 3
- [ ] `flutter analyze` sạch (không để warning mới)
