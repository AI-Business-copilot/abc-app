# Tờ ghi chú nhanh — `abc-app` (dành cho session mới)

> **Snapshot:** 2026-12-26 · nhánh `feat/mobile-catalog-and-tools` · HEAD `bd6258d`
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
```

`HomeScreen` có **4 tab** (0 `HomeDashboardTab` Bento 10 ô + quick menu, 1 `ProductCatalogTab`, 2 `InvoicesScreen`, 3 `ManagementHubScreen`) và nút FAB giữa mở thao tác nhanh.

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

### ✅ Đã làm (đã commit trên `bd6258d`)
- **MOB-01** Đăng nhập email/Google OAuth native + chọn cửa hàng + màn hình Cài đặt đổi địa chỉ backend.
- **MOB-02** Tra cứu/quản lý sản phẩm, biến thể, danh mục & thuộc tính, upload ảnh, quét/in tem mã vạch.
- **MOB-04 / F07** Kiểm kê: tạo đợt, phân công đếm, đếm thực tế (kèm ảnh), duyệt chênh lệch + `RealtimeService`.
- **F08** Lô & hủy hàng: gán kệ, gán task hủy, in nhãn lô, tạo/duyệt phiếu hủy kèm ảnh chứng từ.
- **MOB-05** Cảnh báo lô cận hạn / tồn dưới ngưỡng an toàn. **MOB-06** Dashboard KPI từ báo cáo bán hàng thật, biểu đồ tương tác, sổ quỹ/ca trực, khách hàng/NCC, hóa đơn, nhập kho.
- **UI** Pastel Bento áp dụng toàn app (`78be6e0`), kiểm thử smoke + golden, hạ tầng CI/PR template/release APK.
- Kiểm tra tại snapshot: `flutter analyze` **0 issue**; unit test (không tính `test/preview/`) **đều pass**.

### 🔧 Đang làm — **THAY ĐỔI CHƯA COMMIT trong working copy** (ưu tiên xử lý trước)
1. **Gỡ bỏ POS & AI Advisor khỏi app** (xóa 6 file `lib/features/pos/*`, `lib/features/ai_advisor/*`; bỏ ô/quick-action/hub tương ứng trong `home_dashboard_tab.dart`, `home_screen.dart`, `management_hub_screen.dart`; cập nhật kỳ vọng `test/pastel_ui_smoke_test.dart`).
   - ⚠️ Xung đột phạm vi: `MOB-03` (POS) và `MOB-07` (AI Advisor) vẫn được đánh dấu **đã xong** trong `IMPLEMENTATION_PLAN.md` và `PROJECT_KNOWLEDGE_BASE.md`. **Cần xác nhận với người dùng** đây là thu hẹp phạm vi có chủ đích hay chỉ dọn code tạm, trước khi commit/revert.
2. **Cải thiện kết nối & đăng nhập** (đã có test đi kèm `test/core/network_fallback_test.dart` — file mới, chưa track):
   - `api_client.dart`: danh sách địa chỉ dự phòng (`ServerAddressStore.candidates()`), nhớ địa chỉ kết nối được trong phiên, `connectTimeout` 15s → 5s, chỉ retry `GET/HEAD` lỗi `connectionTimeout/connectionError`.
   - `server_address_store.dart`: thêm `candidates()` / `buildCandidates()` thuần để test.
   - `api_error.dart`: thông báo lỗi tiếng Việt theo `DioExceptionType` thay vì chuỗi thô.
   - `app_config.dart`: đổi IP LAN `192.168.1.40` → `192.168.88.168`.
   - `login_screen.dart`: gom luồng `completeSignIn` bằng `_finishSignInFuture` để tránh chạy 2 lần / kẹt spinner giữa nút bấm và `onAuthStateChange`; `auth_service.dart` dùng `apiErrorMessage`.
   - `../docs/PROJECT_KNOWLEDGE_BASE.md` (ngày 17/12) **đã phản ánh** các thay đổi mạng này.
3. **Chỉnh UI theo yêu cầu (26/12, cũng chưa commit):** bỏ ô KPI khỏi `HomeDashboardTab` & `ManagementHubScreen`; bỏ nút/tính năng "Mở ca" trong `cashbook_screen.dart`; đổi logo trong menu nhanh (`home_screen.dart`) thành `AbcLogo(size: 34)` giống màn hình đăng nhập, hết overflow; `supplier_detail_screen.dart` bỏ hẳn dòng trường trống thay vì `'—'`; sửa gốc `floatingActionButtonTheme` trong `app_theme.dart` (bỏ `CircleBorder` ép làm cụt chữ extended FAB → nút "In phiếu" và "Thêm nhà cung cấp" hiện đủ chữ); đổi nhãn FAB NCC thành `'Thêm nhà cung cấp'`; thêm `test/ui_fixes_test.dart`, cập nhật `test/pastel_ui_smoke_test.dart`.

### ⬜ Còn lại / cần làm (theo thứ tự ưu tiên)
1. **Quyết định số phận của POS + AI Advisor** (xem mục 🔧) rồi **commit hoặc revert** toàn bộ working copy — đừng để thay đổi này nằm lửng qua session khác.
2. **Build APK & test luồng thật với `abc-backend`** (`IMPLEMENTATION_PLAN.md` Giai đoạn 4 còn ô này chưa tick): đăng nhập, đổi cửa hàng, quét mã, kiểm kê, lô/hủy, sổ quỹ, báo cáo trên máy thật.
3. Chạy `flutter test test/preview` trên máy dev để đối chiếu golden sau thay đổi UI; cập nhật ảnh golden nếu có chủ đích.
4. Cấp workspace (ngoài repo này): 2 test backend đang fail, Operating Expenses & Audit Log, NFR P95, Docker/Redis, bổ sung màn hình `MOB-xx`/`AI-xx` vào Report3 & cập nhật Report5 — xem `../IMPLEMENTATION_PLAN.md`.
5. Lưu ý lịch sử git: `origin/main` đã **revert PR #6 (fo3-fo4)** bằng `cd56a76`; nhánh này đã merge `origin/main` tại `bd6258d`, nên hai nhánh đang cùng cấu trúc `lib/features/*` (không có `commerce/`, `sales/`). Tránh kéo/cherry-pick nhầm code cũ của PR #6.

## 5. Bẫy & quy ước (đừng lặp lại)
- **Timeout client > server**; không hạ `receiveTimeout` xuống dưới 25s nếu không muốn nuốt lỗi thật từ server.
- `10.0.2.2` **chỉ đúng trên emulator Android**; máy thật dùng IP LAN / màn hình Cài đặt.
- Widget dùng ở ≥ 2 màn hình → đặt `lib/core/widgets/app_widgets.dart`, **không copy-paste rồi sửa riêng**.
- Tiền trong API là **chuỗi decimal** (`"100000.00"`), không dùng float; comment code tiếng Việt, định danh không dấu; commit message tiếng Anh (Conventional Commits).
- `*.supabase.co` có IP chết từ mạng VN → backend tự thử từng IP, không đổi về `fetch` trơn; `x-test-auth-id` chỉ bật khi `NODE_ENV !== "production"`.
- Skill trong `../.agents/skills/` là skill **frontend web**, không áp dụng cho Flutter widget.
- Không sửa `abc-backend` / `abc-frontend` khi được giao việc ở `abc-app` trừ khi người dùng yêu cầu rõ.
