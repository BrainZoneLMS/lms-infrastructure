#!/bin/sh
# ==============================================================================
# SCRIPT: init-multi-dbs.sh
# DỰ ÁN: BrainZone LMS Infrastructure
# MỤC ĐÍCH: Tự động khởi tạo 6 Logical Databases, Dedicated Users & Extensions
# VAI TRÒ: flyway-database-engineer
# THAM CHIẾU: DES-003 §3, ADR-008 (Three-Tier & Zero-Cross-DB Architecture)
# ==============================================================================

set -e

# Đảm bảo kết nối bằng postgres root user
POSTGRES_USER="${POSTGRES_USER:-postgres}"
POSTGRES_DB="${POSTGRES_DB:-postgres}"

echo "========================================================================"
echo " [init-multi-dbs] Bắt đầu cấu hình 6 Logical Databases cho LMS Services "
echo "========================================================================"

# Hàm khởi tạo từng CSDL logic và phân quyền độc lập
init_single_database() {
    target_db="$1"
    target_user="$2"
    target_pass="$3"

    echo ""
    echo "--> [1/4] Xử lý tài khoản RDBMS User: '$target_user'..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
        DO
        \$do\$
        BEGIN
            IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '$target_user') THEN
                CREATE ROLE "$target_user" WITH LOGIN PASSWORD '$target_pass';
                RAISE NOTICE 'Đã tạo mới role "%"', '$target_user';
            ELSE
                ALTER ROLE "$target_user" WITH PASSWORD '$target_pass';
                RAISE NOTICE 'Role "%" đã tồn tại, đã cập nhật password', '$target_user';
            END IF;
        END
        \$do\$;
EOSQL

    echo "--> [2/4] Kiểm tra và tạo Database: '$target_db'..."
    db_exists=$(psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -tAc "SELECT 1 FROM pg_database WHERE datname = '$target_db';")
    if [ "$db_exists" != "1" ]; then
        psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
            CREATE DATABASE "$target_db" OWNER "$target_user" ENCODING 'UTF8';
EOSQL
        echo "    Đã tạo thành công database '$target_db' (Owner: $target_user)."
    else
        echo "    Database '$target_db' đã tồn tại."
    fi

    echo "--> [3/4] Áp dụng an ninh Least Privilege & Zero-Cross-DB cho '$target_db'..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
        -- Thu hồi quyền kết nối công khai mặc định từ PUBLIC (chống truy cập chéo)
        REVOKE CONNECT ON DATABASE "$target_db" FROM PUBLIC;
        -- Cấp quyền kết nối và toàn quyền thao tác cho chủ sở hữu
        GRANT CONNECT ON DATABASE "$target_db" TO "$target_user";
        GRANT ALL PRIVILEGES ON DATABASE "$target_db" TO "$target_user";
EOSQL

    echo "--> [4/4] Cấu hình Schema, Extensions (pgcrypto, uuid-ossp) trên '$target_db'..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$target_db" <<-EOSQL
        -- Gán quyền sở hữu schema public cho user quản trị service
        ALTER SCHEMA public OWNER TO "$target_user";
        GRANT ALL ON SCHEMA public TO "$target_user";
        GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO "$target_user";
        GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO "$target_user";

        -- Quyền mặc định cho các bảng và sequence do Flyway tạo sau này
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO "$target_user";
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO "$target_user";

        -- Extensions cốt lõi cho UUID Primary Keys theo chuẩn kiến trúc
        CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
        CREATE EXTENSION IF NOT EXISTS "pgcrypto";
EOSQL

    echo "==> Hoàn tất khởi tạo CSDL: '$target_db' (User: '$target_user') [OK]"
}

# ------------------------------------------------------------------------------
# Chế độ 1: Cấu hình qua chuỗi biến POSTGRES_MULTIPLE_DATABASES (nếu có)
# Định dạng: db1:user1:pass1,db2:user2:pass2,...
# ------------------------------------------------------------------------------
if [ -n "${POSTGRES_MULTIPLE_DATABASES:-}" ]; then
    echo "[init-multi-dbs] Phát hiện cấu hình tùy biến qua POSTGRES_MULTIPLE_DATABASES..."
    old_ifs="$IFS"
    IFS=','
    for entry in $POSTGRES_MULTIPLE_DATABASES; do
        IFS=':'
        set -- $entry
        db_name="$1"
        user_name="$2"
        user_pass="$3"
        init_single_database "$db_name" "$user_name" "$user_pass"
    done
    IFS="$old_ifs"
else
    # --------------------------------------------------------------------------
    # Chế độ 2: Mặc định chuẩn hóa theo 6 Microservices của LMS (DES-003 §3.2)
    # Lấy thông tin từ các biến môi trường .env (kèm fallback an toàn)
    # --------------------------------------------------------------------------
    echo "[init-multi-dbs] Khởi tạo 6 Logical Databases chuẩn theo DES-003..."

    # 1. Auth & Identity Service (DES-SRV-01)
    init_single_database \
        "${AUTH_DB_NAME:-auth_db}" \
        "${AUTH_DB_USER:-auth_user}" \
        "${AUTH_DB_PASSWORD:-auth_secure_pass_2026}"

    # 2. Course & Content Service (DES-SRV-02)
    init_single_database \
        "${COURSE_DB_NAME:-course_db}" \
        "${COURSE_DB_USER:-course_user}" \
        "${COURSE_DB_PASSWORD:-course_secure_pass_2026}"

    # 3. Community & Engagement Service (DES-SRV-03)
    init_single_database \
        "${COMMUNITY_DB_NAME:-community_db}" \
        "${COMMUNITY_DB_USER:-comm_user}" \
        "${COMMUNITY_DB_PASSWORD:-comm_secure_pass_2026}"

    # 4. Enrollment & Progress Service (DES-SRV-04)
    init_single_database \
        "${ENROLLMENT_DB_NAME:-enrollment_db}" \
        "${ENROLLMENT_DB_USER:-enroll_user}" \
        "${ENROLLMENT_DB_PASSWORD:-enroll_secure_pass_2026}"

    # 5. Assessment Service (DES-SRV-05)
    init_single_database \
        "${ASSESSMENT_DB_NAME:-assessment_db}" \
        "${ASSESSMENT_DB_USER:-assess_user}" \
        "${ASSESSMENT_DB_PASSWORD:-assess_secure_pass_2026}"

    # 6. Notification Service (DES-SRV-06)
    init_single_database \
        "${NOTIFICATION_DB_NAME:-notification_db}" \
        "${NOTIFICATION_DB_USER:-notif_user}" \
        "${NOTIFICATION_DB_PASSWORD:-notif_secure_pass_2026}"
fi

echo ""
echo "========================================================================"
echo " [init-multi-dbs] Khởi tạo thành công toàn bộ 6 Logical Databases!      "
echo "========================================================================"
