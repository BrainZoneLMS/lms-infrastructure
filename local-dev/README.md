# HƯỚNG DẪN CHẠY & DỪNG HỆ THỐNG BRAINZONE LMS (CHO CẢ 3 THÀNH VIÊN)

Tài liệu này hướng dẫn cách kiểm tra máy, khởi chạy hệ thống chỉ với **1 click** (có chế độ riêng cho máy **16 GB** và máy **8 GB**), chạy kèm **Mobile Client**, test chéo qua mạng LAN, chạy thủ công trong IDE và dừng sạch toàn bộ hệ thống.

---

## 0. Cách cả nhóm lấy bộ Script & Yêu cầu chuẩn bị

### Cách đồng bộ script cho teammate (không cần gửi tay)
Toàn bộ bộ script khởi động đã được đặt sẵn trong repo **`lms-infrastructure`** tại thư mục:
- `lms-infrastructure\local-dev\` (gồm `check-env.bat`, `start-services.bat`, `start-services-8gb.bat`, `stop-services.bat`, `start-services.ps1`, `stop-services.ps1`).

Phi và Thanh chỉ cần `git pull` repo `lms-infrastructure` và chạy trực tiếp ngay trong `lms-infrastructure\local-dev\` (hoặc copy ra thư mục cha chứa tất cả repo). Script **tự động tìm thư mục cha** và **tự nhận diện cả 2 tên thư mục AI** (`recommendation-service` lẫn `ai-service`).

### Kiểm tra môi trường lần đầu (bắt buộc chạy 1 lần)
Double-click **`check-env.bat`** (hoặc chạy `.\start-services.ps1 -CheckOnly`).
Script sẽ tự kiểm tra trước toàn bộ điều kiện mà **không làm thay đổi máy**:
- **Docker Desktop** đang mở (`Engine running`).
- **Apache Maven (`mvn`)** đang dùng **JDK 21 trở lên** (nếu `JAVA_HOME` đang trỏ Java 17 sẽ báo đỏ ngay).
- **Node.js & npm**, và **Python 3** (chỉ cần nếu chạy AI Service; thiếu Python sẽ tự skip AI thay vì làm chết script).
- Đủ các thư mục repo ngang hàng và không bị lỗi trùng cổng `redis: 6379` trong `docker-compose.override.yml`.
- Không bị phần mềm ngoài Docker (như PostgreSQL cài sẵn trên Windows) chiếm các cổng `5432..5437`.

---

## 1. Khởi chạy hệ thống chỉ với 1 Click (chọn theo RAM máy)

### A. Máy 16 GB RAM trở lên (Bạn & Tô Hoàng Phi) — Chạy Full Stack
Double-click **`start-services.bat`** để bật trọn bộ:
1. Tự tạo `.env` và `docker-compose.override.yml` từ file `.example` nếu máy mới clone.
2. Bật đủ **Hạ tầng Docker** (6 PostgreSQL 16, Redis 7, RabbitMQ 3.13, MinIO, Mailpit) và chờ `healthy`.
3. Tự build & cài `lms-common` vào Maven local (`~/.m2`).
4. Bật đồng thời **9 tiến trình ứng dụng** (tự bỏ qua service đã chạy): 6 Java Microservices (`:8081`–`:8086`), API Gateway (`:8080`), AI Service (`:8087`), Web Frontend (`:5173`).

### B. Máy 8 GB RAM (Đinh Thị Nguyệt Thanh) — Chế độ Nhẹ 8 GB
Double-click **`start-services-8gb.bat`** (tương đương `.\start-services.ps1 -Profile thanh -LowRam`):
- Chỉ bật **7 container Docker cần thiết** (`postgres_auth`, `postgres_course`, `postgres_enrollment`, `postgres_assessment`, `redis`, `rabbitmq`, `minio` — bỏ 2 DB dư & Mailpit).
- Chỉ bật **5 Java service lõi** (`auth`, `course`, `enrollment`, `assessment`, `gateway`) + **`web`** (đủ trọn luồng Ghi danh $\rightarrow$ Học & đồng bộ $\rightarrow$ Single Active Stream $\rightarrow$ Quiz $\rightarrow$ Chứng chỉ PDF).
- Tự giới hạn RAM cho từng JVM (`-Xms64m -Xmx224m -XX:+UseSerialGC`) và khởi động so le từng service 3 giây để không bị nghẽn CPU/RAM.

> **Khuyên làm 1 lần duy nhất cho máy 8 GB (tránh Docker WSL2 ngốn hết RAM Windows):**
> Tạo file `C:\Users\<TenUser>\.wslconfig` với nội dung sau:
> ```ini
> [wsl2]
> memory=2GB
> processors=2
> swap=2GB
> ```
> Sau đó mở PowerShell chạy `wsl --shutdown` rồi mở lại Docker Desktop.

### C. Các lệnh PowerShell nâng cao (chạy theo nhóm việc)
Mở PowerShell tại thư mục chứa script (`d:\material\Phat_Trien_Phan_Mem_HuongDV` hoặc `lms-infrastructure\local-dev`):
```powershell
# Kiểm tra môi trường trước khi chạy
.\start-services.ps1 -CheckOnly

