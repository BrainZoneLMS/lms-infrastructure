---
id: DES-003
type: design
title: Thiết kế Kỹ thuật & Lộ trình Triển khai Hạ tầng lms-infrastructure (Docker Compose 3-Tier & 6 Logical DBs)
status: draft
version: 0.1
last_updated: 2026-09-26
relates_to: [DES-001, ADR-008, ADR-001, ADR-006, ADR-009, DES-SRV-01, DES-SRV-02, DES-SRV-03, DES-SRV-04, DES-SRV-05, DES-SRV-06]
---

# THIẾT KẾ KỸ THUẬT & LỘ TRÌNH TRIỂN KHAI HẠ TẦNG LMS-INFRASTRUCTURE (DOCKER COMPOSE 3-TIER & 6 LOGICAL DBS)

---

## Mục lục (Table of Contents) {#table-of-contents}

* 1. [Tổng quan & Mục tiêu Thiết kế](#overview-objectives)
  * 1.1. [Bối cảnh Hệ thống LMS Microservices](#system-context)
  * 1.2. [Mục tiêu Kỹ thuật & Tiêu chí Chất lượng](#design-goals)
  * 1.3. [Các Quyết định Kiến trúc Tham chiếu](#referenced-adrs)
* 2. [Kiến trúc Hạ tầng Mạng Ba Tầng (Three-Tier Network)](#three-tier-network)
  * 2.1. [Sơ đồ Phân vùng Mạng Zero-Trust](#network-topology)
  * 2.2. [Đặc tả 3 Phân vùng Mạng Docker](#network-specifications)
* 3. [Thiết kế Tầng Dữ liệu: 6 Logical Databases](#database-tier-design)
  * 3.1. [Nguyên tắc Database-per-service & Tối ưu Tài nguyên](#database-per-service-resource)
  * 3.2. [Bảng Phân bổ 6 Cơ sở Dữ liệu Logic & RDBMS Users](#database-user-matrix)
  * 3.3. [Đặc tả Script Khởi tạo CSDL Tự động (init-multi-dbs.sh)](#init-script-spec)
  * 3.4. [Tích hợp Tự động hóa Lược đồ với Flyway Migration](#flyway-migration-integration)
  * 3.5. [Quản trị Lưu trữ Bền vững (Persistent Named Volumes)](#persistent-volumes)
* 4. [Thiết kế Hạ tầng Trung chuyển & Dịch vụ Dùng chung (Shared Middleware)](#shared-middleware)
  * 4.1. [Bộ nhớ đệm & Phân tán Khóa (Redis 7)](#redis-design)
  * 4.2. [Hàng đợi Thông điệp & Domain Event Bus (RabbitMQ 3.13)](#rabbitmq-design)
  * 4.3. [Lưu trữ Đối tượng & Tránh Lỗi Split-Brain (MinIO S3)](#minio-design)
* 5. [Ma trận Phân bổ Cổng, Định danh Docker DNS & Cấu hình Biến Môi trường](#ports-dns-env)
  * 5.1. [Bảng Ma trận Cổng & Quyền Hạn Truy Cập (Port Matrix)](#port-matrix)
  * 5.2. [Nguyên tắc Phân giải Tên miền Nội bộ (Docker DNS vs localhost)](#docker-dns-rules)
  * 5.3. [Chuẩn hóa Biến Môi trường (.env.example per 12-Factor App)](#env-configuration)
* 6. [Lộ trình Triển khai Chi tiết 9 Bước (Step-by-Step Implementation Roadmap)](#implementation-roadmap)
  * 6.1. [Bước 1: Khởi tạo Repository lms-infrastructure & Thư viện lms-common](#step-1)
  * 6.2. [Bước 2: Chuẩn hóa Biến Môi trường & Ma trận Cổng](#step-2)
  * 6.3. [Bước 3: Viết Script Tự Động Khởi Tạo 6 Logical DBs](#step-3)
  * 6.4. [Bước 4: Thiết lập docker-compose.yml với Mạng 3 Tầng](#step-4)
  * 6.5. [Bước 5: Cấu hình Thứ tự Khởi động & Healthchecks](#step-5)
  * 6.6. [Bước 6: Khởi tạo 6 Repositories Dịch vụ & Cấu hình Flyway](#step-6)
  * 6.7. [Bước 7: Thiết lập An ninh Zero-Trust & Chặn Truy cập Bất hợp thức](#step-7)
  * 6.8. [Bước 8: Kiểm thử Khởi động & Đo kiểm Kết nối Toàn diện (Smoke Test)](#step-8)
  * 6.9. [Bước 9: Soạn thảo Tài liệu Triển khai cho Thành viên (Onboarding Guide)](#step-9)
* 7. [Khả năng Tiến hóa Kiến trúc: Từ Local Dev đến Production Domain](#evolution-to-production)
  * 7.1. [Môi trường Local Debug (docker-compose.override.yml)](#local-debug-override)
  * 7.2. [Lộ trình Triển khai Production khi Mua Domain Thật](#production-domain-setup)
  * 7.3. [Khẳng định Tính Chuẩn mực Hệ thống Phân tán & Bảo vệ Đồ án](#distributed-justification)
* 8. [Tiêu chí Nghiệm thu (DoD) & Quản trị Rủi ro Kỹ thuật](#acceptance-and-risks)
  * 8.1. [Tiêu chí Hoàn thành (Definition of Done)](#definition-of-done)
  * 8.2. [Bảng Quản trị Rủi ro & Biện pháp Phòng ngừa](#risk-matrix)

---

## 1. Tổng quan & Mục tiêu Thiết kế {#overview-objectives}

### 1.1. Bối cảnh Hệ thống LMS Microservices {#system-context}
Dự án LMS được xây dựng theo kiến trúc Microservices phân rã theo 6 Bounded Contexts nghiệp vụ độc lập, phục vụ các nhóm người dùng Học viên (Student), Giảng viên (Instructor), Quản trị viên (Admin) và Khách vãng lai (Guest):
1. **Auth & Identity Service (`auth-service`):** Quản lý định danh, xác thực JWT, RBAC, kiểm toán audit logs.
2. **Course & Content Service (`course-service`):** Quản lý danh mục, đề cương phân cấp, luồng kiểm duyệt xuất bản và Shadow Draft (`BR-COURSE-04`).
3. **Community & Engagement Service (`community-service`):** Đánh giá nhận xét khóa học, hỏi đáp Q&A bài giảng lồng nhau.
4. **Enrollment & Progress Service (`enrollment-service`):** Ghi danh 1-click, theo dõi tiến độ, chặn phát đồng thời Single Active Stream ([ADR-006](design/adr/ADR-006.md)) và cấp chứng chỉ PDF bất biến.
5. **Assessment Service (`assessment-service`):** Ngân hàng câu hỏi, động cơ tạo đề thi Quiz trắc nghiệm chống gian lận, tự động chấm điểm tức thì.
6. **Notification Service (`notification-service`):** Trung tâm thông báo In-app, tiêu thụ bất đồng bộ 15 domain events qua RabbitMQ và gửi email giao dịch qua SMTP.

Toàn bộ hệ thống được bảo vệ phía trước bởi **API Gateway** (Spring Cloud Gateway) và giao diện người dùng **Web Client** (Nginx SPA).

### 1.2. Mục tiêu Kỹ thuật & Tiêu chí Chất lượng {#design-goals}
Tài liệu này đặc tả thiết kế kiến trúc hạ tầng và các bước triển khai gói tài nguyên **`lms-infrastructure`** thông qua **Docker Compose**, nhằm đạt được các mục tiêu sau:
* **Khởi tạo 1 lệnh duy nhất (`docker compose up -d`):** Toàn bộ hạ tầng phụ trợ (CSDL, Cache, Broker, S3 Storage) được khởi động và tự phục hồi theo đúng thứ tự phụ thuộc mà không gây lỗi crash-loop.
* **Độc lập ranh giới dữ liệu (Database-per-service):** Mỗi service sở hữu một CSDL logic riêng biệt kèm cặp User/Password riêng, triệt tiêu nguy cơ truy cập dữ liệu chéo.
* **Bảo mật mạng Zero-Trust (Three-Tier Network):** Phân vùng mạng 3 tầng ngăn chặn kẻ tấn công bên ngoài Internet quét cổng hoặc tấn công trực tiếp vào cơ sở dữ liệu.
* **Tối ưu hóa phần cứng môi trường phát triển (Dev Environment Budget):** Toàn bộ hạ tầng vận hành ổn định trên máy tính cá nhân có 8GB–16GB RAM với tổng mức chiếm dụng tài nguyên dự toán không vượt quá **~1.5GB RAM cho tầng hạ tầng**.
* **Khả năng tiến hóa mượt mà (Production Readiness):** Cấu hình phân tách độc lập qua biến môi trường theo chuẩn The Twelve-Factor App, giúp việc chuyển đổi từ môi trường máy dev lên Cloud Server có Domain thật chỉ cần thay đổi tệp cấu hình `.env` mà không phải sửa một dòng mã nguồn nào.

### 1.3. Các Quyết định Kiến trúc Tham chiếu {#referenced-adrs}
* **[DES-001 §5](design/DES-001.md#deployment-diagram):** Sơ đồ triển khai hệ thống LMS trên Single-Host Docker Compose.
* **[ADR-008](design/adr/ADR-008.md):** Phân vùng mạng 3 tầng (`lms-edge-net`, `lms-app-net`, `lms-data-net`) và cấm tuyệt đối mở cổng CSDL ra Host.
* **[ADR-001](design/adr/ADR-001.md):** Chuẩn hóa Message Broker RabbitMQ, cấu trúc Envelope và Dead-Letter Queue.
* **[ADR-006](design/adr/ADR-006.md):** Ứng dụng Redis cho phân tán khóa Single Active Stream và Token Blacklist.
* **[ADR-009](design/adr/ADR-009.md):** Chuẩn hóa phản hồi lỗi theo đặc tả RFC 7807 Problem Details.

---

## 2. Kiến trúc Hạ tầng Mạng Ba Tầng (Three-Tier Network) {#three-tier-network}

### 2.1. Sơ đồ Phân vùng Mạng Zero-Trust {#network-topology}

```mermaid
flowchart TD
    classDef client fill:#08427b,stroke:#052e56,color:#fff;
    classDef edge fill:#2d3748,stroke:#1a202c,color:#fff;
    classDef app fill:#1168bd,stroke:#0b4884,color:#fff;
    classDef data fill:#2b6cb0,stroke:#1a4971,color:#fff;
    classDef infra fill:#4a5568,stroke:#2d3748,color:#fff;

    Client["Internet / Browser / Mobile App"]:::client

    subgraph Tier1["1. Tầng Mạng Biên: lms-edge-net (Public Ingress)"]
        direction TB
        Nginx["web-client<br/>(Nginx Alpine - Port :80)"]:::edge
        Gateway["api-gateway<br/>(Spring Cloud Gateway - Port :8080)"]:::edge
        MinIO_Edge["minio<br/>(S3 API :9000 | Console :9001)"]:::edge
    end

    subgraph Tier2["2. Tầng Mạng Ứng Dụng: lms-app-net (Internal App & Middleware)"]
        direction TB
        SrvAuth["auth-service (:8081)"]:::app
        SrvCourse["course-service (:8082)"]:::app
        SrvEnroll["enrollment-service (:8083)"]:::app
        SrvAssess["assessment-service (:8084)"]:::app
        SrvComm["community-service (:8085)"]:::app
        SrvNotif["notification-service (:8086)"]:::app

        Redis["redis<br/>(Redis 7 - Port :6379)"]:::infra
        RabbitMQ["rabbitmq<br/>(RabbitMQ 3.13 - Port :5672 | UI :15672)"]:::infra
        MinIO_App["minio (S3 SDK internal :9000)"]:::infra
    end

    subgraph Tier3["3. Tầng Mạng Dữ Liệu Cô Lập: lms-data-net [internal: true]"]
        direction TB
        Postgres["postgres_shared<br/>(PostgreSQL 16 - Port :5432 Internal)<br/><b>[TUYỆT ĐỐI CẤM MỞ CỔNG RA HOST]</b>"]:::data
    end

    %% Luồng giao tiếp
    Client -->|Port 80/tcp| Nginx
    Client -->|Port 8080/tcp| Gateway
    Client -->|Port 9000/9001| MinIO_Edge
    Nginx -.->|Proxy /api/*| Gateway

    Gateway -->|HTTP REST Internal| SrvAuth
    Gateway -->|HTTP REST Internal| SrvCourse
    Gateway -->|HTTP REST Internal| SrvEnroll
    Gateway -->|HTTP REST Internal| SrvAssess
    Gateway -->|HTTP REST Internal| SrvComm
    Gateway -->|HTTP REST Internal| SrvNotif
    Gateway -.->|Check Blacklist <1ms| Redis

    SrvCourse -->|S3 Upload Internal| MinIO_App
    SrvEnroll -->|Mutex Stream Lock| Redis
    SrvAuth & SrvCourse & SrvEnroll & SrvAssess & SrvComm -.->|Publish Events :5672| RabbitMQ
    RabbitMQ -.->|Consume Events :5672| SrvNotif

    SrvAuth & SrvCourse & SrvEnroll & SrvAssess & SrvComm & SrvNotif ===>|JDBC :5432 Chỉ trong DataNet| Postgres
```

### 2.2. Đặc tả 3 Phân vùng Mạng Docker {#network-specifications}

1. **`lms-edge-net` (Public Ingress Tier):**
   * **Cơ chế:** Docker bridge network thông thường, cho phép ánh xạ cổng (port binding) ra máy Host.
   * **Thành viên:** `web-client`, `api-gateway`, `minio`.
   * **Mục đích:** Là cửa ngõ duy nhất tiếp nhận kết nối từ thế giới bên ngoài. Nginx đóng vai trò Single Ingress cho trình duyệt Web, trả về SPA tĩnh và reverse proxy các request có tiền tố `/api/v1/*` vào `api-gateway`. Nhờ đó loại bỏ hoàn toàn các vấn đề phức tạp về CORS Preflight requests.
2. **`lms-app-net` (Application & Middleware Tier):**
   * **Cơ chế:** Docker bridge network nội bộ, các thành phần định tuyến dịch vụ bằng Docker DNS thông qua tên container (`container_name`).
   * **Thành viên:** `api-gateway`, 6 microservices, `redis`, `rabbitmq`, `minio`.
   * **Mục đích:** Phục vụ truyền thông liên dịch vụ. Cho phép Gateway chuyển tiếp request xuống 6 microservices; hỗ trợ gọi đồng bộ OpenFeign giữa các service theo đồ thị DAG; cho phép các service kết nối Redis để quản lý distributed lock và publish/subscribe message qua RabbitMQ.
3. **`lms-data-net` (Isolated Dedicated Database Tier):**
   * **Cơ chế an ninh tối cao:** Khai báo cờ **`internal: true`**. Thuộc tính này chỉ thị cho Docker Daemon ngắt hoàn toàn Default Gateway ra Internet của card mạng ảo này.
   * **Thành viên tham gia:** Duy nhất container `postgres_shared` và 6 microservices (với tư cách là JDBC clients).
   * **Nguyên tắc bất khả xâm phạm:** Tuyệt đối **không mở cổng `5432:5432` ra máy Host**. API Gateway và MinIO hoàn toàn không được gắn card mạng này. Kẻ tấn công dù có kiểm soát được Web Ingress hay Gateway cũng không thể định tuyến gói tin chạm tới tầng CSDL.

---

## 3. Thiết kế Tầng Dữ liệu: 6 Logical Databases {#database-tier-design}

### 3.1. Nguyên tắc Database-per-service & Tối ưu Tài nguyên {#database-per-service-resource}
Theo lý thuyết thuần túy của Microservices, mỗi dịch vụ cần chạy 1 container PostgreSQL riêng biệt. Tuy nhiên, việc vận hành 6 container PostgreSQL độc lập sẽ làm tiêu tốn từ **600MB đến 1.2GB RAM** chỉ riêng cho tầng CSDL, dễ gây hiện tượng nghẽn I/O và treo máy dev cá nhân.

Nhằm cân bằng giữa **sự cô lập nghiệp vụ tuyệt đối** và **khả năng vận hành thực tế**, hệ thống áp dụng giải pháp **Shared Engine — Dedicated Logical Databases** ([DES-001 §5.3](design/DES-001.md#deploy-volumes)):
* Chạy duy nhất **1 container PostgreSQL 16** (`postgres_shared`).
* Khởi tạo **6 cơ sở dữ liệu logic hoàn toàn tách biệt** (`auth_db`, `course_db`, `community_db`, `enrollment_db`, `assessment_db`, `notification_db`).
* Tạo **6 người dùng RDBMS riêng biệt** với mật khẩu độc lập, mỗi user chỉ có quyền thao tác trên CSDL của chính mình.
* *Đảm bảo tính bất biến kiến trúc:* Tầng ứng dụng (Spring Boot) không nhận biết được sự chia sẻ tài nguyên phần cứng này; chuỗi kết nối JDBC, URL và thông tin đăng nhập của từng service hoàn toàn độc lập, sẵn sàng tách thành 6 máy chủ vật lý riêng biệt khi lên Production mà không cần sửa code.

### 3.2. Bảng Phân bổ 6 Cơ sở Dữ liệu Logic & RDBMS Users {#database-user-matrix}

| STT | Logical Database | Service Sở Hữu | RDBMS User | Phạm Vi Dữ Liệu & Thực Thể Quản Trị |
| :-: | :--- | :--- | :--- | :--- |
| **1** | **`auth_db`** | Auth & Identity | `auth_user` | `users`, `roles`, `permissions`, `refresh_tokens`, `password_resets`, `audit_logs`. |
| **2** | **`course_db`** | Course & Content | `course_user` | `categories`, `courses`, `chapters`, `lessons`, `attachments`, `course_drafts` (Shadow Draft), `course_faqs`, `outbox_events`, `consumed_events`. |
| **3** | **`community_db`** | Community & Engagement | `comm_user` | `reviews`, `qa_threads`, `qa_answers`, `announcements`, `outbox_events`, `consumed_events`. |
| **4** | **`enrollment_db`** | Enrollment & Progress | `enroll_user` | `enrollments`, `lesson_progress`, `course_progress`, `certificates`, `outbox_events`, `consumed_events`. |
| **5** | **`assessment_db`** | Assessment | `assess_user` | `questions`, `question_options`, `quizzes`, `quiz_questions`, `quiz_attempts`, `quiz_submissions`, `outbox_events`, `consumed_events`. |
| **6** | **`notification_db`** | Notification | `notif_user` | `notifications`, `email_logs`, `notification_templates`, `consumed_events`. |

### 3.3. Đặc tả Script Khởi tạo CSDL Tự động (`init-multi-dbs.sh`) {#init-script-spec}
Container PostgreSQL hỗ trợ cơ chế thực thi tự động các tệp script đặt tại thư mục `/docker-entrypoint-initdb.d/` trong lần đầu tiên khởi tạo cụm dữ liệu.

Script `init-multi-dbs.sh` cần đảm bảo các nguyên tắc kỹ thuật sau:
1. **Tính Idempotent (Bất biến lặp):** Kiểm tra sự tồn tại của Role và Database trước khi thực hiện `CREATE USER` và `CREATE DATABASE` để tránh lỗi khi tái khởi động.
2. **Nguyên tắc Quyền hạn tối thiểu (Least Privilege):** 
   * Cấp quyền toàn phần (`ALL PRIVILEGES`) cho User tương ứng trên Database của họ.
   * Thu hồi quyền truy cập của User trên schema `public` của các CSDL khác.
3. **Kích hoạt Extension Cần thiết:** Tự động cài đặt extension `uuid-ossp` hoặc `pgcrypto` trên cả 6 CSDL để hỗ trợ sinh khóa chính UUID ngẫu nhiên cho các bảng nghiệp vụ.
4. **Chuẩn hóa Ký tự Xuống dòng:** File bắt buộc phải được lưu ở định dạng **UNIX LF**, ngăn ngừa lỗi ngắt dòng `\r\n` (CRLF) phổ biến trên hệ điều hành Windows gây lỗi crash container.

### 3.4. Tích hợp Tự động hóa Lược đồ với Flyway Migration {#flyway-migration-integration}
* Quản lý cấu trúc bảng biểu hoàn toàn bằng mã nguồn (Database as Code) thông qua **Flyway Migration**.
* Mỗi microservice tự quản lý các tệp migration của mình tại thư mục `src/main/resources/db/migration/`:
  * `V1__init_schema.sql`: Khởi tạo bảng biểu, khóa chính, khóa ngoại nội bộ, chỉ mục partial index.
  * `V2__seed_initial_data.sql`: Dữ liệu mồi cơ bản (ví dụ danh mục hệ thống, vai trò Admin/Instructor/Student).
* Khi container microservice khởi động, Flyway tự động kết nối vào Logical Database tương ứng qua JDBC, kiểm tra bảng `flyway_schema_history` và áp dụng các bản vá chưa được thực thi.

### 3.5. Quản trị Lưu trữ Bền vững (Persistent Named Volumes) {#persistent-volumes}
Để đảm bảo dữ liệu không bị xóa khi các container bị tắt hoặc recreate (`docker compose down`), hệ thống sử dụng các Named Volumes có quản lý:
* **`pg_shared_data`:** Mount vào `/var/lib/postgresql/data` (Lưu trữ toàn bộ dữ liệu của cả 6 Logical DBs).
* **`redis_data`:** Mount vào `/data` (Lưu file snapshot RDB và log AOF).
* **`rabbitmq_data`:** Mount vào `/var/lib/rabbitmq` (Lưu trạng thái Queue và Message bền vững).
* **`minio_storage`:** Mount vào `/data` (Lưu trữ các tệp Video VOD MP4 và tài liệu PDF).

---

## 4. Thiết kế Hạ tầng Trung chuyển & Dịch vụ Dùng chung (Shared Middleware) {#shared-middleware}

### 4.1. Bộ nhớ đệm & Phân tán Khóa (Redis 7) {#redis-design}
* **Vai trò trong hệ thống:**
  1. **Token Blacklist:** Lưu trữ các Access Token đã bị thu hồi khi người dùng Logout hoặc đổi mật khẩu; Gateway tra cứu với độ trễ `< 1ms` trước khi cho phép chuyển tiếp request.
  2. **Single Active Stream Mutex ([ADR-006](design/adr/ADR-006.md)):** Khóa phân tán với key `stream:session:{studentId}`, đảm bảo mỗi học viên chỉ được xem video trên 1 thiết bị tại một thời điểm, kết hợp cơ chế heartbeat 10 giây.
  3. **Rate Limiting:** Bảo vệ API Login và Register khỏi tấn công Brute-Force.
* **Cấu hình tối ưu tài nguyên:**
  * Giới hạn RAM: `maxmemory 256mb`.
  * Chính sách thu hồi bộ nhớ: `maxmemory-policy allkeys-lru` (Ưu tiên giải phóng các key ít dùng nhất khi bộ nhớ chạm ngưỡng).
  * Độ bền dữ liệu: Kích hoạt chế độ `appendonly yes` (AOF) để khôi phục nhanh trạng thái khóa.

### 4.2. Hàng đợi Thông điệp & Domain Event Bus (RabbitMQ 3.13) {#rabbitmq-design}
* **Vai trò trong hệ thống:**
  * Cung cấp kênh truyền thông bất đồng bộ cho 15 Domain Events giữa các Bounded Contexts theo nguyên tắc Event-Carried State Transfer ([ADR-001](design/adr/ADR-001.md)).
  * Tách rời hoàn toàn phụ thuộc thời gian (Temporal Decoupling) giữa các dịch vụ phát sự kiện và dịch vụ tiêu thụ (Notification Service).
* **Cấu hình Topology Chuẩn hóa:**
  * **Exchange Chính:** `lms.events` (loại `topic`, durable: `true`).
  * **Định dạng Routing Key 3 cấp:** `lms.<domain>.<action>` (Ví dụ: `lms.course.approved`, `lms.quiz.submitted`).
  * **Cơ chế Chống mất mát thông điệp:** Tích hợp **Dead-Letter Exchange (DLX)** `lms.dlx` và hàng đợi lỗi `lms.dead-letter.queue` để lưu trữ các thông điệp tiêu thụ thất bại sau 3 lần retry.

### 4.3. Lưu trữ Đối tượng & Tránh Lỗi Split-Brain (MinIO S3) {#minio-design}
* **Vai trò trong hệ thống:** Lưu trữ toàn bộ các tệp tin nhị phân dung lượng lớn (Video bài giảng MP4, tài liệu đính kèm PDF, ảnh đại diện Avatar).
* **Giải pháp Dual Endpoints (Tránh lỗi Split-Brain DNS):**
  * **Internal Endpoint (`http://minio:9000`):** Sử dụng trong nội bộ Docker network để `Course Service` khởi tạo kết nối S3 SDK và ký số URL bài giảng.
  * **Public Endpoint (`http://localhost:9000`):** Được cấu hình làm tiền tố trả về cho Trình duyệt Web của người dùng khi tạo Pre-signed URL, giải quyết triệt để lỗi trình duyệt máy khách không phân giải được tên miền nội bộ `http://minio:9000`.
* **Container Khởi tạo Tự động (`minio-init`):**
  * Sử dụng image `minio/mc` (MinIO Client).
  * Chạy tự động sau khi MinIO đạt trạng thái `healthy`, khởi tạo sẵn 2 bucket chuẩn:
    + `lms-media`: Chứa video bài giảng (cấu hình quyền truy cập Private, chỉ mở qua Pre-signed URL).
    + `lms-docs`: Chứa tài liệu bài học và avatar (cấu hình quyền tải công khai hoặc kiểm soát theo session).

---

## 5. Ma trận Phân bổ Cổng, Định danh Docker DNS & Cấu hình Biến Môi trường {#ports-dns-env}

### 5.1. Bảng Ma trận Cổng & Quyền Hạn Truy Cập (Port Matrix) {#port-matrix}

| Container Name | Mạng Docker Tham Gia | Cổng Nội Bộ (Docker DNS) | Cổng Host Binding (Dev/Demo) | Mục Đích Sử Dụng & Ghi Chú An Ninh |
| :--- | :--- | :---: | :---: | :--- |
| **`web-client`** | `lms-edge-net` | `80/tcp` | `80:80` | Phục vụ Web SPA & Proxy `/api/*` vào Gateway. |
| **`api-gateway`** | `lms-edge-net`<br>`lms-app-net` | `8080/tcp` | `8080:8080` | Điểm vào API trung tâm cho Mobile App & Postman. |
| **`auth-service`** | `lms-app-net`<br>`lms-data-net` | `8081/tcp` | *Không mở* | Định danh, JWT, RBAC. |
| **`course-service`** | `lms-app-net`<br>`lms-data-net` | `8082/tcp` | *Không mở* | Quản lý khóa học, đề cương, Shadow Draft. |
| **`enrollment-service`**| `lms-app-net`<br>`lms-data-net` | `8083/tcp` | *Không mở* | Ghi danh, tiến độ, cấp chứng chỉ. |
| **`assessment-service`**| `lms-app-net`<br>`lms-data-net` | `8084/tcp` | *Không mở* | Ngân hàng câu hỏi, bài thi Quiz, chấm điểm. |
| **`community-service`** | `lms-app-net`<br>`lms-data-net` | `8085/tcp` | *Không mở* | Đánh giá review, hỏi đáp Q&A. |
| **`notification-service`**| `lms-app-net`<br>`lms-data-net`| `8086/tcp` | *Không mở* | In-app notification, email SMTP TLS. |
| **`redis`** | `lms-app-net` | `6379/tcp` | *Không mở* | Token Blacklist, Rate Limit, Stream Lock. |
| **`rabbitmq`** | `lms-app-net` | `5672/tcp`<br>`15672/tcp` | `15672:15672` | `15672` mở ra Host phục vụ Web UI quản trị broker; `5672` giữ nội bộ. |
| **`minio`** | `lms-edge-net`<br>`lms-app-net` | `9000/tcp`<br>`9001/tcp` | `9000:9000`<br>`9001:9001` | `9000` phục vụ S3 API; `9001` phục vụ Web Console quản trị lưu trữ. |
| **`postgres_shared`** | `lms-data-net` | `5432/tcp` | **TUYỆT ĐỐI CẤM** | CSDL chứa 6 Logical DBs; chỉ mở khi dev debug qua override. |

### 5.2. Nguyên tắc Phân giải Tên miền Nội bộ (Docker DNS vs localhost) {#docker-dns-rules}

> [!CAUTION]
> **Bẫy Kỹ thuật Kinh điển về `localhost` trong Docker:**
> Bên trong một container, `localhost` hoặc `127.0.0.1` chỉ trỏ về **chính container đó**. Nếu một microservice cấu hình chuỗi kết nối là `localhost:5432` hoặc gọi OpenFeign tới `localhost:8081`, yêu cầu sẽ lập tức thất bại với lỗi `Connection Refused`.

* **Quy chuẩn gọi nội bộ (Inter-container Communication):** Bắt buộc phải sử dụng **Tên Service (Container Name)** do Docker Engine tự động phân giải qua hệ thống DNS nội bộ:
  * Kết nối CSDL: `jdbc:postgresql://postgres_shared:5432/auth_db`
  * Kết nối Redis: `redis:6379`
  * Kết nối RabbitMQ: `rabbitmq:5672`
  * Kết nối MinIO SDK: `http://minio:9000`
  * Gọi OpenFeign liên service: `http://course-service:8082`, `http://auth-service:8081`
* **Quy chuẩn gọi ngoại vi (External/Host Communication):** Chỉ có máy tính của lập trình viên hoặc trình duyệt Web mới sử dụng `http://localhost:<PORT>` để truy cập vào các dịch vụ đã được ánh xạ cổng ở tầng `lms-edge-net`.

### 5.3. Chuẩn hóa Biến Môi trường (`.env.example` per 12-Factor App) {#env-configuration}
Toàn bộ các tham số nhạy cảm và thông số kết nối được tách rời khỏi tệp cấu hình mã nguồn, quản lý tập trung thông qua tệp mẫu `.env.example`:

```bash
# ==============================================================================
# LMS INFRASTRUCTURE ENVIRONMENT CONFIGURATION
# ==============================================================================

# --- PostgreSQL Shared Engine Credentials ---
POSTGRES_ROOT_USER=postgres
POSTGRES_ROOT_PASSWORD=lms_root_secure_password_2026

# --- Logical Databases & Dedicated Users ---
AUTH_DB_NAME=auth_db
AUTH_DB_USER=auth_user
AUTH_DB_PASSWORD=auth_secure_pass_2026

COURSE_DB_NAME=course_db
COURSE_DB_USER=course_user
COURSE_DB_PASSWORD=course_secure_pass_2026

COMMUNITY_DB_NAME=community_db
COMMUNITY_DB_USER=comm_user
COMMUNITY_DB_PASSWORD=comm_secure_pass_2026

ENROLLMENT_DB_NAME=enrollment_db
ENROLLMENT_DB_USER=enroll_user
ENROLLMENT_DB_PASSWORD=enroll_secure_pass_2026

ASSESSMENT_DB_NAME=assessment_db
ASSESSMENT_DB_USER=assess_user
ASSESSMENT_DB_PASSWORD=assess_secure_pass_2026

NOTIFICATION_DB_NAME=notification_db
NOTIFICATION_DB_USER=notif_user
NOTIFICATION_DB_PASSWORD=notif_secure_pass_2026

# --- Redis Configuration ---
REDIS_HOST=redis
REDIS_PORT=6379
REDIS_PASSWORD=redis_secure_pass_2026

# --- RabbitMQ Configuration ---
RABBITMQ_DEFAULT_USER=lms_rabbit_admin
RABBITMQ_DEFAULT_PASS=lms_rabbit_secure_pass_2026
RABBITMQ_PORT=5672
RABBITMQ_MGMT_PORT=15672

# --- MinIO Object Storage (Dual Endpoints) ---
MINIO_ROOT_USER=lms_minio_admin
MINIO_ROOT_PASSWORD=lms_minio_secure_pass_2026
MINIO_INTERNAL_ENDPOINT=http://minio:9000
MINIO_PUBLIC_ENDPOINT=http://localhost:9000
MINIO_DEFAULT_BUCKETS=lms-media,lms-docs

# --- Security & JWT Parameters ---
JWT_SECRET_KEY=4a6f75724c4d535365637572654a57544b657932303236566572795374726f6e67
JWT_ACCESS_EXPIRATION_MS=900000
JWT_REFRESH_EXPIRATION_MS=604800000

# --- Public Domain & Ingress (Sẵn sàng cho Production) ---
APP_DOMAIN=localhost
CORS_ALLOWED_ORIGINS=http://localhost,http://localhost:80,http://localhost:3000,http://localhost:8080
```

---

## 6. Lộ trình Triển khai Chi tiết 9 Bước (Step-by-Step Implementation Roadmap) {#implementation-roadmap}

Quy trình 9 bước dưới đây được thiết kế bài bản nhằm đảm bảo sự phối hợp trơn tru giữa 3 thành viên, triệt tiêu lỗi phụ thuộc chéo và lỗi môi trường:

```
[B1: Khởi tạo Repo Hạ tầng & Common] 
       ↓
[B2: Chuẩn hóa Biến môi trường .env]
       ↓
[B3: Soạn thảo Script init-multi-dbs.sh]
       ↓
[B4: Thiết lập docker-compose.yml 3 Mạng]
       ↓
[B5: Cấu hình Thứ tự Khởi động & Healthcheck]
       ↓
[B6: Tạo 6 Repos Dịch vụ & Flyway Migration]
       ↓
[B7: Thiết lập An ninh Mạng Zero-Trust]
       ↓
[B8: Chạy Thử & Đo kiểm Toàn diện (Smoke Test)]
       ↓
[B9: Soạn Thảo Tài liệu Onboarding Cho Team]
```

### 6.1. Bước 1: Khởi tạo Repository `lms-infrastructure` & Thư viện `lms-common` {#step-1}
* **Trách nhiệm:** Dev 1 (DevOps / Architecture Lead).
* **Nội dung công việc:**
  1. Khởi tạo repository trung tâm `lms-infrastructure` trên GitHub/GitLab của nhóm. Thư mục này chỉ chuyên chứa cấu hình Docker, script khởi tạo CSDL, tệp `.env` và tài liệu triển khai.
  2. Khởi tạo repository/module `lms-common` chứa các thư viện dùng chung cho 6 microservices:
     * Lớp vỏ bọc sự kiện `DomainEventEnvelope<T>` ([ADR-001](design/adr/ADR-001.md)).
     * Cấu trúc phản hồi lỗi chuẩn RFC 7807 `ProblemDetailException` ([ADR-009](design/adr/ADR-009.md)).
     * Tiện ích bóc tách JWT Context (Họ tên, User ID, Role) từ Request Header do Gateway chuyển xuống.

### 6.2. Bước 2: Chuẩn hóa Biến Môi trường & Ma trận Cổng {#step-2}
* **Trách nhiệm:** Cả 3 thành viên thống nhất.
* **Nội dung công việc:**
  1. Thống nhất tệp `.env.example` với đầy đủ các khóa cấu hình như đã đặc tả tại [§5.3](#env-configuration).
  2. Đưa tệp `.env` thực tế vào `.gitignore` để không làm lộ mật khẩu CSDL lên kho mã nguồn công khai.
  3. Thống nhất quy ước phân bổ cổng giữa các thành viên: các dịch vụ lõi không được tự ý bind cổng ra ngoài máy Host.

### 6.3. Bước 3: Viết Script Tự Động Khởi Tạo 6 Logical DBs {#step-3}
* **Trách nhiệm:** Dev 2.
* **Nội dung công việc:**
  1. Viết file shell script `scripts/init-multi-dbs.sh`.
  2. Sử dụng vòng lặp duyệt qua 6 cặp Database/User để thực thi các câu lệnh SQL tự động:
     ```bash
     #!/bin/bash
     set -e
     set -u

     function create_user_and_database() {
         local database=$1
         local user=$2
         local password=$3
         echo "  Tạo người dùng '$user' và cơ sở dữ liệu '$database'..."
         psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" <<-EOSQL
             CREATE USER $user WITH ENCRYPTED PASSWORD '$password';
             CREATE DATABASE $database OWNER $user;
             GRANT ALL PRIVILEGES ON DATABASE $database TO $user;
     EOSQL
     }

     if [ -n "$POSTGRES_MULTIPLE_DATABASES" ]; then
         echo "Phát hiện cấu hình khởi tạo nhiều CSDL logic..."
         # Đọc danh sách phân tách dấu phẩy: db1:user1:pass1,db2:user2:pass2...
     fi
     ```
  3. Đảm bảo cấu hình Git lưu file dưới định dạng **UNIX LF** (`core.autocrlf = input`) và gán cờ cấp quyền thực thi `chmod +x`.

### 6.4. Bước 4: Thiết lập `docker-compose.yml` với Mạng 3 Tầng {#step-4}
* **Trách nhiệm:** Dev 1.
* **Nội dung công việc:**
  1. Định nghĩa 3 mạng Docker:
     ```yaml
     networks:
       lms-edge-net:
         driver: bridge
       lms-app-net:
         driver: bridge
       lms-data-net:
         driver: bridge
         internal: true
     ```
  2. Khai báo các service hạ tầng: `postgres_shared`, `redis`, `rabbitmq`, `minio`.
  3. Gắn đúng phân vùng mạng cho từng service theo ma trận tại [§5.1](#port-matrix).
  4. Cấu hình chính sách xoay vòng log `json-file` (`max-size: 20m`, `max-file: 3`) để bảo vệ ổ cứng máy tính cá nhân.

### 6.5. Bước 5: Cấu hình Thứ tự Khởi động & Healthchecks {#step-5}
* **Trách nhiệm:** Dev 1 & Dev 3.
* **Nội dung công việc:**
  1. Cấu hình kiểm tra sức khỏe độc lập cho từng dịch vụ hạ tầng:
     * **Postgres:** `test: ["CMD-SHELL", "pg_isready -U $$POSTGRES_USER"]`
     * **Redis:** `test: ["CMD", "redis-cli", "ping"]`
     * **RabbitMQ:** `test: ["CMD", "rabbitmq-diagnostics", "-q", "ping"]`
  2. Cấu hình container `minio-init` với điều kiện phụ thuộc:
     ```yaml
     depends_on:
       minio:
         condition: service_healthy
     ```
  3. Đảm bảo khi tích hợp các microservices nghiệp vụ sau này, các service chỉ khởi chạy khi CSDL và Message Broker đã đạt trạng thái `service_healthy`.

### 6.6. Bước 6: Khởi tạo 6 Repositories Dịch vụ & Cấu hình Flyway {#step-6}
* **Trách nhiệm:** Phân công theo 3 thành viên:
  * **Tô Hoàng Phi (Dev 1):** `auth-service`, `notification-service`, `api-gateway`.
  * **Mô Ha Mách Bu Ba Ka (Dev 2):** `course-service`, `community-service`.
  * **Đinh Thị Nguyệt Thanh (Dev 3):** `enrollment-service`, `assessment-service`.
* **Nội dung công việc:**
  1. Khởi tạo dự án Spring Boot 4 / Java 21 cho từng repository.
  2. Nhúng dependency `org.flywaydb:flyway-database-postgresql` vào tệp cấu hình Maven `pom.xml`.
  3. Soạn thảo tệp `V1__init_schema.sql` đầu tiên tại `src/main/resources/db/migration/` tương ứng với ERD của từng service đã được phê duyệt trong hồ sơ `DES-SRV-01..06`.
  4. Cấu hình `application.yml` trỏ đúng vào tên CSDL logic và User đã được cấp phát.

### 6.7. Bước 7: Thiết lập An ninh Zero-Trust & Chặn Truy cập Bất hợp thức {#step-7}
* **Trách nhiệm:** Dev 1.
* **Nội dung công việc:**
  1. Rà soát file `docker-compose.yml`: Tuyệt đối không khai báo `ports: "5432:5432"` cho PostgreSQL.
  2. Thiết lập cấu hình Gateway Route:
     * Cấm định tuyến từ Internet vào bất kỳ endpoint nào bắt đầu bằng `/internal/**` (chỉ dành riêng cho OpenFeign giao tiếp nội bộ qua `lms-app-net`).
     * Tích hợp bộ lọc kiểm tra tính hợp lệ của Header `X-Gateway-Identity` để ngăn chặn kẻ xấu giả mạo định danh người dùng.

### 6.8. Bước 8: Kiểm thử Khởi động & Đo kiểm Toàn diện (Smoke Test) {#step-8}
* **Trách nhiệm:** Cả 3 thành viên cùng kiểm thử chéo.
* **Nội dung công việc:**
  1. Thực thi lệnh khởi động toàn bộ:
     ```bash
     docker compose --env-file .env up -d
     ```
  2. Chạy lệnh kiểm tra trạng thái sức khỏe:
     ```bash
     docker compose ps
     ```
     *Tiêu chuẩn:* Toàn bộ container hạ tầng chuyển sang trạng thái `healthy` hoặc `Up`.
  3. Thử nghiệm kết nối vào từng CSDL logic bằng lệnh `psql` bên trong container:
     ```bash
     docker compose exec postgres_shared psql -U auth_user -d auth_db -c "\dt"
     ```
  4. Kiểm tra an ninh: Từ máy Host gõ lệnh `curl http://localhost:5432` hoặc dùng telnet kiểm tra; kết quả phải là **`Connection Refused`** (Chứng minh cổng CSDL đã được cô lập tuyệt đối khỏi máy Host).

### 6.9. Bước 9: Soạn Thảo Tài liệu Triển khai cho Thành viên (Onboarding Guide) {#step-9}
* **Trách nhiệm:** Dev 1.
* **Nội dung công việc:**
  1. Soạn thảo tài liệu `DEPLOYMENT_GUIDE.md` ngay tại thư mục gốc của repository `lms-infrastructure`.
  2. Hướng dẫn chi tiết từng bước:
     * Yêu cầu phần mềm: Docker Desktop (phiên bản v24+), RAM cấp tối thiểu 4GB.
     * Quy trình 3 bước cho thành viên mới:
       1. `git clone <repo-url>`
       2. `cp .env.example .env`
       3. `docker compose up -d`
     * Bảng danh mục địa chỉ truy cập các công cụ Web quản trị:
       - RabbitMQ Management Dashboard: `http://localhost:15672`
       - MinIO Storage Console: `http://localhost:9001`
       - API Gateway Swagger Aggregate: `http://localhost:8080/swagger-ui.html`
     * Hướng dẫn xử lý các lỗi thường gặp (Troubleshooting FAQs).

---

## 7. Khả năng Tiến hóa Kiến trúc: Từ Local Dev đến Production Domain {#evolution-to-production}

### 7.1. Môi trường Local Debug (`docker-compose.override.yml`) {#local-debug-override}
Trong quá trình lập trình hàng ngày, các thành viên cần sử dụng các phần mềm giao diện đồ họa (DBeaver, DataGrip, Navicat) trên máy tính cá nhân để tra cứu dữ liệu và sửa lỗi. Nhằm đáp ứng nhu cầu này mà không làm phá vỡ cấu hình an ninh của file `docker-compose.yml` gốc, hệ thống cung cấp giải pháp **Docker Compose Override**:

1. Tạo tệp `docker-compose.override.yml.example`:
   ```yaml
   # Dành riêng cho máy Dev cá nhân để mở cổng kết nối DBeaver / DataGrip
   services:
     postgres_shared:
       ports:
         - "5432:5432" # Ánh xạ tạm thời cổng CSDL ra máy Host của lập trình viên
     redis:
       ports:
         - "6379:6379"
   ```
2. Thêm `docker-compose.override.yml` vào `.gitignore`. Khi cần debug, lập trình viên chỉ cần đổi tên file thành `docker-compose.override.yml`. Docker Compose sẽ tự động hợp nhất (merge) cấu hình mở cổng này trên máy cá nhân mà không ảnh hưởng tới bản phát hành chung của nhóm.

### 7.2. Lộ trình Triển khai Production khi Mua Domain Thật {#production-domain-setup}
Khi đồ án tiến tới giai đoạn nghiệm thu hoặc triển khai thực tế trên môi trường Internet (Cloud VPS như AWS EC2, DigitalOcean, Hetzner), quy trình chuyển đổi diễn ra hoàn toàn tự nhiên và liền mạch:

```
[Người dùng Internet] ──► [Domain: lms.edu.vn] ──► [Cloud VPS IP]
                                                        │
                                                        ▼
                                         ┌─────────────────────────────┐
                                         │ Nginx Reverse Proxy & SSL   │
                                         │ (Certbot Let's Encrypt :443)│
                                         └──────────────┬──────────────┘
                                                        │
               ┌────────────────────────────────────────┴────────────────────────────────────────┐
               ▼                                                                                 ▼
     Proxy: /api/v1/*                                                                   Proxy: /s3/*
┌─────────────────────────────┐                                                   ┌─────────────────────────────┐
│ api-gateway (:8080)         │                                                   │ minio S3 Storage (:9000)    │
└─────────────────────────────┘                                                   └─────────────────────────────┘
```

* **Bước 1: Cấu hình DNS:** Trỏ các bản ghi `A Record` của Domain (ví dụ `lms.edu.vn` và `api.lms.edu.vn`) về địa chỉ IP tĩnh của máy chủ Cloud VPS.
* **Bước 2: Cấp phát Chứng chỉ SSL Miễn phí:** Bổ sung container Nginx Ingress kết hợp Certbot tại tầng `lms-edge-net` để tự động kích hoạt mã hóa HTTPS (Port 443).
* **Bước 3: Cập nhật Tệp `.env` trên Server:**
  * Đổi `APP_DOMAIN=lms.edu.vn`
  * Đổi `MINIO_PUBLIC_ENDPOINT=https://api.lms.edu.vn/s3`
  * Đổi `CORS_ALLOWED_ORIGINS=https://lms.edu.vn`
* **Bước 4: Khởi chạy:** Thực thi lệnh `docker compose -f docker-compose.yml up -d`.
* *Đặc biệt:* **100% mã nguồn Java và cấu hình nội bộ của 6 microservices không phải thay đổi bất kỳ ký tự nào.**

### 7.3. Khẳng định Tính Chuẩn mực Hệ thống Phân tán & Bảo vệ Đồ án {#distributed-justification}
Khi bảo vệ trước Hội đồng chấm thi Đồ án Tốt nghiệp, nhóm có thể tự tin khẳng định tính chuẩn mực của hệ thống thông qua 4 luận điểm kỹ thuật đanh thép:
1. **Ranh giới Mạng Thực thụ:** Dù chạy trên cùng 1 Host vật lý, mỗi service là một tiến trình OS riêng biệt, liên lạc với nhau qua giao thức mạng HTTP REST và Message AMQP. Việc đóng gói bằng Docker Compose là giải pháp tiêu chuẩn công nghiệp (Industry Standard) để tạo môi trường **Tái lập (Reproducible Environment)**, đảm bảo đồ án chạy thông suốt ở bất kỳ máy tính nào của ban giám khảo.
2. **Tuân thủ Tuyệt đối Database-per-service:** CSDL được phân quyền cứng cấp RDBMS Role, không thể viết query JOIN chéo giữa các service, hoàn toàn đáp ứng tiêu chí phân rã Bounded Context của Domain-Driven Design (DDD).
3. **Độ Bền vững & Chịu lỗi (Resilience):** Hệ thống trang bị Circuit Breaker (Resilience4j) tại Gateway và OpenFeign; khi 1 service nghiệp vụ gặp sự cố hoặc khởi động chậm, các service khác vẫn hoạt động bình thường, không gây sập dây chuyền (Cascading Failure).
4. **Kiến trúc Hướng sự kiện (Event-Driven):** Sử dụng Transactional Outbox Pattern kết hợp RabbitMQ đảm bảo tính nhất quán dữ liệu sau cùng (Eventual Consistency) mà không cần khóa tập trung phân tán gây nghẽn cổ chai.

---

## 8. Tiêu chí Nghiệm thu (DoD) & Quản trị Rủi ro Kỹ thuật {#acceptance-and-risks}

### 8.1. Tiêu chí Hoàn thành (Definition of Done) {#definition-of-done}
Giai đoạn thiết lập hạ tầng `lms-infrastructure` được coi là hoàn tất khi và chỉ khi thỏa mãn đầy đủ các điều kiện nghiệm thu sau:

* [ ] Tệp `docker-compose.yml` được chuẩn hóa cú pháp, không sử dụng các lệnh thừa hoặc mở cổng vi phạm an ninh.
* [ ] Khởi chạy thành công bằng đúng một lệnh `docker compose up -d` mà không phát sinh lỗi thoát (Exit code khác 0).
* [ ] Lệnh `docker network ls` xác nhận sự tồn tại của đủ 3 mạng: `lms-edge-net`, `lms-app-net`, và `lms-data-net` (với thuộc tính `Internal: true`).
* [ ] Container `postgres_shared` chạy ổn định, tự động khởi tạo thành công đủ **6 Logical Databases** và **6 Users riêng biệt**.
* [ ] Kiểm tra kết nối từ máy Host tới cổng `5432` bị từ chối truy cập (xác nhận an ninh mạng Zero-Trust).
* [ ] Giao diện Web Quản trị RabbitMQ tại `http://localhost:15672` đăng nhập thành công với tài khoản trong `.env`.
* [ ] Giao diện MinIO Console tại `http://localhost:9001` đăng nhập thành công và đã tự động khởi tạo 2 bucket `lms-media`, `lms-docs`.
* [ ] Tệp `DEPLOYMENT_GUIDE.md` được soạn thảo hoàn chỉnh, rõ ràng, giúp thành viên khác trong nhóm có thể tự dựng môi trường trong vòng dưới 10 phút.

### 8.2. Bảng Quản trị Rủi ro & Biện pháp Phòng ngừa {#risk-matrix}

| Rủi Ro Kỹ Thuật | Hậu Quả Đối Với Hệ Thống | Nguyên Nhân Cốt Lõi | Biện Pháp Phòng Ngừa & Khắc Phục Chuẩn |
| :--- | :--- | :--- | :--- |
| **Lỗi ngắt dòng CRLF trên Windows** | Container PostgreSQL báo lỗi `/bin/sh^M: bad interpreter` và dừng hoạt động ngay lập tức. | Tệp `init-multi-dbs.sh` được tạo bằng công cụ trên Windows tự động chèn ký tự `\r\n`. | Cấu hình Git với lệnh `git config core.autocrlf input`; sử dụng VS Code chuyển đổi định dạng dòng từ CRLF sang **LF** trước khi commit. |
| **Bỏ qua Script Khởi tạo CSDL** | 6 Logical DBs không được tạo ra dù script hoàn toàn không có lỗi logic. | Thư mục `/docker-entrypoint-initdb.d/` **chỉ chạy 1 lần duy nhất** khi volume data rỗng; nếu volume `pg_shared_data` đã tồn tại từ trước, Postgres sẽ bỏ qua script. | Khi cần chạy lại kịch bản khởi tạo từ đầu, bắt buộc phải dùng lệnh `docker compose down -v` để xóa sạch volume cũ rồi mới chạy lại `up -d`. |
| **Tràn Bộ nhớ (OOM Crash)** | Container bị hệ điều hành tắt đột ngột (Killed with code 137). | Cấp phát giới hạn bộ nhớ JVM Heap và Container không hợp lý, tổng dung lượng vượt quá RAM máy host. | Cấu hình giới hạn cứng `mem_limit` trong docker-compose cho từng container; áp dụng chính sách xoay vòng log để tránh đầy ổ cứng. |
| **CrashLoop do Chưa Sẵn Sàng** | Microservices khởi động nhanh hơn CSDL dẫn tới lỗi mất kết nối và tự thoát. | Thiếu cơ chế điều phối thứ tự khởi động theo pha (Phased Startup). | Sử dụng `healthcheck` kết hợp `depends_on: { condition: service_healthy }` cho các dịch vụ phụ thuộc. |
