# ABC Business Copilot — Mobile App

App Flutter cho nhân viên cửa hàng: bán hàng (POS), sản phẩm, mua hàng, kiểm kê, lô và hạn dùng, báo cáo, KPI.

> **Session mới / người mới:** đọc [`HANDOFF.md`](./HANDOFF.md) trước — tờ ghi chú 1 trang về cấu trúc, trạng thái đã làm / đang làm / còn lại.

Đây là một trong bốn phần của hệ thống:

| Phần | Stack |
|---|---|
| **`abc-app`** (repo này) | Flutter / Dart |
| `abc-backend` | Express + TypeScript, Prisma + PostgreSQL (Supabase) |
| `abc-frontend` | React 19 + Vite (web admin) |
| `abc-ai-service` | Python FastAPI (dự báo tồn kho) |

## Yêu cầu

| Môi trường | Phiên bản |
|---|---|
| Flutter | 3.41.9 (stable) |
| Dart SDK | `^3.11.5` |
| Backend | phải chạy trước ở cổng **5000** |

## Chạy

```bash
flutter pub get
flutter run
```

### Địa chỉ API

`lib/core/network/api_client.dart` chọn địa chỉ theo thiết bị:

| Thiết bị | Địa chỉ |
|---|---|
| Emulator Android | `http://10.0.2.2:5000` |
| Máy thật | LAN IP của máy chạy backend, ví dụ `http://192.168.1.10:5000` |

`10.0.2.2` **chỉ đúng trên emulator**. Dùng máy thật hoặc đổi mạng Wi-Fi thì phải sửa LAN IP trong file trên.

Timeout của Dio là 25s, phải lớn hơn timeout server (backend 1,5s × 2 địa chỉ). Đừng hạ xuống thấp hơn, nếu không client sẽ tự cắt trước và nuốt mất thông báo lỗi thật từ server.

## Cấu trúc

```
lib/
├── core/                 # hạ tầng dùng chung
│   ├── network/          # Dio, chọn base URL, interceptor
│   ├── auth/             # phiên đăng nhập Supabase
│   ├── config/ theme/ services/ utils/
│   └── widgets/          # widget dùng chung
└── features/             # mỗi domain một thư mục
    ├── auth/ home/
    ├── pos/ invoices/ products/ purchases/
    ├── audits/ lots/ scrap/ alerts/
    └── kpi/ management/ ai_advisor/
```

Mỗi feature gồm `screens/`, `services/`, `models/`, `widgets/`.

Widget nào dùng ở từ hai màn hình trở lên thì đặt ở `lib/core/widgets/`, **không** copy-paste rồi sửa riêng lẻ — sửa một chỗ mà quên chỗ kia là lỗi đã gặp.

## Thư viện chính

| Thư viện | Dùng cho |
|---|---|
| `supabase_flutter` | Đăng nhập, phiên người dùng |
| `dio` | Gọi API backend |
| `shared_preferences` | Lưu cấu hình cục bộ |
| `intl` | Định dạng ngày và số |
| `mobile_scanner`, `barcode_widget` | Quét và in mã vạch |
| `image_picker` | Chọn ảnh minh chứng |
| `printing`, `pdf` | In phiếu và xuất PDF |

## Kiểm tra chất lượng

```bash
flutter analyze
flutter test
flutter test test/preview      # golden test, chỉ chạy ở máy dev
```

`flutter analyze` phải sạch (0 issue) trước khi mở PR — CI cũng chạy lệnh này.

Golden test trong `test/preview/` so sánh từng pixel với ảnh trong `test/preview/goldens/`, nên kết quả phụ thuộc font của máy. Chạy ở máy dev, CI bỏ qua thư mục này.

## Build APK

CI tự build khi push tag phiên bản:

```bash
git tag v1.0.0
git push origin v1.0.0
```

APK đính kèm ở tab **Releases** của repo. Bản này ký bằng debug key (`android/app/build.gradle.kts`) — đủ để cài máy thật nội bộ, **không** dùng để phát hành lên store.

## Tài liệu khác

- `HANDOFF.md` — tờ ghi chú nhanh & trạng thái công việc cho session mới
- `AGENTS.md` (thư mục dự án, cùng cấp repo này) — quy ước code và các bẫy đã gặp
- `PROJECT_CONTEXT.md` — bối cảnh nghiệp vụ, thuật ngữ
- `IMPLEMENTATION_PLAN.md` — trạng thái từng hạng mục MOB-xx
