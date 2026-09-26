---
id: GUIDE-001
type: guide
title: Hướng dẫn Sử dụng & Quản trị Bộ Skills trong lms-infrastructure
status: approved
version: 1.0
last_updated: 2026-09-26
relates_to: [DES-003, REF-001]
---

# HƯỚNG DẪN SỬ DỤNG & QUẢN TRỊ BỘ SKILLS (LMS INFRASTRUCTURE)

> Tài liệu chuẩn hóa vai trò, phạm vi áp dụng, cách thức kích hoạt và quy tắc tinh gọn bộ kỹ năng (Skills) của tác nhân AI trong repository **`lms-infrastructure`**.

---

## Mục lục (Table of Contents) {#table-of-contents}

* 1. [Tổng quan Bộ Skills](#overview)
* 2. [Ma trận Phân loại & Đánh giá Tính cần thiết](#skill-matrix)
* 3. [Chi tiết Nhóm Kỹ năng Cốt lõi (Bắt buộc giữ lại)](#core-skills)
  * 3.1. [Kỹ thuật Hạ tầng & Dữ liệu](#infra-data-skills)
  * 3.2. [Bộ 4 Trụ cột Kỹ thuật Karpathy (Mindset & Workflow)](#karpathy-pillars)
* 4. [Chi tiết Nhóm Kỹ năng Ngoại vi & Khuyến nghị Điều chuyển](#out-of-scope-skills)
  * 4.1. [Kỹ năng Giao diện (lms-ui-semantic-engineer)](#ui-skill)
  * 4.2. [Kỹ năng Ứng dụng Backend (spring-microservices-architect)](#spring-skill)
  * 4.3. [Kỹ năng Nghiệp vụ Chuyên sâu (lms-domain-invariants)](#domain-skill)
* 5. [Xử lý Trùng lặp Nội dung (Redundancy Resolution)](#redundancy-resolution)
* 6. [Kịch bản Phối hợp Kỹ năng Thực tế (Workflow Scenarios)](#workflow-scenarios)
* 7. [Quy chuẩn Mở rộng & Bảo trì Skill Mới](#maintenance-guide)

---

## 1. Tổng quan Bộ Skills {#overview}

Repository **`lms-infrastructure`** chịu trách nhiệm điều phối toàn bộ hạ tầng dịch vụ phụ trợ (Middleware, Databases, Message Broker, S3 Storage) thông qua Docker Compose 3 tầng Zero-Trust, phục vụ 6 Microservices nghiệp vụ theo [DES-003](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/DES-003_Infrastructure_Deployment.md).

Thư mục [`.agents/skills/`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills) chứa các bộ chỉ dẫn chuyên biệt giúp AI hoạt động đúng vai trò, không tự ý suy đoán, tối ưu tài nguyên và đảm bảo tính nhất quán của hệ thống.

---

## 2. Ma trận Phân loại & Đánh giá Tính cần thiết {#skill-matrix}

Dưới đây là bảng đánh giá toàn diện 10 skills hiện có trong thư mục `.agents/skills/`:

| Tên Skill | Phân loại | Mức độ Cần thiết cho Repo Hạ tầng | Hành động Khuyến nghị |
| :--- | :--- | :--- | :--- |
| **`flyway-database-engineer`** | Kỹ thuật dữ liệu | **Cốt lõi (Critical)** | **Giữ lại & Kích hoạt thường trực** khi viết script SQL, cấu hình Postgres, Redis. |
| **`rabbitmq-event-driven`** | Hạ tầng thông điệp | **Cốt lõi (Critical)** | **Giữ lại & Kích hoạt thường trực** khi thiết lập Topology RabbitMQ, Exchange, DLQ. |
| **`think-before-coding`** | Phương pháp luận | **Cốt lõi (Pillar 1)** | **Giữ lại**: Bắt buộc phân tích đánh đổi (port, RAM, volume) trước khi cấu hình. |
| **`simplicity-first`** | Phương pháp luận | **Cốt lõi (Pillar 2)** | **Giữ lại**: Giữ Docker Compose tinh gọn, tránh cấu hình thừa thãi ngoài phạm vi. |
| **`surgical-changes`** | Phương pháp luận | **Cốt lõi (Pillar 3)** | **Giữ lại**: Chỉnh sửa chính xác `.env`, YAML, bash script; không làm hỏng format. |
| **`goal-driven-execution`** | Phương pháp luận | **Cốt lõi (Pillar 4)** | **Giữ lại**: Xây dựng kịch bản kiểm thử đo kiểm sức khỏe container (Smoke test). |
| **`karpathy-guidelines`** | Bản gộp 4 trụ cột | **Trùng lặp (Redundant)** | **Xóa hoặc Lưu trữ**: Nội dung đã được chia thành 4 kỹ năng con độc lập ở trên. |
| **`lms-domain-invariants`** | Nghiệp vụ ứng dụng | **Tham khảo (Low)** | **Giữ tham khảo**: Chỉ dùng khi tra cứu TTL Redis (Single Active Stream) hoặc tên DB. |
| **`spring-microservices-architect`**| Backend Framework | **Ngoại vi (Out-of-scope)** | **Chuyển sang repo dịch vụ**: Repo này không chứa mã nguồn Java / Spring Boot. |
| **`lms-ui-semantic-engineer`** | Giao diện Frontend | **Không cần thiết (Irrelevant)**| **Chuyển sang repo Web/Mobile**: Repo này hoàn toàn không có mã nguồn UI. |

---

## 3. Chi tiết Nhóm Kỹ năng Cốt lõi (Bắt buộc giữ lại) {#core-skills}

### 3.1. Kỹ thuật Hạ tầng & Dữ liệu {#infra-data-skills}

#### 1. `flyway-database-engineer`
* **Vị trí file:** [`.agents/skills/flyway-database-engineer/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/flyway-database-engineer/SKILL.md)
* **Phạm vi trong repo này:**
  * Thiết kế và kiểm tra kịch bản khởi tạo 6 Logical Databases (`auth_db`, `course_db`, `community_db`, `enrollment_db`, `assessment_db`, `notification_db`) qua script `scripts/init-multi-dbs.sh`.
  * Phân quyền bảo mật: Cấp toàn quyền cho từng dedicated user trên DB tương ứng, thu hồi quyền truy cập chéo.
  * Cấu hình phân bổ bộ nhớ cache Redis 7 (`maxmemory 200mb`, chính sách evict `allkeys-lru`).

#### 2. `rabbitmq-event-driven`
* **Vị trí file:** [`.agents/skills/rabbitmq-event-driven/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/rabbitmq-event-driven/SKILL.md)
* **Phạm vi trong repo này:**
  * Cấu hình container RabbitMQ 3.13 Management, thiết lập phân vùng tài nguyên (RAM watermark 300MB).
  * Định nghĩa file cấu hình topology tĩnh (`definitions.json` hoặc kịch bản init script): Tạo default exchange `lms.events` (Topic), các hàng đợi chính và Dead Letter Queue (DLQ).

---

### 3.2. Bộ 4 Trụ cột Kỹ thuật Karpathy (Mindset & Workflow) {#karpathy-pillars}

Bộ 4 kỹ năng này định hình phong cách làm việc của kỹ sư cấp cao (Senior Engineer), ngăn chặn AI tạo ra lỗi ngớ ngẩn:

#### 1. `think-before-coding`
* **Vị trí:** [`.agents/skills/think-before-coding/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/think-before-coding/SKILL.md)
* **Nguyên tắc:** Làm rõ mọi giả định kỹ thuật trước khi gõ code. Cụ thể với hạ tầng:
  * Phân tích rõ tại sao cổng PostgreSQL 5432 **tuyệt đối không mở ra Host** (tuân thủ Zero-Trust mạng 3 tầng).
  * Đánh giá chi phí RAM khi chạy đồng thời PostgreSQL, Redis, RabbitMQ, MinIO (ngân sách bắt buộc `< 1.5GB RAM`).

#### 2. `simplicity-first`
* **Vị trí:** [`.agents/skills/simplicity-first/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/simplicity-first/SKILL.md)
* **Nguyên tắc:** Lượng code tối thiểu để giải quyết bài toán.
  * Dùng trực tiếp image chuẩn trên Docker Hub (Alpine), không tự build Dockerfile phức tạp cho các dịch vụ middleware khi chưa cần thiết.
  * Không thêm các công cụ monitor nặng nề (như ELK stack, Prometheus/Grafana) khi dự án đang trong giai đoạn Local Development.

#### 3. `surgical-changes`
* **Vị trí:** [`.agents/skills/surgical-changes/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/surgical-changes/SKILL.md)
* **Nguyên tắc:** Can thiệp chính xác như phẫu thuật, không gây tác dụng phụ.
  * Khi sửa `docker-compose.yml` hoặc `.env`, chỉ cập nhật đúng key cần thiết, bảo toàn nguyên vẹn thụt lề (indentation) và comment hiện hữu.
  * Tự dọn dẹp các volume hoặc biến môi trường tạm thời do mình tạo ra.

#### 4. `goal-driven-execution`
* **Vị trí:** [`.agents/skills/goal-driven-execution/SKILL.md`](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/.agents/skills/goal-driven-execution/SKILL.md)
* **Nguyên tắc:** Chỉ công nhận nhiệm vụ hoàn thành khi có bằng chứng đo kiểm cụ thể.
  * Sau khi cấu hình container, phải chạy Smoke Test kiểm tra trạng thái `healthy`.
  * Dùng `docker compose exec` hoặc `curl` để chứng minh kết nối giữa các phân vùng mạng hoạt động đúng như thiết kế.

---

## 4. Chi tiết Nhóm Kỹ năng Ngoại vi & Khuyến nghị Điều chuyển {#out-of-scope-skills}

### 4.1. Kỹ năng Giao diện (`lms-ui-semantic-engineer`) {#ui-skill}
* **Lý do không cần:** Repo `lms-infrastructure` là tầng hạ tầng máy chủ và cơ sở dữ liệu. Toàn bộ logic giao diện Web (React/Tailwind) và Mobile (React Native) nằm ở các repo riêng biệt (`lms-web-client`, `lms-mobile-app`).
* **Hành động:** Chuyển skill này sang repository Frontend tương ứng; loại bỏ khỏi repo này để tránh làm loãng ngữ cảnh AI.

### 4.2. Kỹ năng Ứng dụng Backend (`spring-microservices-architect`) {#spring-skill}
* **Lý do không cần trực tiếp:** Repo này quản lý việc chạy các container trung gian (Docker Compose), không trực tiếp lập trình các lớp Java (`@RestController`, `@Service`, Spring Cloud OpenFeign, Virtual Threads).
* **Hành động:** Chuyển skill này sang các repository chứa source code Java của 6 microservices (`lms-auth-service`, `lms-course-service`, v.v.).

### 4.3. Kỹ năng Nghiệp vụ Chuyên sâu (`lms-domain-invariants`) {#domain-skill}
* **Lý do:** Các quy tắc nghiệp vụ như quy trình duyệt khóa học Shadow Draft, tính điểm Quiz, điều kiện cấp chứng chỉ PDF nằm ở tầng Application Service. Ở mức hạ tầng, kỹ sư chỉ cần nắm cấu trúc 6 DB và cơ chế khóa phân tán Redis cho Single Active Stream.
* **Hành động:** Giữ ở mức độ tài liệu tham khảo, không cần kích hoạt thường xuyên.

---

## 5. Xử lý Trùng lặp Nội dung (Redundancy Resolution) {#redundancy-resolution}

Trong thư mục hiện tại đang tồn tại sự trùng lặp giữa file tổng hợp và các file chi tiết:
* File `karpathy-guidelines/SKILL.md` đóng vai trò là "Master guideline" tóm tắt 4 trụ cột.
* Bốn thư mục con: `think-before-coding/`, `simplicity-first/`, `surgical-changes/`, `goal-driven-execution/` chứa nội dung triển khai chi tiết của 4 trụ cột đó.

```mermaid
flowchart TD
    K["karpathy-guidelines (Bản gộp Master)"] --> P1["think-before-coding (Pillar 1)"]
    K --> P2["simplicity-first (Pillar 2)"]
    K --> P3["surgical-changes (Pillar 3)"]
    K --> P4["goal-driven-execution (Pillar 4)"]
    
    style K fill:#fff1f2,stroke:#e11d48,color:#9f1239
    style P1 fill:#f0fdf4,stroke:#16a34a,color:#166534
    style P2 fill:#f0fdf4,stroke:#16a34a,color:#166534
    style P3 fill:#f0fdf4,stroke:#16a34a,color:#166534
    style P4 fill:#f0fdf4,stroke:#16a34a,color:#166534
```

### Phương án Chuẩn hóa Khuyến nghị:
1. **Áp dụng:** Giữ nguyên 4 thư mục con chuyên biệt vì chúng cho phép kích hoạt chính xác từng giai đoạn phát triển (ví dụ: giai đoạn lên kế hoạch gọi `think-before-coding`, giai đoạn nghiệm thu gọi `goal-driven-execution`).
2. **Loại bỏ:** Xóa hoặc lưu trữ thư mục `karpathy-guidelines` để tránh việc AI nạp 2 lần cùng một bộ chỉ dẫn vào bộ nhớ ngữ cảnh.

---

## 6. Kịch bản Phối hợp Kỹ năng Thực tế (Workflow Scenarios) {#workflow-scenarios}

### Kịch bản 1: Viết script `init-multi-dbs.sh` & Cấu hình PostgreSQL
1. Kích hoạt `think-before-coding`: Xác định rõ danh sách 6 database, 6 user, password và quyền sở hữu; đảm bảo script có tính lũy kế (idempotent - chạy lại không báo lỗi).
2. Kích hoạt `flyway-database-engineer`: Viết lệnh SQL chuẩn PostgreSQL 16 Alpine (`CREATE USER`, `CREATE DATABASE`, `GRANT ALL PRIVILEGES`).
3. Kích hoạt `simplicity-first`: Dùng cú pháp shell script `/bin/sh` tương thích với Alpine Linux, không dùng bash nặng.

### Kịch bản 2: Thiết lập RabbitMQ & Redis trong `docker-compose.yml`
1. Kích hoạt `rabbitmq-event-driven`: Thiết lập các biến môi trường cấu hình default user, pass, vhost và giới hạn RAM của RabbitMQ.
2. Kích hoạt `flyway-database-engineer`: Cấu hình Redis service với lệnh khởi chạy `redis-server --requirepass ${REDIS_PASSWORD} --maxmemory 200mb --maxmemory-policy allkeys-lru`.
3. Kích hoạt `surgical-changes`: Thêm đúng đoạn định nghĩa service vào `docker-compose.yml`, gắn đúng mạng `lms-app-net`.

### Kịch bản 3: Thực hiện Smoke Test Nghiệm thu Hệ thống
1. Kích hoạt `goal-driven-execution`: Thiết lập danh sách kiểm tra (Checklist):
   - PostgreSQL container đang chạy và 6 DB đã tồn tại.
   - Host máy tính **không thể** telnet vào cổng 5432 (xác thực Zero-Trust).
   - Redis phản hồi `PONG` khi xác thực mật khẩu.
   - RabbitMQ Management UI truy cập được tại `http://localhost:15672`.
   - MinIO Console truy cập được tại `http://localhost:9001`.
2. Chạy lệnh thực tế và thu thập log chứng minh kết quả đạt tiêu chuẩn nghiệm thu.

---

## 7. Quy chuẩn Mở rộng & Bảo trì Skill Mới {#maintenance-guide}

Khi cần bổ sung một kỹ năng mới vào dự án, phải tuân thủ nghiêm ngặt quy trình:
1. Tạo thư mục mới tại `.agents/skills/<ten-skill-kebab-case>/`.
2. Tạo file `SKILL.md` với YAML frontmatter đầy đủ (`name`, `description`, `license`).
3. Mô tả rõ ràng **Trigger Condition** (khi nào AI tự động kích hoạt skill).
4. Cập nhật danh mục kỹ năng vào [INDEX.md](file:///C:/Users/HOANG%20PHI/Desktop/lms-infrastructure/INDEX.md) để hệ thống ghi nhận.
