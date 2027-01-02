# Tờ ghi chú nhanh — `abc-app` (dành cho session mới)

## Cập nhật phiên 02/01/2027 — xử lý xung đột PR #12 với dev

- Ghép `origin/dev` tại `07b7071` vào nhánh `feature/staff-purchasing-mobile-commerce`; xử lý 13 file xung đột sau khi dev nhận PR #11.
- Giữ thay đổi mới của dev về luồng kiểm kê/hủy hàng, nhãn người đếm, thư viện `material_ui` và Flutter **3.50.4** trong cả hai workflow. Đồng bộ import của các widget kiểm nhận/quét mã/ghi chú mới với thư viện giao diện của dev.
- Giữ logic nhận lẻ/nguyên lô, giỏ bán nháp, quyền nhân viên, test đã sửa và kiểm tra trạng thái khóa kiểm kê đúng nghĩa `allowed`. Giữ khóa lựa chọn radio khi đang xử lý hoặc không đủ hàng trên kệ.
- Không chạy test, analyze, build, app/server hoặc UI automation tại máy theo hướng dẫn người dùng. Cần CI sau khi push để xác nhận bản ghép.

## Cập nhật phiên 02/01/2027 — đồng bộ test với luồng mua/bán hiện tại

- Đã đọc log CI run `53271830145` tại head `45aed48`: Analyze thành công, 110 test qua và 8 test lỗi; Secret scan thành công. Cả 8 lỗi nằm ở finder giao diện hoặc kỳ vọng nghiệp vụ cũ trong test.
- Cập nhật nhãn số lượng/giá có đơn vị, nút điền đủ và kiểm tra QR thực tế thay cho đoạn hướng dẫn đã bỏ. Thông báo lỗi đánh dấu đã đọc được kiểm tra qua nút, số chưa đọc và kiểu chữ; thêm bước thử lại thành công, không tìm icon chấm tròn đã bỏ.
- Thay test ép trả hết/chặn nhân viên bằng kiểm tra chủ nhận trước trả sau hoặc nhập khoản trả ngay và nhân viên không có quyền tài chính vẫn nhận với paidAmount = 0. Giữ kiểm tra minh chứng, ảnh, giá chỉ đọc và chống xác nhận lặp.
- Fixture đơn mua có đơn vị cơ sở; preview giả tính tổng theo giá nguyên kiện và hàng lẻ. Bổ sung các trường hợp giá kiện không chia hết, hàng lẻ đi kèm, giữ cùng lô sản xuất, giới hạn lượng cộng dồn và chỉ nhận hàng lẻ.
- Chỉ sửa test và ghi chú, không sửa nghiệp vụ app để khớp kỳ vọng cũ. Không chạy test, analyze, build, app/server hoặc UI automation tại máy; cần CI mới để xác nhận.

## Cập nhật phiên 02/01/2027 — kiểm tra lại CI PR #12

- PR #12 vẫn mở, head `04a60b66b485e997b3997687814d0572e8404807`; CI run `53270445685` thất bại ở Analyze với đúng 1 mục `use_build_context_synchronously` tại `lot_detail_screen.dart:286:44`. Unit tests bị bỏ qua; Secret scan run `53270445644` thành công.
- Callback giao việc hủy dùng `context` của `build`, nên phải kiểm tra `context.mounted` trước điều hướng sau `await`; đã thay kiểm tra `State.mounted` tại callback này.
- Chỉ sửa working copy, chưa commit/push. Không chạy test, analyze, build, app/server hoặc UI automation; trạng thái CI trên GitHub chưa được xác nhận lại sau sửa.

## Cập nhật phiên 02/01/2027 — nhận lẻ và nhận theo quy cách

- Đã đối chiếu mã web `receive-form.tsx`, `purchase-input.ts`, `purchase-units.tsx` và hợp đồng `abc-backend/docs/purchase-units.md` trước khi sửa app; không chạy web hoặc kiểm tra UI thực tế.
- Kiểm nhận dùng snapshot quy cách của đơn mua: chọn nhận lẻ, quy cách đã đặt hoặc thùng/hộp/lô khác; nhãn lượng và giá ghi rõ đơn vị. Hỗ trợ hàng lẻ đi kèm với giá riêng, giữ nhóm kiện đã đặt, thêm lại dòng đã bỏ và chia lô sản xuất. Mã lô sản xuất/HSD độc lập với đơn vị mua Lô/Thùng.
- Tiến độ, giới hạn nhận, điền đủ và quét mã tính theo lượng cơ sở. Mỗi lần quét SKU cộng 1 sản phẩm lẻ, không cộng cả kiện. Payload tách nguyên kiện/hàng lẻ thành các dòng cùng poItemId và thông tin lô; giá kiện được giữ nguyên, giá cơ sở quy đổi HALF_UP bằng BigInt.
- Xem trước, chi tiết đơn mua, chi tiết phiếu nhận và bản in thể hiện quy cách/đơn giá đúng đơn vị; giữ luồng quyền, ảnh giao nhận, token và tra cứu khi chưa rõ kết quả.
- Không sửa web/backend; không chạy test, analyze, build, app/server hoặc UI automation theo hướng dẫn người dùng. Chưa xác nhận trên thiết bị hoặc CI.

