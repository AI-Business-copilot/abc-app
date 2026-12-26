# AGENTS.md — `abc-app`

Khi bắt đầu session mới trong repo này, **đọc [`HANDOFF.md`](./HANDOFF.md) đầu tiên**: tờ ghi chú 1 trang gồm cấu trúc, lệnh chạy, trạng thái đã làm / đang làm (kể cả thay đổi chưa commit) / còn lại.

Sau đó tham khảo theo nhu cầu:
- [`README.md`](./README.md) — setup, kiến trúc thư mục, kiểm tra chất lượng, build APK
- [`../AGENTS.md`](../AGENTS.md) — quy ước code chung, lệnh toàn hệ thống, bẫy đã gặp
- [`../PROJECT_CONTEXT.md`](../PROJECT_CONTEXT.md), [`../COMMITTED_SCOPE.md`](../COMMITTED_SCOPE.md), [`../IMPLEMENTATION_PLAN.md`](../IMPLEMENTATION_PLAN.md), [`../docs/PROJECT_KNOWLEDGE_BASE.md`](../docs/PROJECT_KNOWLEDGE_BASE.md) — bối cảnh nghiệp vụ, phạm vi cam kết, checklist tiến độ, knowledge base toàn hệ

Quy tắc ngắn: comment tiếng Việt (định danh không dấu), widget dùng chung đặt `lib/core/widgets/`, tiền là chuỗi decimal, `flutter analyze` phải sạch trước PR. Quy tắc commit chuẩn: [`../.agents/rules/commit-message.md`](../.agents/rules/commit-message.md) (Conventional Commits, tiếng Anh, 1 thay đổi logic / commit).
