---
id: INDEX-001
type: index
title: Bản đồ Chỉ mục Tài liệu & Hệ sinh thái lms-infrastructure
status: approved
version: 1.0
last_updated: 2026-09-26
---

# BẢN ĐỒ CHỈ MỤC TÀI LIỆU DỰ ÁN (GLOBAL DOCUMENT INDEX)

> **Repository:** `BrainZoneLMS/lms-infrastructure`  
> **Phạm vi:** Hạ tầng dịch vụ phụ trợ, Docker Compose 3 tầng Zero-Trust, 6 Logical Databases PostgreSQL, Redis 7, RabbitMQ 3.13 và MinIO S3.  
> **Quy chuẩn quản trị:** Tuân thủ cấu trúc tài liệu phân tầng theo [RULE-001](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/rules/documentation-management.md).

---

## Mục lục (Table of Contents) {#table-of-contents}

* 1. [Quy ước Chỉ mục & Mã định danh (Document ID Conventions)](#id-conventions)
* 2. [Tài liệu Kiến trúc & Thiết kế Hạ tầng Nội bộ](#internal-docs)
* 3. [Tài liệu Hướng dẫn & Quy chuẩn Vận hành](#guide-docs)
* 4. [Danh mục Quy tắc AI Agents (.agents/rules)](#rules-catalog)
* 5. [Danh mục Kỹ năng AI Agents (.agents/skills)](#skills-catalog)
* 6. [Tài liệu Tham chiếu Kiến trúc Bên ngoài (External Architecture Refs)](#external-refs)
* 7. [Quy trình Đồng bộ & Cập nhật Chỉ mục (Index Maintenance)](#index-maintenance)

---

## 1. Quy ước Chỉ mục & Mã định danh (Document ID Conventions) {#id-conventions}

Mọi tài liệu trong hệ sinh thái đều được gán mã định danh duy nhất (Document ID) với tiền tố chuẩn:

| Tiền tố | Loại tài liệu (Type) | Mục đích sử dụng |
| :--- | :--- | :--- |
| `INDEX-*` | `index` | Bản đồ chỉ mục tài liệu toàn cục |
| `DES-*` | `design` | Đặc tả thiết kế kỹ thuật, kiến trúc phân tầng, sơ đồ mạng |
| `GUIDE-*` | `guide` | Hướng dẫn vận hành, quản trị bộ skills, quy trình kỹ thuật |
| `REF-*` | `reference` | Tài liệu tham chiếu, README, ma trận cổng & môi trường |
| `RULE-*` | `rule` | Quy tắc ứng xử và bối cảnh dự án dành cho AI Agents |
| `SKILL-*` | `skill` | Kỹ năng chuyên biệt cho AI giải quyết từng bài toán |
| `ADR-*` | `adr` | Bản ghi quyết định kiến trúc (Architecture Decision Record) |
| `REQ-*` | `requirement` | Đặc tả yêu cầu phần mềm (SRS, Use Cases) |

---

## 2. Tài liệu Kiến trúc & Thiết kế Hạ tầng Nội bộ {#internal-docs}

Danh mục các tài liệu kỹ thuật cốt lõi được lưu trữ trực tiếp trong repository này:

| Document ID | Tiêu đề Tài liệu | Loại | Trạng thái | Phiên bản | Đường dẫn | Quan hệ (Relates To) | Tóm tắt nội dung |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`INDEX-001`** | Bản đồ Chỉ mục Tài liệu lms-infrastructure | `index` | `approved` | `1.0` | [`INDEX.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/INDEX.md) | N/A | Điểm truy cập trung tâm tra cứu toàn bộ tài liệu, rules và skills trong repo. |
| **`DES-003`** | Thiết kế Kỹ thuật & Lộ trình Triển khai Hạ tầng Docker Compose 3-Tier | `design` | `draft` | `0.1` | [`DES-003_Infrastructure_Deployment.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/DES-003_Infrastructure_Deployment.md) | `DES-001`, `ADR-001`, `ADR-006`, `ADR-008`, `ADR-009` | Đặc tả kiến trúc mạng 3 tầng Zero-Trust, 6 Logical DBs, cấu hình Redis/RabbitMQ/MinIO và roadmap 9 bước. |
| **`REF-001`** | Tổng quan Triển khai & Vận hành Hạ tầng LMS | `reference` | `approved` | `1.0` | [`README.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/README.md) | `DES-003` | Hướng dẫn khởi chạy nhanh bằng 1 lệnh `docker compose up -d`, ma trận cổng, DNS và kiểm thử smoke tests. |

---

## 3. Tài liệu Hướng dẫn & Quy chuẩn Vận hành {#guide-docs}

| Document ID | Tiêu đề Tài liệu | Loại | Trạng thái | Phiên bản | Đường dẫn | Quan hệ | Tóm tắt nội dung |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`GUIDE-001`** | Hướng dẫn Sử dụng & Quản trị Bộ Skills trong lms-infrastructure | `guide` | `approved` | `1.0` | [`skills_guide.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/skills_guide.md) | `DES-003`, `REF-001` | Đánh giá và chuẩn hóa 10 skills: xác định kỹ năng cốt lõi (Flyway, RabbitMQ, 4 trụ cột Karpathy), loại bỏ trùng lặp và ngoại vi. |

---

## 4. Danh mục Quy tắc AI Agents (`.agents/rules`) {#rules-catalog}

Các quy tắc bắt buộc AI Agents phải đọc và tuân thủ tuyệt đối trong mọi phiên làm việc:

| Document ID | Tiêu đề Quy tắc | Trạng thái | Phiên bản | Đường dẫn | Mục đích & Trách nhiệm |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`RULE-001`** | Documentation Management Rule | `active` | `1.0` | [`.agents/rules/documentation-management.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/rules/documentation-management.md) | Quy định cách thức tạo, sửa, gán ID, đánh dấu anchor và đồng bộ hóa index tài liệu. |
| **`RULE-002`** | Ngữ cảnh Nền tảng Đồ án LMS Microservices | `active` | `1.0` | [`.agents/rules/lms-project-context.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/rules/lms-project-context.md) | Định vị ranh giới 6 Microservices, stack công nghệ chuẩn (Java 21, Spring Boot 4, Loom) và bất biến nghiệp vụ. |

---

## 5. Danh mục Kỹ năng AI Agents (`.agents/skills`) {#skills-catalog}

Bảng trạng thái và phạm vi sử dụng của 10 kỹ năng kỹ thuật cấu hình trong repo:

| Document ID | Mã định danh Skill | Phân loại | Trạng thái trong Repo | Đường dẫn | Đánh giá vai trò trong `lms-infrastructure` |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`SKILL-001`** | `flyway-database-engineer` | Dữ liệu RDBMS & Cache | **`active` (Cốt lõi)** | [`.agents/skills/flyway-database-engineer/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/flyway-database-engineer/SKILL.md) | **Cần thiết**: Thiết kế 6 Logical DBs, script `init-multi-dbs.sh`, volume Postgres, cấu hình bộ nhớ Redis 7. |
| **`SKILL-002`** | `rabbitmq-event-driven` | Message Broker | **`active` (Cốt lõi)** | [`.agents/skills/rabbitmq-event-driven/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/rabbitmq-event-driven/SKILL.md) | **Cần thiết**: Thiết lập Topology RabbitMQ, Topic exchange `lms.events`, hàng đợi chính và Dead Letter Queue (DLQ). |
| **`SKILL-003`** | `think-before-coding` | Phương pháp luận | **`active` (Cốt lõi)** | [`.agents/skills/think-before-coding/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/think-before-coding/SKILL.md) | **Cần thiết**: Làm rõ giả định, phân tích đánh đổi cổng, dung lượng RAM trước khi triển khai hạ tầng. |
| **`SKILL-004`** | `simplicity-first` | Phương pháp luận | **`active` (Cốt lõi)** | [`.agents/skills/simplicity-first/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/simplicity-first/SKILL.md) | **Cần thiết**: Giữ Docker Compose tinh gọn, dùng image Alpine, tránh công cụ giám sát phức tạp chưa cần thiết. |
| **`SKILL-005`** | `surgical-changes` | Phương pháp luận | **`active` (Cốt lõi)** | [`.agents/skills/surgical-changes/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/surgical-changes/SKILL.md) | **Cần thiết**: Chỉnh sửa chính xác `.env` và `docker-compose.yml`, không làm hỏng cấu trúc YAML và biến môi trường. |
| **`SKILL-006`** | `goal-driven-execution` | Phương pháp luận | **`active` (Cốt lõi)** | [`.agents/skills/goal-driven-execution/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/goal-driven-execution/SKILL.md) | **Cần thiết**: Đo kiểm sức khỏe container (Smoke test), kiểm tra kết nối giữa các phân vùng mạng Docker. |
| **`SKILL-007`** | `karpathy-guidelines` | Bản gộp 4 trụ cột | **`deprecated` (Trùng lặp)** | [`.agents/skills/karpathy-guidelines/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/karpathy-guidelines/SKILL.md) | **Trùng lặp**: Đã được tách thành 4 skills con (SKILL-003 đến 006). Khuyến nghị gỡ bỏ để tối ưu prompt. |
| **`SKILL-008`** | `lms-domain-invariants` | Nghiệp vụ chuyên sâu | **`review` (Tham khảo)** | [`.agents/skills/lms-domain-invariants/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/lms-domain-invariants/SKILL.md) | **Tham khảo**: Cung cấp ngữ cảnh về TTL Redis cho Single Active Stream và tên DB, logic chạy trên microservices. |
| **`SKILL-009`** | `spring-microservices-architect`| Backend Framework | **`archived` (Ngoại vi)** | [`.agents/skills/spring-microservices-architect/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/spring-microservices-architect/SKILL.md) | **Ngoại vi**: Dành cho các repo code Java Spring Boot 4 / Loom, không dùng trực tiếp trong repo hạ tầng Docker. |
| **`SKILL-010`** | `lms-ui-semantic-engineer` | Giao diện Frontend | **`archived` (Ngoại vi)** | [`.agents/skills/lms-ui-semantic-engineer/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/lms-ui-semantic-engineer/SKILL.md) | **Ngoại vi**: Dành cho repo Web Client / Mobile UI (React, Tailwind, React Native), không có mã UI trong repo này. |

---

## 6. Tài liệu Tham chiếu Kiến trúc Bên ngoài (External Architecture Refs) {#external-refs}

Các tài liệu thuộc đồ án tổng thể được `DES-003` và `README.md` trích dẫn:

| Document ID | Tiêu đề Tài liệu | Thuộc Repository / Vị trí | Tóm tắt Nội dung Tham chiếu |
| :--- | :--- | :--- | :--- |
| **`DES-001`** | Thiết kế Kiến trúc Hệ thống LMS (C4 Context & Container) | Đồ án Kiến trúc LMS | Phân chia ranh giới 6 Microservices, API Gateway và ma trận giao tiếp đồng bộ/bất đồng bộ. |
| **`DES-002`** | Stitch Semantic Design System (Architectural Studio Light) | Đồ án Thiết kế UI/UX | Chuẩn thiết kế giao diện Web & Mobile, bảng mã màu slate/emerald và typography. |
| **`ADR-001`** | Lựa chọn Kiến trúc Microservices Database-per-service | `design/adr/ADR-001.md` | Quyết định cô lập dữ liệu hoàn toàn giữa các microservices, cấm cross-database query. |
| **`ADR-006`** | Cơ chế Ngăn chặn Phát trùng lặp Video (Single Active Stream) | `design/adr/ADR-006.md` | Sử dụng Redis Mutex Lock với key `stream:mutex:<userId>` để giới hạn 1 phiên xem video đồng thời. |
| **`ADR-008`** | Phân vùng Mạng Ba Tầng Zero-Trust Docker Compose | `design/adr/ADR-008.md` | Thiết lập 3 mạng Docker (`lms-edge-net`, `lms-app-net`, `lms-data-net`), cấm bind port Postgres ra ngoài host. |
| **`ADR-009`** | Chuẩn hóa Tên miền & Phân giải Tên miền Nội bộ | `design/adr/ADR-009.md` | Quy tắc phân giải DNS nội bộ giữa các container và chuyển tiếp cổng cho môi trường Local Dev. |
| **`SPEC-001`** | Tổng quan Dự án & Phạm vi Hệ thống LMS | `requirements/01_Overview.md` | Bối cảnh môn học, mục tiêu chịu tải cao và phạm vi nghiệp vụ đào tạo trực tuyến. |
| **`REQ-001`** | Đặc tả Yêu cầu Phần mềm (SRS) & Ma trận Use Cases | `requirements/02_SRS.md` | 39 Use Cases chi tiết cho Học viên, Giảng viên và Quản trị viên. |

---

## 7. Quy trình Đồng bộ & Cập nhật Chỉ mục (Index Maintenance) {#index-maintenance}

Khi có bất kỳ thay đổi nào về cấu trúc tài liệu trong dự án, phải thực hiện cập nhật `INDEX.md` theo quy tắc:

1. **Khi thêm mới tài liệu:**
   * Gán `id` duy nhất và hợp lệ theo bảng quy ước tại Mục 1.
   * Đặt file vào đúng vị trí và điền đầy đủ metadata vào bảng tương ứng trong file này.
2. **Khi sửa đổi tài liệu:**
   * Cập nhật trường `last_updated` và tăng `version` nếu có thay đổi cấu trúc lớn.
   * Nếu tài liệu bị hủy bỏ, đổi trạng thái sang `archived` hoặc `deprecated`, không xóa dòng lịch sử khỏi index.
3. **Kiểm tra tính toàn vẹn liên kết (Reference Integrity):**
   * Định kỳ kiểm tra tất cả các đường dẫn file và anchor (`#anchor-name`) đảm bảo không bị đứt gãy.