# Chạy Full Stack (máy 16GB+)
.\start-services.ps1

# Chạy chế độ nhẹ cho Thanh (8GB RAM)
.\start-services.ps1 -Profile thanh -LowRam

# Chạy nhanh phần việc của Phi (Auth + Course + Notification + Gateway + AI + Web)
.\start-services.ps1 -Profile phi

# Chạy lẻ đúng các service đang cần (tự bật đúng container DB liên quan)
.\start-services.ps1 -Only auth,course,gateway,web -LowRam

# Chạy lại nhanh khi KHÔNG sửa lms-common
.\start-services.ps1 -SkipCommonBuild

# Chỉ bật hạ tầng Docker (phù hợp khi bạn muốn tự Run/Debug Java trong IntelliJ)
.\start-services.ps1 -InfraOnly

# Chạy ẩn dưới nền (ghi log vào thư mục logs\)
.\start-services.ps1 -Background
```

---

## 2. Mẹo test chung Full E2E & Mobile cho máy 8 GB (qua Wi-Fi / LAN)

Khi Thanh cần kiểm thử **đủ cả 9 service** (gồm Community, Notification, AI Recommendation) hoặc test **Web + Mobile đồng thời** mà không muốn máy 8 GB quá tải:
1. Máy **16 GB** (Bạn hoặc Phi) mở **`start-services.bat`** để chạy Full Backend, rồi kiểm tra IP LAN bằng lệnh `ipconfig` (ví dụ: `192.168.1.15`) và cho phép Windows Firewall (mạng Private) mở cổng `8080`, `8087`, `9000`.
2. Máy **8 GB** (Thanh) **không cần bật Docker hay bất kỳ Java service nào**, chỉ chạy mỗi Frontend hoặc Mobile trỏ tới IP máy kia:
   - **Chỉ mở Web trên máy Thanh:**
     ```powershell
     cd d:\material\Phat_Trien_Phan_Mem_HuongDV\brainzone-web
     $env:VITE_API_GATEWAY_URL = "http://192.168.1.15:8080"
     $env:VITE_RECOMMENDATION_SERVICE_URL = "http://192.168.1.15:8087"
     npm run dev
     ```
   - **Chỉ mở Mobile trên máy Thanh:** dùng lệnh mục 3B bên dưới với IP `192.168.1.15`.

---

## 3. Chạy kèm Mobile Client (`brainzone-mobile`) không xung đột cổng

> **Lưu ý quan trọng về cổng:** `auth-service` đang chạy trên cổng **`8081`**, trùng với cổng mặc định của Expo Metro Bundler. Vì vậy **luôn chạy Expo bằng cờ `--port 8089`**.

Mở PowerShell trong thư mục `brainzone-mobile`:

### A. Chạy trên Android Emulator (cùng máy)
```powershell
npm install
$env:EXPO_PUBLIC_USE_MOCK = "false"
npx expo start --port 8089 --android
```
*(Mặc định `brainzone-mobile/src/config/env.ts` tự trỏ Android Emulator về `http://10.0.2.2:8080` cho Gateway và `http://10.0.2.2:9000` cho MinIO).*

### B. Chạy trên Điện thoại thật (qua Expo Go, chung mạng Wi-Fi)
1. Kiểm tra IP LAN máy đang chạy backend bằng lệnh `ipconfig` (ví dụ: `192.168.1.15`).
2. Chạy lệnh sau (thay đúng IP LAN):
```powershell
$env:EXPO_PUBLIC_USE_MOCK = "false"
$env:EXPO_PUBLIC_API_GATEWAY_URL = "http://192.168.1.15:8080"
$env:EXPO_PUBLIC_MINIO_PUBLIC_URL = "http://192.168.1.15:9000"
npx expo start --port 8089
```
3. Quét mã QR bằng ứng dụng **Expo Go** trên điện thoại.

---

## 4. Bảng tổng hợp địa chỉ truy cập & Kiểm tra hệ thống

Chờ khoảng 30–60 giây để các Spring Boot services khởi động xong, sau đó kiểm tra:

| Thành phần | Địa chỉ truy cập | Ghi chú / Mục đích |
| :--- | :--- | :--- |
| **BrainZone Web (Frontend)** | `http://localhost:5173` | Ứng dụng Web chính (Guest, Student, Instructor, Admin) |
| **API Gateway** | `http://localhost:8080` | Cổng vào duy nhất cho Web & Mobile |
| **Gateway Health Check** | `http://localhost:8080/actuator/health` | Kiểm tra nhanh trạng thái `UP` của Gateway |
| **AI Recommendation Docs** | `http://localhost:8087/docs` | Swagger UI của AI Service (`recommendation-service` / `ai-service`) |
| **Mailpit Web UI (Email/OTP)** | `http://localhost:8025` | Xem email kích hoạt tài khoản & mã OTP (SMTP `:1025`) |
| **RabbitMQ Management UI** | `http://localhost:15672` | User: `lms_rabbit_admin` / Pass: `lms_rabbit_secure_pass_2026` |
| **MinIO Console (S3)** | `http://localhost:9001` | Quản lý video VOD, tài liệu PDF & chứng chỉ (API `:9000`) |
| **6 Backend Services** | `:8081` .. `:8086` | Auth (`8081`), Course (`8082`), Enrollment (`8083`), Assessment (`8084`), Community (`8085`), Notification (`8086`) |
| **6 PostgreSQL 16 (Host dev)** | `:5432` .. `:5437` | Auth (`5432`), Course (`5433`), Community (`5434`), Enrollment (`5435`), Assessment (`5436`), Notification (`5437`) |

