# Tờ ghi chú nhanh — `abc-app` (dành cho session mới)

> **Snapshot:** 2026-12-27 · nhánh `feat/mobile-catalog-and-tools` · đã merge `origin/dev` (`686e4ca`)
> Đọc file này trước khi sửa code (~3 phút). Chi tiết hơn: [`README.md`](./README.md) và [`../AGENTS.md`](../AGENTS.md).
> Khi kết thúc một phiên làm việc, cập nhật mục **Đang làm / Còn lại** ở dưới để phiên sau không phải đoán lại.

---

## 1. Dự án & bản đồ repo

`abc-app` là **app Flutter/Dart** cho nhân viên cửa hàng trong hệ thống **ABC — AI Business Copilot** (bán lẻ thời trang/mỹ phẩm đa cửa hàng, đồ án SEP490). Cùng workspace `D:\ki9\sep`:

| Thư mục | Vai trò |
|---|---|
| `abc-app/` | Mobile (repo này) |
| `abc-backend/` | Express 5 + TS + Prisma/PostgreSQL + Supabase Auth, cổng **5000** — **phải chạy trước** |
| `abc-frontend/` | Web admin (React 19 + Vite) |
| `abc-ai-service/` | Python FastAPI dự báo tồn kho (chỉ backend gọi nội bộ `127.0.0.1:8001`) |

Tài liệu cấp workspace: `../AGENTS.md` (quy ước + bẫy), `../PROJECT_CONTEXT.md` (F01–F11, trạng thái báo cáo), `../COMMITTED_SCOPE.md` (phạm vi cam kết), `../IMPLEMENTATION_PLAN.md` (checklist MOB-xx/F0x), `../docs/PROJECT_KNOWLEDGE_BASE.md` (knowledge base toàn hệ, cập nhật 17/12/2026).

## 2. Điểm vào & cấu trúc code

```
lib/main.dart               Supabase.initialize -> _AuthGuardScreen -> LoginScreen / HomeScreen
lib/core/
  config/                   app_config.dart (Supabase URL/key, IP LAN, OAuth scheme), server_address_store.dart
  network/                  api_client.dart (Dio + JWT + x-business-id + fallback IP), api_error.dart
  auth/permission_gate.dart, theme/app_theme.dart (pastel bento), widgets/app_widgets.dart (dùng chung)
lib/features/<domain>/      screens/ services/ models/ widgets/
  auth  home  products  invoices  purchases  audits  lots  scrap  alerts  kpi  management  settings
  commerce  sales  inventory  notifications  payments  (từ dev F03/F04)
```

`HomeScreen` giữ **4 tab** pastel (0 `HomeDashboardTab` Bento + quick menu, 1 `ProductCatalogTab`, 2 `InvoicesScreen`, 3 `ManagementHubScreen`) và nút FAB giữa mở thao tác nhanh, **không** dùng thanh 9 tab của `dev`. Các luồng mới từ `dev` (`PurchasesScreen` F03, `SalesScreen` F04, `NotificationsScreen`, `ServerSettingsScreen`) nằm trong menu nhanh góc trên phải; `BankSettingsScreen` (Owner) nằm trong tab Quản lý.

**Luồng xác thực:** Supabase Auth (email + Google OAuth PKCE, `io.supabase.abcapps://login-callback`) → `/auth/me` → lưu `active_business_id` trong SharedPreferences → mọi request Dio gắn `Authorization: Bearer <token>` + `x-business-id`.

## 3. Chạy & kiểm tra

```bash
flutter pub get
flutter run                         # hoặc --dart-define=API_BASE_URL=http://<IP>:5000/api
flutter analyze                     # phải 0 issue (CI cũng chạy)
flutter test                        # chạy từng file *_test.dart, trừ test/preview/
flutter test test/preview           # golden test pixel — CHỈ chạy ở máy dev (phụ thuộc font), CI bỏ qua
```

- Flutter **3.41.9** / Dart **3.11.5**. Backend chạy ở cổng **5000**, `/health` phải OK.
- Địa chỉ backend: Emulator `10.0.2.2:5000/api`; máy thật = IP LAN (hiện tại `192.168.88.168:5000/api` trong `app_config.dart`, **đổi Wi-Fi là phải sửa**); có thể đổi lúc chạy trong màn hình Cài đặt (`ServerAddressStore`).
- Timeout Dio: `connectTimeout 5s`, `receiveTimeout 25s` (phải lớn hơn ngân sách server 1,5s × 2 địa chỉ Supabase). Chỉ `GET/HEAD` mới fallback sang địa chỉ khác; request ghi **không** retry để tránh tạo trùng bản ghi.
- CI: `.github/workflows/ci.yml` (analyze + unit test), `release-apk.yml` (build APK khi push tag `v*`), `secret-scan.yml`, `dependabot.yml`. APK hiện ký **debug key** — chỉ cài nội bộ.

## 4. Trạng thái: đã làm / đang làm / còn lại

