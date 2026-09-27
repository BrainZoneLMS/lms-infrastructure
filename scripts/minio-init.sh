#!/bin/sh
# ==============================================================================
# SCRIPT: minio-init.sh
# DỰ ÁN: BrainZone LMS Infrastructure
# MỤC ĐÍCH: Tự động khởi tạo MinIO S3 Buckets & Cấu hình Access Policy
# THAM CHIẾU: DES-003 §4.3 (MinIO S3 Design) & ADR-008
# ==============================================================================

set -e

# Đọc cấu hình từ biến môi trường hoặc fallback về giá trị mặc định của đồ án
MINIO_ENDPOINT="${MINIO_INTERNAL_ENDPOINT:-http://minio:9000}"
MINIO_USER="${MINIO_ROOT_USER:-lms_minio_admin}"
MINIO_PASS="${MINIO_ROOT_PASSWORD:-lms_minio_secure_pass_2026}"
MINIO_MEDIA_BUCKET="${MINIO_MEDIA_BUCKET:-lms-media}"
MINIO_DOCS_BUCKET="${MINIO_DOCS_BUCKET:-lms-docs}"

ALIAS_NAME="lms_minio"
MAX_ATTEMPTS=30
ATTEMPT=0

echo "========================================================================"
echo " [minio-init] Khởi tạo Buckets & Cấu hình Phân quyền MinIO Object Storage"
echo " Endpoint mục tiêu: $MINIO_ENDPOINT"
echo "========================================================================"

# 1. Vòng lặp chờ MinIO Server sẵn sàng kết nối (Chống Race Condition)
echo "--> [1/4] Kiểm tra kết nối tới MinIO Server..."
until mc alias set "$ALIAS_NAME" "$MINIO_ENDPOINT" "$MINIO_USER" "$MINIO_PASS" > /dev/null 2>&1; do
    ATTEMPT=$((ATTEMPT + 1))
    if [ "$ATTEMPT" -ge "$MAX_ATTEMPTS" ]; then
        echo " [LỖI] Không thể kết nối tới MinIO tại $MINIO_ENDPOINT sau $MAX_ATTEMPTS lần thử!"
        exit 1
    fi
    echo "    MinIO chưa sẵn sàng, đang thử lại ($ATTEMPT/$MAX_ATTEMPTS) sau 2 giây..."
    sleep 2
done

echo "    Kết nối thành công! Đã thiết lập alias '$ALIAS_NAME'."

# 2. Khởi tạo Bucket lms-media (Chứa Video bài giảng MP4 - Quyền Private)
echo "--> [2/4] Cấu hình Bucket '$MINIO_MEDIA_BUCKET' (Private Video VOD)..."
if ! mc ls "$ALIAS_NAME/$MINIO_MEDIA_BUCKET" > /dev/null 2>&1; then
    mc mb "$ALIAS_NAME/$MINIO_MEDIA_BUCKET"
    echo "    Đã tạo mới bucket '$MINIO_MEDIA_BUCKET'."
else
    echo "    Bucket '$MINIO_MEDIA_BUCKET' đã tồn tại."
fi

# Đặt quyền Private: Chỉ truy cập thông qua Pre-signed URL do Backend ký số
mc anonymous set none "$ALIAS_NAME/$MINIO_MEDIA_BUCKET"
echo "    Đã áp dụng chính sách 'Private (none)' cho '$MINIO_MEDIA_BUCKET'."

# 3. Khởi tạo Bucket lms-docs (Tài liệu PDF, Avatar - Quyền Public Download)
echo "--> [3/4] Cấu hình Bucket '$MINIO_DOCS_BUCKET' (Tài liệu & Avatar)..."
if ! mc ls "$ALIAS_NAME/$MINIO_DOCS_BUCKET" > /dev/null 2>&1; then
    mc mb "$ALIAS_NAME/$MINIO_DOCS_BUCKET"
    echo "    Đã tạo mới bucket '$MINIO_DOCS_BUCKET'."
else
    echo "    Bucket '$MINIO_DOCS_BUCKET' đã tồn tại."
fi

# Đặt quyền Download: Cho phép đọc/tải tệp công khai (Public Read)
mc anonymous set download "$ALIAS_NAME/$MINIO_DOCS_BUCKET"
echo "    Đã áp dụng chính sách 'download (Public Read)' cho '$MINIO_DOCS_BUCKET'."

# 4. Kiểm tra và duyệt thêm các buckets bổ sung từ MINIO_DEFAULT_BUCKETS (nếu có)
if [ -n "${MINIO_DEFAULT_BUCKETS:-}" ]; then
    echo "--> [4/4] Kiểm tra danh sách MINIO_DEFAULT_BUCKETS: '$MINIO_DEFAULT_BUCKETS'..."
    old_ifs="$IFS"
    IFS=','
    for b in $MINIO_DEFAULT_BUCKETS; do
        # Bỏ qua nếu đã xử lý ở trên
        if [ "$b" != "$MINIO_MEDIA_BUCKET" ] && [ "$b" != "$MINIO_DOCS_BUCKET" ]; then
            if ! mc ls "$ALIAS_NAME/$b" > /dev/null 2>&1; then
                mc mb "$ALIAS_NAME/$b"
                echo "    Đã tạo bổ sung bucket '$b'."
            fi
        fi
    done
    IFS="$old_ifs"
fi

echo ""
echo "========================================================================"
echo " [minio-init] Danh sách các Buckets hiện hữu trên MinIO:"
mc ls "$ALIAS_NAME"
echo "========================================================================"
echo " [minio-init] Khởi tạo MinIO Object Storage hoàn tất thành công! [OK]"
echo "========================================================================"