**Lệnh kiểm tra nhanh trong PowerShell:**
```powershell
Invoke-RestMethod http://localhost:8080/actuator/health
Invoke-RestMethod http://localhost:8087/health
```

---

## 5. Dừng toàn bộ hệ thống chỉ với 1 Click

### Cách 1: Double-click trực tiếp (Khuyên dùng)
Double-click **`stop-services.bat`** (ở thư mục gốc hoặc `lms-infrastructure\local-dev\`):
1. Tự tìm và dừng sạch toàn bộ tiến trình trên các cổng `5173`, `8080`–`8087` (gồm cả tiến trình cha `mvn` / `uvicorn`).
2. Hỏi bạn: *"Bạn có muốn tắt luôn Hạ tầng Docker không? (y/N)"*
   - Bấm **`N`** (hoặc Enter): giữ lại Docker để lần sau bật lại nhanh hơn.
   - Bấm **`y`**: tắt luôn Mailpit và toàn bộ Docker Compose (dữ liệu trong Docker Volumes vẫn được giữ nguyên).

### Cách 2: Tắt một phát cả App lẫn Docker không cần hỏi
```powershell
.\stop-services.ps1 -IncludeDocker
```
*(Nếu đang mở Expo Mobile, bấm `Ctrl + C` trong cửa sổ terminal của `brainzone-mobile`).*

---

## 6. Dự phòng: Chạy thủ công từng phần (khi debug bằng IntelliJ / VS Code)

Nếu muốn tự đặt breakpoint debug 1–2 service trong IntelliJ thay vì chạy qua script:
1. Bật hạ tầng Docker: `.\start-services.ps1 -InfraOnly` (hoặc chạy `docker compose -f docker-compose.yml -f docker-compose.override.yml up -d` trong `lms-infrastructure`).
2. Cài thư viện chung (nếu mới clone hoặc mới sửa `lms-common`): vào `lms-common` chạy `mvn install -DskipTests`.
3. Chạy các service khác bằng `-Only` (ví dụ `.\start-services.ps1 -Only auth,course,gateway,web -SkipCommonBuild`), còn riêng service bạn đang debug thì mở trong IntelliJ và chạy với biến môi trường DB/Redis/RabbitMQ lấy từ `start-services.ps1`.
4. Với AI Service (nếu chạy tay): vào `ai-service` (hoặc `recommendation-service`) chạy:
   ```powershell
   pip install -r requirements.txt
   uvicorn app.main:app --host 0.0.0.0 --port 8087
   ```

---

## 7. Xử lý nhanh các lỗi thường gặp trên máy teammate

- **Lỗi `Bind for 127.0.0.1:6379 failed: port is already allocated`:** Do máy đang giữ bản `lms-infrastructure\docker-compose.override.yml` cũ có khai báo trùng `redis:`. Chỉ cần xóa file `docker-compose.override.yml` rồi chạy lại `start-services.bat` (hoặc `git pull` `lms-infrastructure` mới nhất — script cũng tự phát hiện và tạo lại).
- **Lỗi `Maven dang dung Java 17` / không biên dịch được Java:** Cài **JDK 21+**, cập nhật biến môi trường `JAVA_HOME` trỏ tới thư mục JDK 21+ và mở lại cửa sổ terminal mới, sau đó chạy `check-env.bat` xác nhận `[OK]`.
- **Lỗi không bật được `postgres_auth` trên cổng `5432`:** Máy có cài sẵn PostgreSQL trên Windows đang chiếm cổng `5432`. Mở **Services (`services.msc`)**, tìm dịch vụ `postgresql-x64-...` và bấm **Stop** rồi chạy lại script.
- **Lỗi `password authentication failed` khi Spring Boot kết nối DB:** Do máy từng tạo Docker volume cũ với mật khẩu `.env` khác mặc định. Nếu không cần giữ dữ liệu cũ, chạy `docker compose down -v` trong `lms-infrastructure` để tạo lại volume sạch đúng mật khẩu chuẩn.
- **Một service Java tự tắt ngay khi mở:** Kiểm tra log trong tab của service đó; thường do vừa sửa `lms-common` mà chạy `-SkipCommonBuild` $\rightarrow$ chạy lại không có `-SkipCommonBuild`.
- **Khối Gợi ý khóa học hiện chấm vàng `fallback`:** Tab AI (`:8087`) chưa bật (bình thường nếu đang chạy chế độ 8 GB `start-services-8gb.bat`). Nếu cần bật AI, chạy `.\start-services.ps1 -Only ai -SkipCommonBuild`.