## Cập nhật phiên 02/01/2027 — sửa lỗi analyzer của PR #12

- Đã đọc log CI run `53269967892`: cài package thành công, `flutter analyze` báo 30 mục (3 warning, 27 info); bước unit test bị bỏ qua. Secret scan thành công.
- Sửa các mục được log chỉ ra: công khai kiểu trả về counter kiểm kê, dùng initializing formal cho field riêng, bỏ import/nhánh null thừa, chuẩn hóa map có giá trị nullable và ngoặc khối; chuyển các lựa chọn radio sang `RadioGroup` với trạng thái khóa tương ứng.
- Sửa kiểm tra quyền mở tạo phiếu hủy ở chi tiết lô: chỉ mở khi lô không khóa bởi kiểm kê. Bổ sung kiểm tra `mounted` trước điều hướng sau các tác vụ bất đồng bộ khi tạo phiếu/giao việc hủy.
- Không chạy test, analyze, build hay app/server tại máy theo hướng dẫn người dùng. Cần kết quả CI mới để xác nhận sau khi push; chưa xác nhận toàn bộ app hoạt động trên thiết bị.

## Cập nhật phiên 02/01/2027 — chuẩn bị nhánh mua hàng và mobile commerce

- Nhánh `feature/staff-purchasing-mobile-commerce` gom các thay đổi mua hàng, quét mã, giỏ bán nháp và giao diện đang có trong working copy. BE/FE cùng tên nhánh, đã đưa lên `origin/dev` mới nhất khi chuẩn bị commit; app đã đồng bộ với `origin/dev`.
- CI và release APK dùng Flutter **3.44.0 / Dart 3.12.0**, đồng bộ với SDK đã cài và `pubspec.lock`. CI kiểm tra cả PR và các lần push `dev`.
- Cập nhật fixture duyệt đơn sang `paymentPolicy`/`maxPayments`, tài khoản nhân viên không có `finance.read`, và finder số lượng/trạng thái xử lý theo các điều khiển mới.
- Chỉ đọc mã/cấu hình; không chạy test, analyze, build, app/server hay UI automation. Chưa xác nhận CI hoặc luồng thực tế trên thiết bị.

## Cập nhật phiên 02/01/2027 — nhân viên tạo nháp và nhận hàng NCC

- Quyền đọc chứng từ mua: `inventory.read` kèm `inventory.receive` hoặc `finance.read`; tạo nháp/nhận hàng vẫn cần `inventory.receive`. Đồng bộ màn đơn mua, phiếu nhập và chi tiết; không cấp quyền tài chính cho nhân viên.
- Nhân viên lập đề nghị mua DRAFT, chờ chủ duyệt rồi tự kiểm đếm/xác nhận nhận hàng. Giữ kiểm tra giá đã duyệt, số lượng còn lại, lượt nhận, ảnh và tra cứu khi chưa rõ kết quả. Ẩn khoản chi/công nợ trong danh sách, chi tiết, xem trước và phiếu in khi thiếu `finance.read`.
- Backend `abc-backend`: thay chặn tài chính toàn module bằng danh sách API nghiệp vụ được phép cho nhân viên; các API khác vẫn cần tài chính. Lọc thanh toán/công nợ/giá vốn tổng hợp khỏi phản hồi nhân viên. Token xem trước của nhân viên chỉ giữ dấu phiên bản chính sách giá, không chứa cấu hình lợi nhuận; xác nhận vẫn kiểm tra phiên bản.
- Không sửa web. Theo yêu cầu người dùng: không chạy test, analyze, build, app/server hoặc UI automation; dừng sau chỉnh sửa. Cần triển khai backend và bản app mới để áp dụng.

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

- Flutter **3.50.4** / Dart **3.14.4**. Backend chạy ở cổng **5000**, `/health` phải OK.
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

## Cập nhật phiên 31/12/2026 — bán hàng và nhận hàng trên điện thoại

