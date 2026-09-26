# LMS Infrastructure Deployment (Docker Compose 3-Tier)

![Architecture](https://img.shields.io/badge/Architecture-3--Tier%20Zero--Trust-0b4884?style=for-the-badge)
![Docker Compose](https://img.shields.io/badge/Docker%20Compose-v2.20+-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16%20Alpine-336791?style=for-the-badge&logo=postgresql&logoColor=white)
![Redis](https://img.shields.io/badge/Redis-7%20Alpine-DC382D?style=for-the-badge&logo=redis&logoColor=white)
![RabbitMQ](https://img.shields.io/badge/RabbitMQ-3.13%20Management-FF6600?style=for-the-badge&logo=rabbitmq&logoColor=white)
![MinIO](https://img.shields.io/badge/MinIO-RELEASE.2024-C72C48?style=for-the-badge&logo=minio&logoColor=white)

Repository này quản lý tập trung toàn bộ hạ tầng dịch vụ phụ trợ (Middleware, Databases, Message Broker, S3 Object Storage) phục vụ 6 Microservices nghiệp vụ và API Gateway của hệ thống LMS, tuân thủ nghiêm ngặt các đặc tả kỹ thuật trong **DES-001**, **DES-003**, **ADR-001**, **ADR-006** và **ADR-008**.

---

## Mục lục (Table of Contents)

* 1. [Tổng quan Kiến trúc](#1-tổng-quan-kiến-trúc)
* 2. [Phân vùng Mạng 3 Tầng Zero-Trust](#2-phân-vùng-mạng-3-tầng-zero-trust)
* 3. [Tầng Dữ liệu: 6 Logical Databases](#3-tầng-dữ-liệu-6-logical-databases)
* 4. [Tầng Middleware Dùng chung (Shared Services)](#4-tầng-middleware-dùng-chung-shared-services)
* 5. [Cấu trúc Thư mục Repository](#5-cấu-trúc-thư-mục-repository)
* 6. [Ma trận Cổng & Phân giải Tên miền (Port & DNS Matrix)](#6-ma-trận-cổng--phân-giải-tên-miền-port--dns-matrix)
* 7. [Hướng dẫn Cài đặt & Khởi chạy Từng bước](#7-hướng-dẫn-cài-đặt--khởi-chạy-từng-bước)
* 8. [Kiểm thử Đo kiểm Sức khỏe Hệ thống (Smoke Tests)](#8-kiểm-thử-đo-kiểm-sức-khỏe-hệ-thống-smoke-tests)
* 9. [Xử lý Sự cố Kỹ thuật Thường gặp (Troubleshooting)](#9-xử-lý-sự-cố-kỹ-thuật-thường-gặp-troubleshooting)

---

## 1. Tổng quan Kiến trúc

Hạ tầng `lms-infrastructure` được thiết kế tối ưu hóa để vận hành mượt mà trên môi trường máy cá nhân của lập trình viên (ngân sách RAM cho hạ tầng **< 1.5GB RAM**) nhưng vẫn giữ trọn vẹn các chuẩn mực kỹ thuật cấp Production:
* **Khởi tạo 1 lệnh duy nhất (`docker compose up -d`):** Tự động tạo mạng, tạo CSDL logic, gán quyền và kiểm tra sức khỏe tự phục hồi.
* **Độc lập ranh giới dữ liệu (Database-per-service):** Phân chia 6 CSDL logic riêng biệt, không service nào có thể đọc trộm dữ liệu của service khác.
* **Bảo vệ Zero-Trust:** Cấm tuyệt đối mở cổng CSDL ra máy Host. Toàn bộ lưu lượng truy cập phải đi qua mạng ứng dụng hoặc Gateway.

---

## 2. Phân vùng Mạng 3 Tầng Zero-Trust

Hệ thống thiết lập 3 Docker Bridge Networks phân tầng độc lập:

```mermaid
flowchart TD
    classDef client fill:#08427b,stroke:#052e56,color:#fff;
    classDef edge fill:#2d3748,stroke:#1a202c,color:#fff;
    classDef app fill:#1168bd,stroke:#0b4884,color:#fff;
    classDef data fill:#2b6cb0,stroke:#1a4971,color:#fff;
    classDef infra fill:#4a5568,stroke:#2d3748,color:#fff;

    Client["Internet / Browser / Mobile"]:::client

    subgraph Tier1["1. Tầng Mạng Biên: lms-edge-net (Public Ingress)"]
        direction TB
        Nginx["web-client (:80)"]:::edge
        Gateway["api-gateway (:8080)"]:::edge
        MinIO_Edge["minio S3 API (:9000) / Console (:9001)"]:::edge
    end

    subgraph Tier2["2. Tầng Mạng Ứng Dụng: lms-app-net (Internal Services & Middleware)"]
        direction TB
        Services["6 Microservices (Auth, Course, Enroll, Assess, Comm, Notif)"]:::app
        Redis["redis (:6379)"]:::infra
        RabbitMQ["rabbitmq (:5672 | UI :15672)"]:::infra
        MinIO_App["minio internal (:9000)"]:::infra
    end

    subgraph Tier3["3. Tầng Mạng Dữ Liệu Cô Lập: lms-data-net [internal: true]"]
        direction TB
        Postgres["postgres_shared (:5432 Internal)<br/><b>[CẤM BIND CỔNG RA HOST]</b>"]:::data
    end

    Client -->|Port 80/8080| Gateway
    Client -->|Port 9000/9001| MinIO_Edge
    Gateway --> Services
    Services --> Redis
    Services --> RabbitMQ
    Services --> MinIO_App
    Services ===>|JDBC :5432 chỉ trong DataNet| Postgres
```

### Đặc tả 3 Phân vùng:
1. **`lms-edge-net` (Ingress):** Cho phép Client bên ngoài truy cập vào Web Client (:80), API Gateway (:8080) và MinIO Storage (:9000/:9001).
2. **`lms-app-net` (Application & Middleware):** Môi trường liên lạc nội bộ của 6 Microservices, Redis và RabbitMQ.
3. **`lms-data-net` (Data Tier - `internal: true`):** Mạng cô lập dữ liệu. Chỉ các container backend và container `postgres_shared` mới có mặt ở tầng này. Ngăn chặn triệt để nguy cơ tin tặc scan port hoặc khai thác lỗ hổng trực tiếp từ bên ngoài.

---

## 3. Tầng Dữ liệu: 6 Logical Databases

Chạy trên 1 container **PostgreSQL 16 Alpine** duy nhất để tiết kiệm RAM, nhưng phân tách nghiêm ngặt thành 6 Logical Databases với tài khoản sở hữu riêng biệt:

| Dịch vụ sở hữu | Tên Logical DB | Dedicated User | Quyền hạn & Trách nhiệm |
| :--- | :--- | :--- | :--- |
| `auth-service` | `auth_db` | `auth_user` | Bảng người dùng, phân quyền RBAC, Refresh Tokens, Audit logs |
| `course-service` | `course_db` | `course_user` | Khóa học, Chương mục, Bài học, Video metadata, Shadow Draft |
| `community-service` | `community_db` | `comm_user` | Đánh giá nhận xét sao, Câu hỏi & Bình luận Q&A lồng nhau |
| `enrollment-service`| `enrollment_db` | `enroll_user` | Bản ghi ghi danh, Tiến độ học tập, Giấy chứng nhận PDF UUID |
| `assessment-service`| `assessment_db` | `assess_user` | Ngân hàng câu hỏi trắc nghiệm, Đề thi Quiz, Lượt nộp bài, Điểm số |
| `notification-service`| `notification_db`| `notif_user` | Hộp thư thông báo trong ứng dụng (In-app notification records) |

*Tất cả 6 cơ sở dữ liệu và tài khoản trên được tự động khởi tạo trong lần đầu tiên qua script `scripts/init-multi-dbs.sh` gắn vào `/docker-entrypoint-initdb.d/`.*

---

## 4. Tầng Middleware Dùng chung (Shared Services)

* **Redis 7 Alpine:**
  * **Mutex Lock (ADR-006):** Kiểm soát cơ chế **Single Active Stream** chống việc 1 tài khoản xem đồng thời video trên 2 thiết bị khác nhau.
  * **Token Blacklist:** Hỗ trợ API Gateway xác thực nhanh các Access Token đã bị thu hồi trong vòng dưới 1ms.
* **RabbitMQ 3.13 Management:**
  * Điều phối luồng 15 sự kiện miền bất đồng bộ (**ADR-001**) qua Topic Exchange `lms.events.topic`.
  * Thiết lập sẵn Dead Letter Queue (`lms.events.dlq`) cách ly thông điệp lỗi logic.
* **MinIO S3 Storage:**
  * Cung cấp S3-compatible Object Storage cho Video, Tài liệu bài giảng và Chứng chỉ PDF hoàn thành khóa học.
  * Hỗ trợ cấu hình 2 buckets tự động: `lms-media` và `lms-docs`.

---

## 5. Cấu trúc Thư mục Repository

```text
lms-infrastructure/
├── scripts/
│   ├── init-multi-dbs.sh        # Shell script tạo 6 DBs và cấp quyền User
│   └── minio-init.sh            # Shell script khởi tạo Buckets & Access Policy
├── .env.example                 # Mẫu cấu hình tham số môi trường
├── .gitignore                   # Chặn commit tệp .env thực tế
├── docker-compose.yml           # Khai báo dịch vụ hạ tầng & phân vùng mạng
├── docker-compose.override.yml  # Dành cho môi trường debug dev cục bộ (tùy chọn)
└── README.md                    # Tài liệu hướng dẫn triển khai
```

---

## 6. Ma trận Cổng & Phân giải Tên miền (Port & DNS Matrix)

| Container Name | Cổng Nội bộ Container | Cổng Mở ra Host | Phân vùng Mạng | Mục đích Sử dụng |
| :--- | :--- | :--- | :--- | :--- |
| `postgres_shared` | `5432` | **KHÔNG CÓ** | `lms-data-net` | Kết nối JDBC nội bộ qua tên miền `postgres_shared:5432` |
| `redis` | `6379` | `6379` | `lms-app-net` | Caching & Mutex Locks (`redis:6379`) |
| `rabbitmq` | `5672` | `5672` | `lms-app-net` | AMQP giao tiếp sự kiện liên microservices (`rabbitmq:5672`) |
| `rabbitmq` | `15672` | `15672` | `lms-edge-net` | RabbitMQ Management Web Dashboard |
| `minio` | `9000` | `9000` | `lms-edge-net`, `lms-app-net` | S3 API Upload/Download |
| `minio` | `9001` | `9001` | `lms-edge-net` | MinIO Web Console UI |

> **Quy tắc phân giải tên miền (Docker DNS Rule):**
> * Khi các service Spring Boot giao tiếp với nhau hoặc gọi xuống CSDL/Redis/RabbitMQ: **Bắt buộc dùng Docker Service Name** (Ví dụ: `jdbc:postgresql://postgres_shared:5432/course_db`, `spring.data.redis.host=redis`, `spring.rabbitmq.host=rabbitmq`).
> * Chỉ máy tính lập trình viên hoặc Postman trên máy Host mới sử dụng `localhost:<PORT>`.

---

## 7. Hướng dẫn Cài đặt & Khởi chạy Từng bước

### Yêu cầu Tiên quyết
* Docker Engine version 24.0+ hoặc Docker Desktop 4.20+
* Docker Compose v2.20+
* Dung lượng RAM khả dụng: tối thiểu 2.0GB

### Các bước thực hiện

#### Bước 1: Sao chép tệp biến môi trường
```bash
cp .env.example .env
```
*(Kiểm tra các mật khẩu mặc định trong `.env`, với môi trường Dev cục bộ bạn có thể giữ nguyên cấu hình mặc định).*

#### Bước 2: Thiết lập quyền thực thi cho các Scripts (Linux / macOS / WSL / Git Bash)
```bash
chmod +x scripts/init-multi-dbs.sh
chmod +x scripts/minio-init.sh
```

#### Bước 3: Khởi động toàn bộ hạ tầng
```bash
docker compose up -d
```

#### Bước 4: Kiểm tra trạng thái vận hành
```bash
docker compose ps
```
Đảm bảo tất cả 4 dịch vụ chính đều hiển thị trạng thái `Up (healthy)`:
* `postgres_shared` -> `Up (healthy)`
* `redis` -> `Up (healthy)`
* `rabbitmq` -> `Up (healthy)`
* `minio` -> `Up (healthy)`

---

## 8. Kiểm thử Đo kiểm Sức khỏe Hệ thống (Smoke Tests)

Sau khi container đã khởi chạy, kiểm tra nhanh bằng các lệnh sau:

### 1. Kiểm tra 6 Logical Databases đã được tạo thành công
```bash
docker compose exec postgres_shared psql -U postgres -c "\l"
```
*Kết quả mong đợi: Xuất hiện đầy đủ `auth_db`, `course_db`, `community_db`, `enrollment_db`, `assessment_db`, `notification_db`.*

### 2. Kiểm tra kết nối Redis
```bash
docker compose exec redis redis-cli -a redis_secure_pass_2026 ping
```
*Kết quả mong đợi: `PONG`.*

### 3. Kiểm tra RabbitMQ Aliveness
```bash
docker compose exec rabbitmq rabbitmq-diagnostics -q ping
```
*Kết quả mong đợi: `Ping succeeded`.*

### 4. Truy cập Web Dashboards:
* **RabbitMQ Dashboard:** [http://localhost:15672](http://localhost:15672) (Tài khoản: `lms_rabbit_admin` / `lms_rabbit_secure_pass_2026`)
* **MinIO Console:** [http://localhost:9001](http://localhost:9001) (Tài khoản: `lms_minio_admin` / `lms_minio_secure_pass_2026`)

---

## 9. Xử lý Sự cố Kỹ thuật Thường gặp (Troubleshooting)

### 1. Lỗi định dạng tệp xuống dòng (Windows CRLF vs Unix LF)
* **Hiện tượng:** `init-multi-dbs.sh: not found` hoặc lỗi cú pháp `/bin/bash^M`.
* **Khắc phục:** Chuyển đổi định dạng ký tự xuống dòng sang chuẩn Unix:
  ```bash
  git config core.autocrlf input
  dos2unix scripts/init-multi-dbs.sh
  ```

### 2. PostgreSQL không tự tạo 6 Logical Databases
* **Nguyên nhân:** Thư mục volume CSDL đã tồn tại dữ liệu từ phiên chạy trước đó, PostgreSQL bỏ qua script trong `initdb.d`.
* **Khắc phục:** Thực hiện xóa sạch volume để khởi tạo lại từ đầu:
  ```bash
  docker compose down -v
  docker compose up -d
  ```

### 3. Cần mở cổng Postgres 5432 để dùng DBeaver / Navicat từ máy Host?
* Theo thiết kế an ninh Zero-Trust ([ADR-008](file:///C:/Users/HOANG%20PHI/Desktop/Nghiep_Vu_LMS/design/adr/ADR-008.md)), cổng 5432 **bị cấm mở trực tiếp ra Host**.
* Nếu cần debug khẩn cấp bằng GUI Tool ngoài máy dev, hãy kích hoạt file `docker-compose.override.yml`:
  ```yaml
  services:
    postgres_shared:
      ports:
        - "127.0.0.1:5432:5432"
  ```
  *(Lưu ý: Không bao giờ commit tệp override này lên Git production).*
