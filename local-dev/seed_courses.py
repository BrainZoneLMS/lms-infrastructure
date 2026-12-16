#!/usr/bin/env python3
"""
BrainZone LMS — Reusable Course & Video Seeder (API Gateway workflow)
=====================================================================
Tự động seed 6 khóa học chuẩn (kèm chương mục, bài giảng Video/Reading,
Free Preview) thông qua API Gateway (http://localhost:8080) để kích hoạt
đầy đủ nghiệp vụ thật (BCrypt, MinIO presigned/confirm, Outbox + RabbitMQ,
Redis cache eviction, Submit Review -> Admin Approve).

Tận dụng 100% các video mẫu đã có:
  - 5 video có sẵn trên MinIO: lms-media/seed-videos/01..05_*.mp4
  - 5 video có sẵn trong sample_videos_manual/06..10_*.mp4 (tự upload lên MinIO)
  - Tự động fallback sang link YouTube chuẩn nếu chạy trên máy chưa có file .mp4.

Không cần cài thêm thư viện ngoài (chỉ dùng Python 3 standard library).

Cách dùng:
  python seed_courses.py                 # Seed đầy đủ và duyệt PUBLISHED
  python seed_courses.py --dry-run       # Xem trước kế hoạch seed, không gọi API
  python seed_courses.py --keep-draft    # Tạo khóa học nhưng giữ ở trạng thái DRAFT
  python seed_courses.py --youtube-only  # Luôn gắn link YouTube (không dùng MinIO)
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


# ---------------------------------------------------------------------------
# Workspace & .env helpers
# ---------------------------------------------------------------------------

def resolve_workspace_root(start: Path) -> Path:
    curr = start.resolve()
    for _ in range(5):
        if (curr / "lms-infrastructure" / "docker-compose.yml").exists():
            return curr
        if curr.parent == curr:
            break
        curr = curr.parent
    return start.resolve()


def load_dotenv(path: Path) -> Dict[str, str]:
    env: Dict[str, str] = {}
    if not path.exists():
        return env
    for raw in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k, v = k.strip(), v.strip()
        if len(v) >= 2 and ((v[0] == '"' and v[-1] == '"') or (v[0] == "'" and v[-1] == "'")):
            v = v[1:-1]
        env[k] = v
    return env


# ---------------------------------------------------------------------------
# Seed catalog (aligned with V2__seed_categories.sql & existing 10 videos)
# ---------------------------------------------------------------------------

FALLBACK_CATEGORIES = [
    ("Backend Engineering", "backend-engineering", "Phát triển hệ thống máy chủ, RESTful API và Microservices.", "dns", 1),
    ("Frontend Development", "frontend-development", "Xây dựng giao diện web hiện đại với React và Tailwind CSS.", "web", 2),
    ("Cơ sở dữ liệu", "co-so-du-lieu", "Thiết kế CSDL quan hệ, tối ưu truy vấn SQL và Redis.", "storage", 3),
    ("Trí tuệ nhân tạo", "tri-tue-nhan-tao", "Học máy, khoa học dữ liệu và hệ thống gợi ý thông minh.", "psychology", 4),
    ("DevOps & Hạ tầng", "devops-ha-tang", "Docker, Kubernetes, CI/CD và vận hành hệ thống phân tán.", "cloud_sync", 5),
]

SEED_COURSES: List[Dict[str, Any]] = [
    {
        "title": "Java Core 21 & Lập trình Hướng đối tượng Thực chiến",
        "category_slugs": ["java-spring-boot", "backend-engineering"],
        "level": "BEGINNER",
        "learningMode": "FREE",
        "price": 0,
        "isFree": True,
        "estimatedDurationHours": 20,
        "thumbnailUrl": "https://picsum.photos/seed/brainzone-java21/800/450",
        "trailerVideoUrl": "https://www.youtube.com/watch?v=IcYpk-Kf4Fo",
        "shortDescription": "Nền tảng Java 21, OOP, Collections, Stream API và bước đầu xây dựng REST API với Spring Boot.",
        "description": "Khóa học giúp học viên làm chủ tư duy lập trình hướng đối tượng trên Java 21, hiểu sâu 4 tính chất OOP, nguyên lý SOLID và áp dụng ngay vào dự án Spring Boot đầu tiên.",
        "whatYouWillLearn": [
            "Nắm vững 4 tính chất OOP và áp dụng chuẩn trong Java 21",
            "Sử dụng thành thạo Collections, Generics và Stream API",
            "Khởi tạo và chạy RESTful API đầu tiên với Spring Boot",
        ],
        "skillsGained": ["Java 21", "OOP", "Collections", "Spring Boot"],
        "toolsUsed": ["IntelliJ IDEA", "JDK 21", "Maven", "Git"],
        "prerequisites": ["Tư duy lập trình cơ bản"],
        "chapters": [
            {
                "title": "Chương 1: Nền tảng OOP trong Java 21",
                "description": "Các khái niệm cốt lõi về lớp, đối tượng, đóng gói, kế thừa và đa hình.",
                "lessons": [
                    {
                        "title": "Lập trình Hướng đối tượng (OOP Java) trong 8 phút",
                        "lessonType": "VIDEO",
                        "isFreePreview": True,
                        "minioKey": "seed-videos/01_java_oop_co_ban.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=IcYpk-Kf4Fo",
                        "durationSeconds": 513,
                    },
                    {
                        "title": "Tóm tắt 4 tính chất OOP & nguyên lý SOLID",
                        "lessonType": "READING",
                        "isFreePreview": True,
                        "readingEstimatedMinutes": 10,
                        "readingContent": (
                            "# 4 Tính chất cốt lõi của OOP\n\n"
                            "1. **Encapsulation (Đóng gói):** Che giấu trạng thái nội bộ bằng `private` và truy cập qua phương thức kiểm soát.\n"
                            "2. **Inheritance (Kế thừa):** Tái sử dụng hành vi chung và mở rộng theo quan hệ *is-a*.\n"
                            "3. **Polymorphism (Đa hình):** Một giao diện thống nhất cho nhiều cài đặt cụ thể lúc runtime.\n"
                            "4. **Abstraction (Trừu tượng):** Tập trung vào hợp đồng (`interface` / `abstract class`) thay vì chi tiết triển khai.\n"
                        ),
                    },
                ],
            },
            {
                "title": "Chương 2: Xây dựng REST API với Spring Boot",
                "description": "Tổng quan kiến trúc Spring Boot, IoC Container và luồng xử lý HTTP request.",
                "lessons": [
                    {
                        "title": "Spring Boot là gì? Hiểu nhanh trong 5 phút",
                        "lessonType": "VIDEO",
                        "isFreePreview": False,
                        "minioKey": "seed-videos/02_spring_boot_api.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=J8OV0o4LrbU",
                        "durationSeconds": 187,
                    },
                ],
            },
        ],
    },
    {
        "title": "Spring Boot & Kiến trúc Microservices Thực chiến",
        "category_slugs": ["nodejs-microservices", "backend-engineering"],
        "level": "INTERMEDIATE",
        "learningMode": "SEQUENTIAL",
        "price": 690000,
        "isFree": False,
        "estimatedDurationHours": 24,
        "thumbnailUrl": "https://picsum.photos/seed/brainzone-microservices/800/450",
        "trailerVideoUrl": "https://www.youtube.com/watch?v=xufLxAMWcvQ",
        "shortDescription": "Thiết kế hệ thống phân tán với Spring Cloud Gateway, Event-Driven Architecture (Kafka/RabbitMQ) và JWT Security.",
        "description": "Đi sâu vào 9 thành phần cốt lõi của hệ thống Microservices thực tế: API Gateway, Database-per-service, Outbox Pattern, Message Broker bất đồng bộ và xác thực bảo mật với JWT.",
        "whatYouWillLearn": [
            "Thiết kế kiến trúc Microservices tách biệt miền nghiệp vụ",
            "Áp dụng giao tiếp bất đồng bộ hướng sự kiện (Event-Driven)",
            "Triển khai xác thực và phân quyền tập trung với JWT & API Gateway",
        ],
        "skillsGained": ["Microservices", "Spring Cloud Gateway", "Event-Driven", "JWT"],
        "toolsUsed": ["Spring Boot", "RabbitMQ", "Apache Kafka", "Docker"],
        "prerequisites": ["Java Core", "REST API cơ bản", "SQL cơ bản"],
        "chapters": [
            {
                "title": "Chương 1: Tổng quan Kiến trúc Microservices & Event-Driven",
                "description": "Các thành phần cốt lõi giúp hệ thống phân tán vận hành ổn định ở quy mô lớn.",
                "lessons": [
                    {
                        "title": "9 thành phần cốt lõi của hệ thống Microservices",
                        "lessonType": "VIDEO",
                        "isFreePreview": True,
                        "localFile": "sample_videos_manual/07_microservices_kien_truc.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=xufLxAMWcvQ",
                        "durationSeconds": 323,
                    },
                    {
                        "title": "Kiến trúc hướng sự kiện với Apache Kafka 101",
                        "lessonType": "VIDEO",
                        "isFreePreview": False,
                        "localFile": "sample_videos_manual/08_apache_kafka_eda.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=7za7OsKD9sk",
                        "durationSeconds": 313,
                    },
                ],
            },
            {
                "title": "Chương 2: Xác thực & Bảo mật với JWT",
                "description": "Cơ chế ký số Access/Refresh Token, Token Blacklist trên Redis và kiểm soát vai trò RBAC.",
                "lessons": [
                    {
                        "title": "JWT là gì? Hiểu JSON Web Token từ A–Z",
                        "lessonType": "VIDEO",
                        "isFreePreview": False,
                        "localFile": "sample_videos_manual/10_jwt_authentication.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=5MLGzKTUCZc",
                        "durationSeconds": 385,
                    },
                    {
                        "title": "Ghi chú kiến trúc API Gateway & Zero-Trust Auth",
                        "lessonType": "READING",
                        "isFreePreview": False,
                        "readingEstimatedMinutes": 12,
                        "readingContent": (
                            "# Luồng xác thực qua API Gateway\n\n"
                            "- Client gửi `Authorization: Bearer <accessToken>` tới API Gateway.\n"
                            "- Gateway xác minh chữ ký HMAC-SHA256, kiểm tra hạn dùng và Token Blacklist trên Redis.\n"
                            "- Các header nội bộ (`X-User-Id`, `X-User-Roles`) được gắn sau khi xác thực thành công.\n"
                        ),
                    },
                ],
            },
        ],
    },
    {
        "title": "PostgreSQL 16 & Redis: Thiết kế CSDL & Tối ưu Truy vấn",
        "category_slugs": ["postgresql-sql-tuning", "co-so-du-lieu"],
        "level": "INTERMEDIATE",
        "learningMode": "FREE",
        "price": 0,
        "isFree": True,
        "estimatedDurationHours": 16,
        "thumbnailUrl": "https://picsum.photos/seed/brainzone-postgres/800/450",
        "trailerVideoUrl": "https://www.youtube.com/watch?v=zzZHU0rkE-4",
        "shortDescription": "Thiết kế lược đồ chuẩn hóa, Indexing B-Tree/GIN, Flyway Migration và chiến lược Cache-Aside với Redis 7.",
        "description": "Học cách thiết kế cơ sở dữ liệu PostgreSQL 16 chuẩn production, đọc hiểu EXPLAIN ANALYZE và kết hợp Redis Cache-Aside để giảm tải truy vấn đọc cho hệ thống web.",
        "whatYouWillLearn": [
            "Thiết kế bảng, khóa ngoại, ràng buộc và quản lý phiên bản bằng Flyway",
            "Tối ưu hiệu năng truy vấn với Index phù hợp",
            "Áp dụng Redis Cache-Aside và quản lý TTL/Invalidation an toàn",
        ],
        "skillsGained": ["PostgreSQL 16", "SQL Tuning", "Flyway", "Redis Cache-Aside"],
        "toolsUsed": ["PostgreSQL 16", "Redis 7", "DBeaver", "Flyway"],
        "prerequisites": ["SQL cơ bản"],
        "chapters": [
            {
                "title": "Chương 1: Nền tảng PostgreSQL 16 & Thiết kế Schema",
                "description": "Tổng quan kiến trúc PostgreSQL, MVCC và quản lý migration.",
                "lessons": [
                    {
                        "title": "PostgreSQL là gì? Giải thích trực quan",
                        "lessonType": "VIDEO",
                        "isFreePreview": True,
                        "minioKey": "seed-videos/03_postgresql_sql.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=zzZHU0rkE-4",
                        "durationSeconds": 292,
                    },
                    {
                        "title": "Checklist Indexing & Optimistic Locking trong PostgreSQL",
                        "lessonType": "READING",
                        "isFreePreview": False,
                        "readingEstimatedMinutes": 10,
                        "readingContent": (
                            "# Checklist Tối ưu PostgreSQL 16\n\n"
                            "1. Đặt Composite Index theo thứ tự cột lọc có độ chọn lọc cao.\n"
                            "2. Dùng `pg_trgm` kết hợp GIN Index cho tìm kiếm mờ (`ILIKE`).\n"
                            "3. Dùng cột `version` (Optimistic Locking) để chống Lost Update khi cập nhật đồng thời.\n"
                        ),
                    },
                ],
            },
            {
                "title": "Chương 2: Tăng tốc hệ thống với Redis Caching",
                "description": "Giảm tải truy vấn CSDL với mô hình Cache-Aside và cơ chế xóa cache khi ghi.",
                "lessons": [
                    {
                        "title": "Thủ thuật Cache-Aside với Redis giảm 98% query vào Database",
                        "lessonType": "VIDEO",
                        "isFreePreview": False,
                        "localFile": "sample_videos_manual/09_redis_caching.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=Wxzfahz5Jqs",
                        "durationSeconds": 627,
                    },
                ],
            },
        ],
    },
    {
        "title": "Docker Compose & Triển khai Hệ thống Phân tán",
        "category_slugs": ["docker-kubernetes", "devops-ha-tang"],
        "level": "BEGINNER",
        "learningMode": "FREE",
        "price": 0,
        "isFree": True,
        "estimatedDurationHours": 14,
        "thumbnailUrl": "https://picsum.photos/seed/brainzone-docker/800/450",
        "trailerVideoUrl": "https://www.youtube.com/watch?v=KbOg_goFynk",
        "shortDescription": "Container hóa microservices, phân vùng mạng ba tầng Zero-Trust, quản lý Volume và Healthcheck.",
        "description": "Khóa học thực hành đóng gói dịch vụ với Docker, viết Docker Compose đa container cho PostgreSQL, Redis, RabbitMQ, MinIO kèm cơ chế kiểm tra sức khỏe tự động.",
        "whatYouWillLearn": [
            "Hiểu rõ Image, Container, Network và Persistent Volume trong Docker",
            "Tổ chức mạng 3 tầng (Edge, App, Data nội bộ) đảm bảo cô lập CSDL",
            "Viết Healthcheck và kịch bản khởi tạo tự động cho hạ tầng local",
        ],
        "skillsGained": ["Docker", "Docker Compose", "Zero-Trust Networking", "DevOps"],
        "toolsUsed": ["Docker Desktop", "Docker Compose", "MinIO", "Linux"],
        "prerequisites": ["Làm quen dòng lệnh cơ bản"],
        "chapters": [
            {
                "title": "Chương 1: Container hóa ứng dụng với Docker",
                "description": "Nền tảng về container và cách đóng gói dịch vụ gọn nhẹ.",
                "lessons": [
                    {
                        "title": "Docker là gì? Giải thích đơn giản cho người mới bắt đầu",
                        "lessonType": "VIDEO",
                        "isFreePreview": True,
                        "minioKey": "seed-videos/04_docker_container.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=KbOg_goFynk",
                        "durationSeconds": 396,
                    },
                    {
                        "title": "Phân vùng mạng 3 tầng Zero-Trust trong Docker Compose",
                        "lessonType": "READING",
                        "isFreePreview": False,
                        "readingEstimatedMinutes": 8,
                        "readingContent": (
                            "# Phân vùng mạng 3 tầng\n\n"
                            "- **lms-edge-net:** Tiếp nhận kết nối từ Host / Client.\n"
                            "- **lms-app-net:** Giao tiếp nội bộ giữa các microservice, Redis và RabbitMQ.\n"
                            "- **lms-data-net (`internal: true`):** Cô lập hoàn toàn các container PostgreSQL khỏi Internet.\n"
                        ),
                    },
                ],
            },
        ],
    },
    {
        "title": "React 19 & Kiến trúc Frontend Đa nền tảng",
        "category_slugs": ["react-typescript", "frontend-development"],
        "level": "INTERMEDIATE",
        "learningMode": "FREE",
        "price": 540000,
        "isFree": False,
        "estimatedDurationHours": 20,
        "thumbnailUrl": "https://picsum.photos/seed/brainzone-react/800/450",
        "trailerVideoUrl": "https://www.youtube.com/watch?v=aG6Maqutxxw",
        "shortDescription": "Phát triển ứng dụng SPA với React 19, Vite, Tailwind CSS, Axios Interceptor và quản lý phiên JWT.",
        "description": "Hướng dẫn tổ chức dự án Frontend thực tế cho nền tảng học trực tuyến: phân tách API Client theo microservice, tự động refresh token, tải video VOD qua Pre-signed URL và tối ưu UI.",
        "whatYouWillLearn": [
            "Tư duy chia nhỏ Component tái sử dụng trong React 19",
            "Tích hợp REST API qua Axios Interceptor kèm cơ chế tự động làm mới JWT",
            "Thiết kế giao diện đáp ứng đa màn hình với Tailwind CSS",
        ],
        "skillsGained": ["React 19", "Vite", "Tailwind CSS", "REST Integration"],
        "toolsUsed": ["VS Code", "Node.js", "Vite", "Axios"],
        "prerequisites": ["HTML", "CSS", "JavaScript ES6"],
        "chapters": [
            {
                "title": "Chương 1: Khởi đầu với React & Tư duy Component",
                "description": "Hiểu Virtual DOM, State, Props và cấu trúc dự án SPA hiện đại.",
                "lessons": [
                    {
                        "title": "ReactJS 01 — React là gì?",
                        "lessonType": "VIDEO",
                        "isFreePreview": True,
                        "minioKey": "seed-videos/05_reactjs_co_ban.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=aG6Maqutxxw",
                        "durationSeconds": 316,
                    },
                    {
                        "title": "Cấu trúc Axios Interceptor & Protected Routes",
                        "lessonType": "READING",
                        "isFreePreview": False,
                        "readingEstimatedMinutes": 10,
                        "readingContent": (
                            "# Quản lý phiên đăng nhập trên Frontend\n\n"
                            "- Gắn tự động `Authorization: Bearer <token>` trong Request Interceptor.\n"
                            "- Khi nhận HTTP `401`, hàng đợi request chờ gọi `/api/v1/auth/refresh-token` rồi phát lại tự động.\n"
                            "- Bảo vệ route theo vai trò (`ROLE_STUDENT`, `ROLE_INSTRUCTOR`, `ROLE_ADMIN`).\n"
                        ),
                    },
                ],
            },
        ],
    },
    {
        "title": "Học máy Ứng dụng với Python và Hệ thống Gợi ý",
        "category_slugs": ["machine-learning-python", "tri-tue-nhan-tao"],
        "level": "BEGINNER",
        "learningMode": "FREE",
        "price": 0,
        "isFree": True,
        "estimatedDurationHours": 18,
        "thumbnailUrl": "https://picsum.photos/seed/brainzone-ml/800/450",
        "trailerVideoUrl": "https://www.youtube.com/watch?v=2rrr0h331hs",
        "shortDescription": "Xây dựng pipeline học máy với Python, Scikit-learn, TF-IDF, Implicit ALS và đánh giá Precision@K / NDCG@K.",
        "description": "Khóa học cầu nối giữa lý thuyết Học máy và triển khai thực tế: từ biểu diễn văn bản TF-IDF, lọc cộng tác phản hồi ngầm (Implicit Feedback ALS) đến triển khai API gợi ý cá nhân hóa bằng FastAPI.",
        "whatYouWillLearn": [
            "Phân biệt Học có giám sát, Không giám sát và Hệ thống Gợi ý lai (Hybrid)",
            "Cài đặt Content-Based (TF-IDF + Cosine) và Implicit ALS bằng Python",
            "Đánh giá chất lượng xếp hạng bằng Precision@K, Recall@K và NDCG@K",
        ],
        "skillsGained": ["Python", "Scikit-learn", "TF-IDF", "Recommender Systems"],
        "toolsUsed": ["Python 3", "FastAPI", "NumPy", "Scikit-learn"],
        "prerequisites": ["Python cơ bản", "Xác suất thống kê cơ bản"],
        "chapters": [
            {
                "title": "Chương 1: Nhập môn Machine Learning & Hệ gợi ý Lai",
                "description": "Cách máy tính học quy luật từ dữ liệu tương tác thay vì viết luật cứng.",
                "lessons": [
                    {
                        "title": "Machine Learning là gì? Học từ dữ liệu thay vì viết code",
                        "lessonType": "VIDEO",
                        "isFreePreview": True,
                        "localFile": "sample_videos_manual/06_machine_learning_python.mp4",
                        "youtubeUrl": "https://www.youtube.com/watch?v=2rrr0h331hs",
                        "durationSeconds": 235,
                    },
                    {
                        "title": "Kiến trúc Hybrid Recommender (TF-IDF + Implicit ALS)",
                        "lessonType": "READING",
                        "isFreePreview": False,
                        "readingEstimatedMinutes": 15,
                        "readingContent": (
                            "# Mô hình Gợi ý Lai trên BrainZone LMS\n\n"
                            "- **User Cold-Start (`n_u = 0`):** Dùng điểm phổ biến hiệu chỉnh Bayes hoặc chủ đề onboarding.\n"
                            "- **Item Cold-Start:** Xếp hạng bằng độ tương đồng nội dung TF-IDF + Cosine.\n"
                            "- **Người dùng đã có lịch sử (`n_u > 0`):** Kết hợp trọng số động `alpha(n_u) = n_u / (n_u + tau)` giữa Implicit ALS và Content-Based.\n"
                        ),
                    },
                ],
            },
        ],
    },
]


# ---------------------------------------------------------------------------
# HTTP & Docker helpers
# ---------------------------------------------------------------------------

class ApiError(RuntimeError):
    def __init__(self, status: int, body: str, url: str):
        super().__init__(f"HTTP {status} at {url}: {body}")
        self.status = status
        self.body = body
        self.url = url


def decode_jwt_claims(token: str) -> Dict[str, Any]:
    try:
        parts = token.split(".")
        if len(parts) < 2:
            return {}
        payload_b64 = parts[1]
        payload_b64 += "=" * (-len(payload_b64) % 4)
        return json.loads(base64.urlsafe_b64decode(payload_b64.encode("ascii")).decode("utf-8"))
    except Exception:
        return {}


def build_auth_headers(token: Optional[str]) -> Dict[str, str]:
    if not token:
        return {}
    headers = {"Authorization": f"Bearer {token}"}
    claims = decode_jwt_claims(token)
    user_id = claims.get("userId") or claims.get("user_id") or claims.get("sub")
    if user_id:
        headers["X-User-Id"] = str(user_id)
    roles = claims.get("roles") or claims.get("authorities") or claims.get("role")
    if isinstance(roles, list):
        headers["X-User-Roles"] = ",".join(str(r) for r in roles if r)
    elif isinstance(roles, str) and roles.strip():
        headers["X-User-Roles"] = roles.strip()
    return headers


def http_json(
    method: str,
    url: str,
    payload: Optional[Dict[str, Any]] = None,
    token: Optional[str] = None,
    extra_headers: Optional[Dict[str, str]] = None,
    timeout: int = 30,
) -> Any:
    headers = {"Accept": "application/json"}
    data = None
    if payload is not None:
        headers["Content-Type"] = "application/json; charset=utf-8"
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    if token:
        headers.update(build_auth_headers(token))
    if extra_headers:
        headers.update(extra_headers)

    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8", errors="replace").strip()
            if not raw:
                return None
            parsed = json.loads(raw)
            if isinstance(parsed, dict) and "data" in parsed and set(parsed.keys()) <= {"success", "status", "message", "data", "timestamp", "error", "code"}:
                return parsed["data"]
            return parsed
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        raise ApiError(exc.code, body, url) from exc


def http_put_file(url: str, file_path: Path, content_type: str = "video/mp4", timeout: int = 120) -> None:
    target_url = url.replace("http://minio:9000", "http://localhost:9000")
    data = file_path.read_bytes()
    req = urllib.request.Request(
        target_url,
        data=data,
        headers={
            "Content-Type": content_type,
            "Content-Length": str(len(data)),
        },
        method="PUT",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            resp.read()
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        raise ApiError(exc.code, body, target_url) from exc


def run_cmd(cmd: List[str], stdin_text: Optional[str] = None) -> Tuple[int, str, str]:
    proc = subprocess.run(
        cmd,
        input=stdin_text,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()


def redis_get_otp(redis_pass: str, otp_type: str, email: str) -> Optional[str]:
    key = f"otp:{otp_type}:{email.lower()}"
    rc, out, _ = run_cmd(["docker", "exec", "-e", f"REDISCLI_AUTH={redis_pass}", "redis", "redis-cli", "--raw", "GET", key])
    if rc == 0 and out.strip():
        return out.strip()
    return None


def redis_clear_cooldown(redis_pass: str, otp_type: str, email: str) -> None:
    key = f"otp:cooldown:{otp_type}:{email.lower()}"
    run_cmd(["docker", "exec", "-e", f"REDISCLI_AUTH={redis_pass}", "redis", "redis-cli", "DEL", key])


def promote_user_role(auth_db_user: str, auth_db_name: str, email: str, role_code: str) -> None:
    safe_email = email.replace("'", "''")
    safe_role = role_code.replace("'", "''")
    sql = (
        f"UPDATE user_roles "
        f"SET role_id = (SELECT role_id FROM roles WHERE code = '{safe_role}') "
        f"WHERE user_id = (SELECT user_id FROM users WHERE email = '{safe_email}');"
    )
    rc, _, err = run_cmd(
        ["docker", "exec", "-i", "postgres_auth", "psql", "-U", auth_db_user, "-d", auth_db_name, "-v", "ON_ERROR_STOP=1"],
        stdin_text=sql,
    )
    if rc != 0:
        raise RuntimeError(f"Không thể nâng quyền {role_code} cho {email}: {err}")


def ensure_account_and_login(
    gateway: str,
    redis_pass: str,
    auth_db_user: str,
    auth_db_name: str,
    email: str,
    password: str,
    full_name: str,
    role_code: str,
) -> str:
    # 1. Try registering (ignore 409/400 if account already exists)
    try:
        redis_clear_cooldown(redis_pass, "REGISTER", email)
        http_json(
            "POST",
            f"{gateway}/api/v1/auth/register",
            {
                "fullName": full_name,
                "userName": full_name,
                "email": email,
                "password": password,
                "confirmPassword": password,
            },
        )
        otp = redis_get_otp(redis_pass, "REGISTER", email)
        if not otp:
            raise RuntimeError(f"Không lấy được OTP REGISTER từ Redis cho {email}")
        http_json(
            "POST",
            f"{gateway}/api/v1/auth/verify-otp",
            {"email": email, "otp": otp, "otpType": "REGISTER"},
        )
        print(f"  [AUTH] Đã đăng ký & kích hoạt tài khoản mới: {email}")
    except ApiError as exc:
        if exc.status in (400, 409):
            # Already exists — also check if it still has pending REGISTER OTP
            pending_otp = redis_get_otp(redis_pass, "REGISTER", email)
            if pending_otp:
                try:
                    http_json(
                        "POST",
                        f"{gateway}/api/v1/auth/verify-otp",
                        {"email": email, "otp": pending_otp, "otpType": "REGISTER"},
                    )
                except ApiError:
                    pass
        else:
            raise

    # 2. Ensure target role in auth_db
    if role_code != "ROLE_STUDENT":
        promote_user_role(auth_db_user, auth_db_name, email, role_code)

    # 3. Login (and auto-complete LOGIN_MFA via Redis OTP if required)
    redis_clear_cooldown(redis_pass, "LOGIN_MFA", email)
    login_data = http_json(
        "POST",
        f"{gateway}/api/v1/auth/login",
        {"email": email, "password": password, "authType": "EMAIL_PASSWORD"},
    )
    if isinstance(login_data, dict) and login_data.get("accessToken"):
        return str(login_data["accessToken"])

    if isinstance(login_data, dict) and login_data.get("tokenType") == "MFA_REQUIRED":
        mfa_otp = redis_get_otp(redis_pass, "LOGIN_MFA", email)
        if not mfa_otp:
            raise RuntimeError(f"Không lấy được OTP LOGIN_MFA từ Redis cho {email}")
        verify_res = http_json(
            "POST",
            f"{gateway}/api/v1/auth/verify-otp",
            {"email": email, "otp": mfa_otp, "otpType": "LOGIN_MFA"},
        )
        if isinstance(verify_res, dict):
            nested = verify_res.get("data") if isinstance(verify_res.get("data"), dict) else verify_res
            token = nested.get("accessToken")
            if token:
                return str(token)

    raise RuntimeError(f"Đăng nhập {email} không trả về accessToken: {login_data}")


def flatten_categories(nodes: Any) -> Dict[str, str]:
    slug_to_id: Dict[str, str] = {}
    if not isinstance(nodes, list):
        return slug_to_id
    for node in nodes:
        if not isinstance(node, dict):
            continue
        slug = str(node.get("slug") or "").strip()
        cid = str(node.get("categoryId") or node.get("id") or "").strip()
        if slug and cid:
            slug_to_id[slug] = cid
        children = node.get("children")
        if isinstance(children, list) and children:
            slug_to_id.update(flatten_categories(children))
    return slug_to_id


def ensure_categories(gateway: str, admin_token: str) -> Dict[str, str]:
    tree = http_json("GET", f"{gateway}/api/v1/categories")
    slug_map = flatten_categories(tree)
    if slug_map:
        print(f"[CAT] Đã có sẵn {len(slug_map)} danh mục trong course_db.")
        return slug_map

    print("[CAT] Chưa thấy danh mục (có thể course-service chưa chạy Flyway V2) -> Tạo danh mục gốc qua API...")
    for name, slug, desc, icon, order in FALLBACK_CATEGORIES:
        created = http_json(
            "POST",
            f"{gateway}/api/v1/admin/categories",
            {"name": name, "description": desc, "iconUrl": icon, "sortOrder": order},
            token=admin_token,
        )
        if isinstance(created, dict):
            cid = str(created.get("categoryId") or created.get("id") or "")
            created_slug = str(created.get("slug") or slug)
            if cid:
                slug_map[created_slug] = cid
                slug_map[slug] = cid
    print(f"[CAT] Đã tạo {len(FALLBACK_CATEGORIES)} danh mục gốc.")
    return slug_map


def attach_video(
    gateway: str,
    instructor_token: str,
    lesson_id: str,
    lesson_spec: Dict[str, Any],
    workspace_root: Path,
    youtube_only: bool,
) -> str:
    duration = int(lesson_spec.get("durationSeconds", 300))
    minio_key = lesson_spec.get("minioKey")
    local_rel = lesson_spec.get("localFile")
    youtube_url = lesson_spec.get("youtubeUrl")

    if not youtube_only and minio_key:
        try:
            http_json(
                "POST",
                f"{gateway}/api/v1/instructor/lessons/{lesson_id}/video/confirm",
                {"storageKey": minio_key, "durationSeconds": duration},
                token=instructor_token,
            )
            return f"MINIO (sẵn có: {minio_key})"
        except ApiError as exc:
            print(f"    [WARN] MinIO key '{minio_key}' chưa tồn tại ({exc.status}) -> chuyển fallback.")

    if not youtube_only and local_rel:
        local_path = workspace_root / local_rel
        if local_path.exists():
            size_bytes = local_path.stat().st_size
            upload_info = http_json(
                "POST",
                f"{gateway}/api/v1/instructor/lessons/{lesson_id}/video/upload-url",
                {"fileName": local_path.name, "fileSizeBytes": size_bytes},
                token=instructor_token,
            )
            upload_url = upload_info["uploadUrl"]
            storage_key = upload_info["storageKey"]
            http_put_file(upload_url, local_path, content_type="video/mp4")
            http_json(
                "POST",
                f"{gateway}/api/v1/instructor/lessons/{lesson_id}/video/confirm",
                {"storageKey": storage_key, "durationSeconds": duration},
                token=instructor_token,
            )
            return f"MINIO (đã upload từ {local_rel})"

    if youtube_url:
        http_json(
            "PUT",
            f"{gateway}/api/v1/instructor/lessons/{lesson_id}/video/youtube",
            {"youtubeUrl": youtube_url, "durationSeconds": duration},
            token=instructor_token,
        )
        return f"YOUTUBE ({youtube_url})"

    return "NONE"


def get_existing_course_titles(gateway: str, instructor_token: str) -> Dict[str, str]:
    existing: Dict[str, str] = {}
    for url, token in [
        (f"{gateway}/api/v1/instructor/courses?page=0&size=100", instructor_token),
        (f"{gateway}/api/v1/courses?page=0&size=100", None),
    ]:
        try:
            res = http_json("GET", url, token=token)
            items = res.get("content", []) if isinstance(res, dict) else (res if isinstance(res, list) else [])
            for item in items:
                if isinstance(item, dict) and item.get("title"):
                    existing[str(item["title"]).strip().lower()] = str(item.get("courseId") or item.get("id") or "")
        except ApiError:
            pass
    return existing


def main() -> int:
    parser = argparse.ArgumentParser(description="Seed khóa học & video mẫu cho BrainZone LMS qua API Gateway.")
    parser.add_argument("--gateway", default="http://localhost:8080", help="URL API Gateway (mặc định: http://localhost:8080)")
    parser.add_argument("--dry-run", action="store_true", help="Chỉ in kế hoạch seed, không gọi API hay ghi DB")
    parser.add_argument("--keep-draft", action="store_true", help="Giữ khóa học ở trạng thái DRAFT (không nộp duyệt/approve)")
    parser.add_argument("--youtube-only", action="store_true", help="Luôn dùng link YouTube thay vì MinIO/file local")
    args = parser.parse_args()

    script_dir = Path(__file__).resolve().parent
    workspace_root = resolve_workspace_root(script_dir)
    env_map = load_dotenv(workspace_root / "lms-infrastructure" / ".env")

    redis_pass = env_map.get("REDIS_PASSWORD", "redis_secure_pass_2026")
    auth_db_user = env_map.get("AUTH_DB_USER", "auth_user")
    auth_db_name = env_map.get("AUTH_DB_NAME", "auth_db")
    gateway = args.gateway.rstrip("/")

    print("=" * 70)
    print("       SEED KHÓA HỌC & VIDEO MẪU — BRAINZONE LMS (API GATEWAY)")
    print("=" * 70)
    print(f"Workspace : {workspace_root}")
    print(f"Gateway   : {gateway}")
    print(f"Chế độ    : {'DRY-RUN' if args.dry_run else ('DRAFT' if args.keep_draft else 'PUBLISH (Submit + Approve)')}")

    if args.dry_run:
        print(f"\n[DRY-RUN] Kế hoạch seed {len(SEED_COURSES)} khóa học:")
        for idx, c in enumerate(SEED_COURSES, 1):
            print(f"\n  {idx}. {c['title']} ({c['level']}, {'Miễn phí' if c['isFree'] else str(c['price']) + 'đ'})")
            print(f"     Danh mục ưu tiên: {' -> '.join(c['category_slugs'])}")
            for ch in c["chapters"]:
                print(f"     - {ch['title']}")
                for ls in ch["lessons"]:
                    if ls["lessonType"] == "VIDEO":
                        if args.youtube_only:
                            src = f"YOUTUBE: {ls['youtubeUrl']}"
                        elif ls.get("minioKey"):
                            src = f"MINIO sẵn có: {ls['minioKey']} (fallback YT)"
                        elif ls.get("localFile"):
                            exists = (workspace_root / ls["localFile"]).exists()
                            src = f"LOCAL->MINIO: {ls['localFile']} ({'CÓ FILE' if exists else 'KHÔNG THẤY -> YT'})"
                        else:
                            src = f"YOUTUBE: {ls.get('youtubeUrl')}"
                        preview = " [Free Preview]" if ls.get("isFreePreview") else ""
                        print(f"         * [VIDEO]{preview} {ls['title']} ({ls['durationSeconds']}s) -> {src}")
                    else:
                        print(f"         * [READING] {ls['title']} ({ls.get('readingEstimatedMinutes', 10)}p)")
        print("\n[DONE] Dry-run hoàn tất (chưa gọi API hay ghi dữ liệu).")
        return 0

    # 1. Check Gateway + course-service availability (không dùng /actuator/health tổng vì có thể trả 503 khi chạy profile nhẹ tắt vài service)
    try:
        http_json("GET", f"{gateway}/api/v1/categories", timeout=8)
    except Exception as exc:
        print(f"[ERROR] Không kết nối được API Gateway / course-service tại {gateway}: {exc}", file=sys.stderr)
        print("        Hãy khởi động hệ thống trước (start-services-ka.bat hoặc start-services.bat).", file=sys.stderr)
        return 1

    # 2. Ensure Instructor & Admin accounts and login
    print("\n[1/3] Đảm bảo tài khoản Instructor & Admin và đăng nhập...")
    instructor_token = ensure_account_and_login(
        gateway, redis_pass, auth_db_user, auth_db_name,
        "instructor@brainzone.vn", "instructor@brainzone.vn", "TS. Nguyễn Minh Quân", "ROLE_INSTRUCTOR",
    )
    admin_token = ensure_account_and_login(
        gateway, redis_pass, auth_db_user, auth_db_name,
        "admin@brainzone.vn", "admin@brainzone.vn", "Quản trị viên BrainZone", "ROLE_ADMIN",
    )
    print("  [OK] Đã lấy JWT cho Instructor & Admin.")

    # 3. Ensure categories
    print("\n[2/3] Kiểm tra cây danh mục (Categories)...")
    slug_map = ensure_categories(gateway, admin_token)
    if not slug_map:
        print("[ERROR] Không tìm thấy bất kỳ danh mục nào trong course_db.", file=sys.stderr)
        return 1

    # 4. Seed courses idempotently
    print(f"\n[3/3] Seed {len(SEED_COURSES)} khóa học qua API Gateway...")
    existing_titles = get_existing_course_titles(gateway, instructor_token)
    created_count = 0
    skipped_count = 0

    for spec in SEED_COURSES:
        title = spec["title"]
        if title.strip().lower() in existing_titles:
            print(f"  [SKIP] Khóa học đã tồn tại: {title}")
            skipped_count += 1
            continue

        category_id = None
        for slug in spec["category_slugs"]:
            if slug in slug_map:
                category_id = slug_map[slug]
                break
        if not category_id:
            category_id = next(iter(slug_map.values()))

        course_payload = {
            "title": title,
            "categoryId": category_id,
            "level": spec["level"],
            "learningMode": spec["learningMode"],
            "shortDescription": spec["shortDescription"],
            "description": spec["description"],
            "thumbnailUrl": spec["thumbnailUrl"],
            "trailerVideoUrl": spec["trailerVideoUrl"],
            "price": spec["price"],
            "isFree": spec["isFree"],
            "estimatedDurationHours": spec["estimatedDurationHours"],
            "language": "vi",
            "whatYouWillLearn": spec["whatYouWillLearn"],
            "skillsGained": spec["skillsGained"],
            "toolsUsed": spec["toolsUsed"],
            "prerequisites": spec["prerequisites"],
        }
        course = http_json("POST", f"{gateway}/api/v1/instructor/courses", course_payload, token=instructor_token)
        course_id = str(course.get("courseId") or course.get("id"))
        print(f"  [CREATE] {title} (id={course_id})")

        for ch_idx, ch_spec in enumerate(spec["chapters"], 1):
            chapter = http_json(
                "POST",
                f"{gateway}/api/v1/instructor/courses/{course_id}/chapters",
                {
                    "title": ch_spec["title"],
                    "description": ch_spec.get("description", ""),
                    "sortOrder": ch_idx,
                },
                token=instructor_token,
            )
            chapter_id = str(chapter.get("chapterId") or chapter.get("id"))

            for ls_idx, ls_spec in enumerate(ch_spec["lessons"], 1):
                lesson = http_json(
                    "POST",
                    f"{gateway}/api/v1/instructor/chapters/{chapter_id}/lessons",
                    {
                        "title": ls_spec["title"],
                        "lessonType": ls_spec["lessonType"],
                        "isFreePreview": bool(ls_spec.get("isFreePreview", False)),
                        "sortOrder": ls_idx,
                    },
                    token=instructor_token,
                )
                lesson_id = str(lesson.get("lessonId") or lesson.get("id"))

                if ls_spec["lessonType"] == "VIDEO":
                    src_label = attach_video(
                        gateway, instructor_token, lesson_id, ls_spec, workspace_root, args.youtube_only
                    )
                    print(f"      + [VIDEO] {ls_spec['title']} -> {src_label}")
                else:
                    http_json(
                        "PUT",
                        f"{gateway}/api/v1/instructor/lessons/{lesson_id}",
                        {
                            "title": ls_spec["title"],
                            "lessonType": "READING",
                            "isFreePreview": bool(ls_spec.get("isFreePreview", False)),
                            "readingContent": ls_spec.get("readingContent", ""),
                            "readingEstimatedMinutes": int(ls_spec.get("readingEstimatedMinutes", 10)),
                        },
                        token=instructor_token,
                    )
                    print(f"      + [READING] {ls_spec['title']}")

        if not args.keep_draft:
            http_json("POST", f"{gateway}/api/v1/instructor/courses/{course_id}/submit-review", {}, token=instructor_token)
            http_json("POST", f"{gateway}/api/v1/admin/courses/{course_id}/approve", {}, token=admin_token)
            print("      -> Đã nộp duyệt & Admin phê duyệt [PUBLISHED]")
        else:
            print("      -> Giữ trạng thái [DRAFT]")

        created_count += 1

    print("\n" + "=" * 70)
    print(f"[DONE] Hoàn tất seed khóa học! Tạo mới: {created_count} | Bỏ qua (đã có): {skipped_count}")
    print("       Kiểm tra ngay tại: http://localhost:5173/courses")
    print("=" * 70)
    return 0


if __name__ == "__main__":
    sys.exit(main())