- Giữ bảng màu/theme và các module khác. Thêm nút **Bán hàng tại quầy** trên AppBar tab **Hóa đơn** để mở màn bán hàng đã có, giữ các nút tra cứu/lọc hiện tại.
- `sales/screens/sale_editor_screen.dart`: quét nhiều SKU trong một phiên, tăng/giảm số lượng với vùng chạm lớn, tổng tạm tính và nút thanh toán ở cuối màn hình. Giỏ nháp tự lưu bằng `sales/services/sale_draft_store.dart`, tách theo máy chủ/cửa hàng/tài khoản, khôi phục cả mã đơn và trạng thái chưa rõ kết quả. Lưu trạng thái tra cứu trước POST tạo đơn; không tự gửi giao dịch khi có mạng trở lại. Nháp lỗi không tự ghi đè; người dùng có thể chủ động xóa nháp.
- `purchases/screens/receive_order_screen.dart`: quét mã đối chiếu SKU còn thiếu trong đơn, không cộng vượt tổng lượng còn lại, chọn dòng lô khi SKU chia nhiều lô. Điền đủ chỉ bổ sung lượng thiếu, giữ lượng đã chia vào các lô. Có tiến độ đếm và thanh xem trước/xác nhận ở cuối màn hình. Giữ luồng ảnh giao nhận, preview/token, quyền và tra cứu khi chưa rõ kết quả.
- Dùng `mobile_scanner` có sẵn qua `commerce/widgets/commerce_scanner_screen.dart`: chống cộng lặp khi giữ cùng mã trước camera, nút quét lại cùng mã, rung khi thêm thành công, nhập mã khi không mở được camera. Camera tự theo lifecycle của thư viện.
- Hai widget mới nằm ở `core/widgets/mobile_commerce_controls.dart`; không thay widget/theme đang được các module khác dùng. Không thêm dependency, không sửa backend/web.
- Nháp ngoại tuyến hiện chỉ áp dụng cho giỏ bán, chưa lưu lâu dài phiếu kiểm nhận/ảnh. Tạo đơn, tính giá chính thức, nhập kho và thanh toán vẫn cần máy chủ.
- Theo yêu cầu người dùng: **không chạy test, analyze, build, app, server hoặc UI automation** trong phiên này. Chưa xác nhận chạy thực tế/camera trên thiết bị.

## Cập nhật phiên 01/01/2027 — lối vào duyệt đơn mua trên điện thoại

- Màn `purchase_receipts_screen.dart` đổi tiêu đề thành **Phiếu nhập**, thêm nút **Đơn mua** cho người có quyền xem và nút **Chờ duyệt** cho chủ cửa hàng có quyền nhận hàng. Cả hai dùng danh sách đơn mua hiện có; quay lại thì tải lại phiếu nhập.
- `purchase_orders_screen.dart` nhận `initialStatus`; lối Chờ duyệt mở bộ lọc DRAFT ngay từ request đầu. Nhãn DRAFT hiển thị **Chờ duyệt** trong bộ lọc và thẻ đơn, có hướng dẫn mở đơn để duyệt và thông báo khi danh sách chờ duyệt trống.
- Tạo đơn từ phiếu nhập bằng tài khoản chủ cửa hàng sẽ mở danh sách Chờ duyệt; tạo đơn ngay trong danh sách đơn mua sẽ xóa từ khóa cũ và chuyển bộ lọc về Chờ duyệt để thấy đề nghị mới.
- Dùng nguyên luồng `PurchaseOrderDetail` → **Duyệt đặt hàng** → **Nhận hàng**; không đổi quyền hoặc API duyệt, không sửa module khác/backend/web.
- Theo yêu cầu người dùng: dừng sau chỉnh sửa, không chạy test, analyze, build, app/server hoặc kiểm tra UI. Chưa xác nhận luồng trên thiết bị thực tế.

## Cập nhật phiên 01/01/2027 — chọn thỏa thuận thanh toán khi duyệt

- `purchase_decision_dialog.dart`: thay ô nhập điều khoản tự do bằng danh sách xổ xuống theo web: **Không giới hạn số lần trả** / **Giới hạn số lần trả**. Chọn giới hạn sẽ hiện danh sách cuộn **1–12 lần** cho mỗi phiếu nhận hàng. Lấy mặc định từ `supplier.paymentPolicy` và `supplier.maxPayments`, yêu cầu chọn hợp lệ trước khi duyệt và hiển thị giải thích tương ứng.
- Payload duyệt gửi `paymentPolicy` và `maxPayments` đúng quy ước web/backend, không gửi điều khoản gõ tay. Giữ fingerprint, ngày đến hạn, ghi chú và luồng hủy/đóng thiếu hiện có.
- `receive_order_screen.dart`: đồng bộ ý nghĩa của lựa chọn không giới hạn với web/backend hiện tại: không tự ép trả đủ tiền hoặc chặn nhân viên nhận hàng. Chủ cửa hàng nhập khoản trả ngay, nhân viên luôn gửi 0; các giới hạn và mức tối thiểu vẫn do backend kiểm tra khi xem trước/xác nhận.
- Không thêm dependency, không sửa web/backend hoặc các module khác. Theo yêu cầu người dùng, không chạy test, analyze, build, app/server hay UI automation; dừng sau chỉnh sửa.

