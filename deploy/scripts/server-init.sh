#!/usr/bin/env bash
# TravelTrace 服务器初始化脚本（幂等）
#
# 安装基础依赖与 Docker，建立部署目录；可选安装宿主机 PostgreSQL 16 并创建
# 专用数据库。容器化数据库切换后使用 deploy/compose/app.yaml，不再使用 --with-postgres。
#
# 用法（root）：
#   TRAVELTRACE_DB_PASSWORD='...' deploy/scripts/server-init.sh --with-postgres
#   deploy/scripts/server-init.sh            # 只装 Docker 与目录
#
# 环境变量：
#   TRAVELTRACE_HOME         部署根目录，默认 /opt/traveltrace
#   TRAVELTRACE_DB_USER      数据库账号，默认 traveltrace
#   TRAVELTRACE_DB_PASSWORD  数据库账号口令，--with-postgres 时必填且需 URL 安全
#   TRAVELTRACE_DB_NAMES     数据库列表，默认 "traveltrace_test traveltrace_demo"
set -euo pipefail

TRAVELTRACE_HOME="${TRAVELTRACE_HOME:-/opt/traveltrace}"
DB_USER="${TRAVELTRACE_DB_USER:-traveltrace}"
DB_PASSWORD="${TRAVELTRACE_DB_PASSWORD:-}"
DB_NAMES="${TRAVELTRACE_DB_NAMES:-traveltrace_test traveltrace_demo}"
INSTALL_POSTGRES=0

for argument in "$@"; do
    case "$argument" in
        --with-postgres) INSTALL_POSTGRES=1 ;;
        *) echo "未知参数: $argument（可用: --with-postgres）" >&2; exit 2 ;;
    esac
done

if [[ ${EUID} -ne 0 ]]; then
    echo "需要 root 权限执行" >&2
    exit 1
fi

echo "== 安装基础依赖与 Docker =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq git curl ca-certificates docker.io docker-compose-v2
systemctl enable --now docker

echo "== 建立部署目录 =="
mkdir -p "${TRAVELTRACE_HOME}/src" "${TRAVELTRACE_HOME}/pgdata" "${TRAVELTRACE_HOME}/redisdata" "${TRAVELTRACE_HOME}/backups"
chmod 700 "${TRAVELTRACE_HOME}/backups"

if [[ ${INSTALL_POSTGRES} -eq 1 ]]; then
    if [[ -z "${DB_PASSWORD}" ]]; then
        echo "--with-postgres 需要设置 TRAVELTRACE_DB_PASSWORD" >&2
        exit 1
    fi
    echo "== 安装宿主机 PostgreSQL 16 =="
    apt-get install -y -qq postgresql postgresql-client
    systemctl enable --now postgresql

    if ! su - postgres -c "psql -tAc \"select 1 from pg_roles where rolname='${DB_USER}'\"" | grep -q 1; then
        su - postgres -c "psql -c \"create role ${DB_USER} login password '${DB_PASSWORD}';\""
        echo "已创建数据库账号 ${DB_USER}"
    else
        echo "数据库账号 ${DB_USER} 已存在，跳过"
    fi

    for database in ${DB_NAMES}; do
        if ! su - postgres -c "psql -tAc \"select 1 from pg_database where datname='${database}'\"" | grep -q 1; then
            su - postgres -c "psql -c \"create database ${database} owner ${DB_USER};\""
            echo "已创建数据库 ${database}"
        else
            echo "数据库 ${database} 已存在，跳过"
        fi
    done
fi

echo "== 完成 =="
echo "部署目录: ${TRAVELTRACE_HOME}"
echo "后续步骤见 docs/deploy/README.md"