### ✅ Đã làm (đã commit & push)
- **MOB-01** Đăng nhập email/Google OAuth native + chọn cửa hàng + màn hình Cài đặt đổi địa chỉ backend.
- **MOB-02** Tra cứu/quản lý sản phẩm, biến thể, danh mục & thuộc tính, upload ảnh, quét/in tem mã vạch.
- **MOB-04 / F07** Kiểm kê: tạo đợt, phân công đếm, đếm thực tế (kèm ảnh), duyệt chênh lệch + `RealtimeService`.
- **F08** Lô & hủy hàng: gán kệ, gán task hủy, in nhãn lô, tạo/duyệt phiếu hủy kèm ảnh chứng từ.
- **MOB-05 / MOB-06** Cảnh báo, báo cáo, sổ quỹ/ca trực, khách hàng/NCC, hóa đơn, nhập kho; UI Pastel Bento + CI/PR template/release APK.
- **7 commit gần nhất (`e4b4a17`..`562031e`)**: fallback địa chỉ backend + thông báo lỗi rõ, chống đăng nhập chạy 2 lần, gỡ POS/AI Advisor/KPI khỏi điều hướng, bỏ "Mở ca" trong sổ quỹ, sửa extended FAB cụt chữ & bỏ `—` ở chi tiết NCC, đồng bộ logo menu với login, thêm `HANDOFF.md`/`AGENTS.md`.
- Kiểm tra tại snapshot: `flutter analyze` **0 issue**; unit test (không tính `test/preview/`) **118 entry đều pass**; golden pass.

### 🔧 Đang làm — merge `origin/dev` (`686e4ca`, PR #7/#8)
- Kéo `dev` vào nhánh này, **giữ shell pastel 4 tab** (không lấy thanh 9 tab của `dev`, không khôi phục KPI vào hub). Các luồng mới từ `dev` (F03/F04 `PurchasesScreen`/`SalesScreen`, `NotificationsScreen`, `ServerSettingsScreen`) gắn vào menu nhanh; `BankSettingsScreen` (Owner) vào tab Quản lý.
- Giải quyết xung đột: `README.md`, `api_client.dart`, `audits_list_screen.dart` (đã tự/được giải trước), `home_screen.dart`, `management_hub_screen.dart`, `print_lot_labels_screen.dart` (giữ `RadioGroup` cho Flutter 3.41 + gọi `_savePreferences()`).
- Bổ sung `_hasUnassigned` bị rơi khi auto-merge, chuyển các `Radio` deprecated sang `RadioGroup`, sửa lint từ code `dev` để `flutter analyze` sạch.
- `pubspec.yaml`: giữ `pdf: ^3.12.0`, `archive: 4.0.2` + thêm `crypto`, `file_selector` từ `dev` — **`dev` bumps `pdf 3.13.1`/`archive 4.7.1` cần Dart ≥3.12, trong khi máy/CI đang Flutter 3.41.9 (Dart 3.11.5)**. Không nâng lên bản đó nếu chưa nâng Flutter.

### ⬜ Còn lại / cần làm (theo thứ tự ưu tiên)
1. **Commit merge `origin/dev`** và push; sau đó kiểm tra trên máy thật các luồng F03/F04 vừa gắn vào menu nhanh (đặc biệt `SalesScreen` = POS mới từ `dev`: nếu không muốn có POS, gỡ tile này).
2. **Build APK & test luồng thật với `abc-backend`**: đăng nhập, đổi cửa hàng, quét mã, kiểm kê, lô/hủy, sổ quỹ, báo cáo trên máy thật.
3. Cấp workspace (ngoài repo này): 2 test backend đang fail, Operating Expenses & Audit Log, NFR P95, Docker/Redis, bổ sung màn hình `MOB-xx`/`AI-xx` vào Report3 & cập nhật Report5 — xem `../IMPLEMENTATION_PLAN.md`.

## 5. Bẫy & quy ước (đừng lặp lại)
- **Timeout client > server**; không hạ `receiveTimeout` xuống dưới 25s nếu không muốn nuốt lỗi thật từ server.
- `10.0.2.2` **chỉ đúng trên emulator Android**; máy thật dùng IP LAN / màn hình Cài đặt.
- Widget dùng ở ≥ 2 màn hình → đặt `lib/core/widgets/app_widgets.dart`, **không copy-paste rồi sửa riêng**.
- Tiền trong API là **chuỗi decimal** (`"100000.00"`), không dùng float; comment code tiếng Việt, định danh không dấu; commit message tiếng Anh (Conventional Commits).
- `*.supabase.co` có IP chết từ mạng VN → backend tự thử từng IP, không đổi về `fetch` trơn; `x-test-auth-id` chỉ bật khi `NODE_ENV !== "production"`.
- Skill trong `../.agents/skills/` là skill **frontend web**, không áp dụng cho Flutter widget.
- Không sửa `abc-backend` / `abc-frontend` khi được giao việc ở `abc-app` trừ khi người dùng yêu cầu rõ.