## Cập nhật phiên 01/01/2027 — thu gọn ghi chú và nội dung giao diện mua/bán

- Thêm `core/widgets/collapsible_note_field.dart`: mặc định chỉ hiện nút nhỏ **Thêm ghi chú**, bấm mới mở ô nhiều dòng; có nút thu gọn và giữ nguyên nội dung trong controller. Áp dụng cho ghi chú duyệt mua, giao nhận, khoản trả NCC, hồ sơ NCC và điều kiện cung cấp. Lý do hủy/đóng thiếu bắt buộc vẫn hiển thị trực tiếp; ghi chú đã lưu trên chi tiết chỉ hiện khi có nội dung.
- Bỏ các đoạn giới thiệu/mẹo thao tác/ví dụ nhập tiền lặp lại trong giỏ bán, kiểm nhận, duyệt đơn, danh sách đơn mua, tạo đơn/phiếu, ảnh giao nhận, quét mã, mở ca và cài đặt in. Giữ tổng tiền, lượng đếm, điều kiện chọn thanh toán, trạng thái, quyền, lỗi và thông tin tra cứu giao dịch chưa rõ kết quả.
- Thanh tổng tiền chỉ hiển thị dòng phụ khi có nội dung; không chừa dòng trống. Không đổi payload ghi chú, API hay nghiệp vụ mua/bán; không thêm ghi chú bán hàng khi API chưa có trường tương ứng.
- Không sửa web/backend hoặc module ngoài phạm vi mua/bán. Theo hướng dẫn người dùng, không chạy test, analyze, build, app/server hoặc UI automation; dừng sau chỉnh sửa.

## Cập nhật phiên 01/01/2027 — tách Đơn mua và Chờ duyệt

- `purchase_orders_screen.dart` trở thành màn nhập hàng chính với hai mục riêng: **Đơn mua** (mặc định, chỉ ORDERED/PARTIALLY_RECEIVED/COMPLETED/CLOSED_SHORT) và **Chờ duyệt** (chỉ DRAFT, không có bộ lọc sang trạng thái khác). Tạo đơn mới chuyển sang Chờ duyệt; duyệt thành công chuyển về Đơn mua. Nhân viên vẫn chỉ có quyền đọc/tạo/nhận theo quyền hiện có, không được duyệt.
- `purchase_order_feed.dart` phân trang bằng con trỏ trang nguồn và bộ đệm: lọc đúng nhóm đơn, giữ thứ tự máy chủ, bỏ ID trùng và tiếp tục đọc khi một trang chỉ có đơn thuộc nhóm khác. Chỉ cập nhật con trỏ sau khi đọc thành công. Màn danh sách bỏ phản hồi cũ khi đổi nhóm/từ khóa/bộ lọc.
- Thẻ đơn đã duyệt còn thiếu hàng có nút **Nhận hàng**. Mở nhận hàng tải chi tiết mới và kiểm tra trạng thái/số đợt nhận trước khi dùng luồng kiểm nhận hiện có. Tải lại danh sách sau nhận hàng, duyệt/hủy hoặc đóng phần thiếu.
- `PurchaseOrderDetail.onApproved` là callback tùy chọn sau khi API duyệt thành công; màn chính dùng để trở về Đơn mua, các lối mở chi tiết khác vẫn giữ hành vi tải lại cũ.
- **Phiếu nhập** được mở bằng nút trên thanh tiêu đề; giữ tra cứu/lọc/in/thanh toán hiện có, bỏ hai nút dẫn vào cùng danh sách cũ. Nếu tạo đề nghị mua từ lịch sử phiếu, quay về mục Chờ duyệt.
- Các lối Nhập kho NCC ở dashboard/menu/Quản lý chỉ đổi đích sang màn nhập hàng mới; các mục nghiệp vụ khác giữ nguyên. Không sửa API/backend/web, không thêm dependency.
- Theo hướng dẫn người dùng: không chạy test, analyze, build, app/server hoặc kiểm tra UI; dừng sau chỉnh sửa. Chưa xác nhận chạy thực tế trên điện thoại.
