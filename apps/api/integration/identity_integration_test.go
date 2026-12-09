//go:build integration

package integration

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"github.com/golang-migrate/migrate/v4"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"traveltrace/api/internal/db"
	"traveltrace/api/migrations"
	"traveltrace/api/seeds"
)

// expectedSchemaVersion 是当前迁移的最新版本；新增迁移时同步更新。
const expectedSchemaVersion = 3

// TestIdentityBatchIntegration 验证首批身份、机构与访问基础的迁移、种子与约束行为。
// 仅在显式启用 integration 构建标签并设置 TT_TEST_DATABASE_URL 时运行，
// 目标必须是专用测试数据库；测试数据全部在事务内回滚，不保留测试记录。
func TestIdentityBatchIntegration(t *testing.T) {
	dsn := os.Getenv("TT_TEST_DATABASE_URL")
	if dsn == "" {
		t.Fatal("显式运行集成测试需要 TT_TEST_DATABASE_URL 指向专用测试数据库")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()

	pool, err := db.NewPool(ctx, dsn)
	if err != nil {
		t.Fatalf("连接测试数据库: %v", err)
	}
	defer pool.Close()

	applyMigrations(t, ctx, dsn)
	applySeedsTwice(t, ctx, pool)
	platformOrgID := assertSeedCounts(t, ctx, pool)
	assertConstraintBehavior(t, ctx, pool, platformOrgID)
}

func applyMigrations(t *testing.T, ctx context.Context, dsn string) {
	t.Helper()
	migrator, err := migrations.New(dsn)
	if err != nil {
		t.Fatalf("构建迁移器: %v", err)
	}
	defer func() {
		if sourceErr, databaseErr := migrator.Close(); sourceErr != nil || databaseErr != nil {
			t.Logf("关闭迁移器: source=%v database=%v", sourceErr, databaseErr)
		}
	}()

	if err := migrator.Up(); err != nil && !errors.Is(err, migrate.ErrNoChange) {
		t.Fatalf("首次执行迁移: %v", err)
	}
	if err := migrator.Up(); err != nil && !errors.Is(err, migrate.ErrNoChange) {
		t.Fatalf("重复执行迁移: %v", err)
	}
	version, dirty, err := migrator.Version()
	if err != nil {
		t.Fatalf("读取迁移版本: %v", err)
	}
	if version != expectedSchemaVersion {
		t.Fatalf("迁移版本应为 %d，实际为 %d", expectedSchemaVersion, version)
	}
	if dirty {
		t.Fatal("迁移处于 dirty 状态")
	}
}

func applySeedsTwice(t *testing.T, ctx context.Context, pool *pgxpool.Pool) {
	t.Helper()
	for round := 1; round <= 2; round++ {
		if err := seeds.Apply(ctx, pool); err != nil {
			t.Fatalf("第 %d 次应用种子: %v", round, err)
		}
	}
}

func assertSeedCounts(t *testing.T, ctx context.Context, pool *pgxpool.Pool) int64 {
	t.Helper()

	var platformOrgID int64
	if err := pool.QueryRow(ctx, `
		select id from iam_organization
		where org_type = 'platform'
		order by id
		limit 1`).Scan(&platformOrgID); err != nil {
		t.Fatalf("读取平台运营机构: %v", err)
	}

	cases := []struct {
		name  string
		query string
		want  int64
	}{
		{"服务类别", `select count(*) from ref_service_category`, 5},
		{"系统角色", `select count(*) from iam_role where org_id is null`, 6},
		{"权限点", `select count(*) from iam_permission`, 6},
		{"平台运营机构", `select count(*) from iam_organization where org_type = 'platform'`, 1},
	}
	for _, tc := range cases {
		var got int64
		if err := pool.QueryRow(ctx, tc.query).Scan(&got); err != nil {
			t.Fatalf("统计%s: %v", tc.name, err)
		}
		if got != tc.want {
			t.Errorf("%s数量应为 %d，实际为 %d", tc.name, tc.want, got)
		}
	}
	return platformOrgID
}

func assertConstraintBehavior(t *testing.T, ctx context.Context, pool *pgxpool.Pool, platformOrgID int64) {
	t.Helper()

	t.Run("手机号唯一", func(t *testing.T) {
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatalf("开启事务: %v", err)
		}
		defer func() { _ = tx.Rollback(ctx) }()

		const phone = "19900001001"
		if _, err := tx.Exec(ctx, `
			insert into iam_staff_account (org_id, display_name, phone, password_hash)
			values ($1, '集成测试账号', $2, 'not-a-real-hash')`, platformOrgID, phone); err != nil {
			t.Fatalf("插入首个测试账号: %v", err)
		}
		_, err = tx.Exec(ctx, `
			insert into iam_staff_account (org_id, display_name, phone, password_hash)
			values ($1, '集成测试重复账号', $2, 'not-a-real-hash')`, platformOrgID, phone)
		requireSQLState(t, err, "23505")
	})

	t.Run("状态取值约束", func(t *testing.T) {
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatalf("开启事务: %v", err)
		}
		defer func() { _ = tx.Rollback(ctx) }()

		_, err = tx.Exec(ctx, `
			insert into iam_organization (org_type, name, status)
			values ('agency', '集成测试机构', 'invalid-status')`)
		requireSQLState(t, err, "23514")
	})

	t.Run("机构外键", func(t *testing.T) {
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatalf("开启事务: %v", err)
		}
		defer func() { _ = tx.Rollback(ctx) }()

		_, err = tx.Exec(ctx, `
			insert into iam_staff_account (org_id, display_name, phone, password_hash)
			values (999999999, '集成测试账号', '19900001002', 'not-a-real-hash')`)
		requireSQLState(t, err, "23503")
	})

	t.Run("类别授权唯一", func(t *testing.T) {
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatalf("开启事务: %v", err)
		}
		defer func() { _ = tx.Rollback(ctx) }()

		var supplierOrgID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_organization (org_type, name, status)
			values ('supplier', '集成测试供应商', 'active')
			returning id`).Scan(&supplierOrgID); err != nil {
			t.Fatalf("插入测试供应商: %v", err)
		}
		if _, err := tx.Exec(ctx, `
			insert into iam_supplier_category_authorization (org_id, category_code, status)
			values ($1, 'accommodation', 'pending')`, supplierOrgID); err != nil {
			t.Fatalf("插入首个类别授权: %v", err)
		}
		_, err = tx.Exec(ctx, `
			insert into iam_supplier_category_authorization (org_id, category_code, status)
			values ($1, 'accommodation', 'pending')`, supplierOrgID)
		requireSQLState(t, err, "23505")
	})

	t.Run("治理记录外键", func(t *testing.T) {
		tx, err := pool.Begin(ctx)
		if err != nil {
			t.Fatalf("开启事务: %v", err)
		}
		defer func() { _ = tx.Rollback(ctx) }()

		_, err = tx.Exec(ctx, `
			insert into iam_visitor_status_record (visitor_id, action, reason, operator_staff_id)
			values (999999999, 'suspend', '集成测试', 999999999)`)
		requireSQLState(t, err, "23503")
	})
}

func requireSQLState(t *testing.T, err error, want string) {
	t.Helper()
	if err == nil {
		t.Fatalf("期望 SQLSTATE %s，实际执行成功", want)
	}
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) {
		t.Fatalf("期望 PostgreSQL 错误，实际为 %v", err)
	}
	if pgErr.Code != want {
		t.Fatalf("期望 SQLSTATE %s，实际为 %s: %s", want, pgErr.Code, pgErr.Message)
	}
}
