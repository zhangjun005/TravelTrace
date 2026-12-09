//go:build integration

package integration

import (
	"context"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"traveltrace/api/internal/db"
	"traveltrace/api/seeds"
)

// TestOrgProfileBatchIntegration 验证第二批机构资料与主页的迁移与约束行为。
// 与首批集成测试共用 TT_TEST_DATABASE_URL，目标必须是专用测试数据库；
// 写测试在事务内回滚，不保留测试数据。
func TestOrgProfileBatchIntegration(t *testing.T) {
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
	if err := seeds.Apply(ctx, pool); err != nil {
		t.Fatalf("应用种子: %v", err)
	}

	var platformOrgID int64
	if err := pool.QueryRow(ctx, `
		select id from iam_organization where org_type = 'platform' order by id limit 1`).Scan(&platformOrgID); err != nil {
		t.Fatalf("读取平台运营机构: %v", err)
	}

	t.Run("资质版本号唯一", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		if _, err := tx.Exec(ctx, `
			insert into iam_org_qualification_version (org_id, version_no, status)
			values ($1, 1, 'approved')`, platformOrgID); err != nil {
			t.Fatalf("插入首个版本: %v", err)
		}
		_, err := tx.Exec(ctx, `
			insert into iam_org_qualification_version (org_id, version_no, status)
			values ($1, 1, 'pending')`, platformOrgID)
		requireSQLState(t, err, "23505")
	})

	t.Run("待审核唯一", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		if _, err := tx.Exec(ctx, `
			insert into iam_org_qualification_version (org_id, version_no, status)
			values ($1, 2, 'pending')`, platformOrgID); err != nil {
			t.Fatalf("插入首个待审核版本: %v", err)
		}
		_, err := tx.Exec(ctx, `
			insert into iam_org_qualification_version (org_id, version_no, status)
			values ($1, 3, 'pending')`, platformOrgID)
		requireSQLState(t, err, "23505")
	})

	t.Run("资质状态约束", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		_, err := tx.Exec(ctx, `
			insert into iam_org_qualification_version (org_id, version_no, status)
			values ($1, 4, 'invalid-status')`, platformOrgID)
		requireSQLState(t, err, "23514")
	})

	t.Run("当前版本外键", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		_, err := tx.Exec(ctx, `
			update iam_organization set current_qualification_version_id = 999999999 where id = $1`, platformOrgID)
		requireSQLState(t, err, "23503")
	})

	t.Run("公开资料唯一", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		if _, err := tx.Exec(ctx, `
			insert into iam_org_public_profile (org_id, intro) values ($1, '集成测试主页')`, platformOrgID); err != nil {
			t.Fatalf("插入公开资料: %v", err)
		}
		_, err := tx.Exec(ctx, `
			insert into iam_org_public_profile (org_id, intro) values ($1, '重复主页')`, platformOrgID)
		requireSQLState(t, err, "23505")
	})

	t.Run("修订快照外键", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		_, err := tx.Exec(ctx, `
			insert into iam_org_public_profile_revision (org_id, snapshot)
			values (999999999, '{}'::jsonb)`)
		requireSQLState(t, err, "23503")
	})

	t.Run("批准并更新当前版本", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		var versionID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_org_qualification_version (org_id, version_no, status, legal_name)
			values ($1, 5, 'pending', '集成测试法定名称')
			returning id`, platformOrgID).Scan(&versionID); err != nil {
			t.Fatalf("插入待审核版本: %v", err)
		}
		if _, err := tx.Exec(ctx, `
			update iam_org_qualification_version
			set status = 'approved', reviewed_at = now()
			where id = $1 and status = 'pending'`, versionID); err != nil {
			t.Fatalf("批准版本: %v", err)
		}
		if _, err := tx.Exec(ctx, `
			update iam_organization set current_qualification_version_id = $2 where id = $1`, platformOrgID, versionID); err != nil {
			t.Fatalf("更新当前版本指针: %v", err)
		}

		var versionNo int64
		var status string
		if err := tx.QueryRow(ctx, `
			select v.version_no, v.status
			from iam_organization o
			join iam_org_qualification_version v on v.id = o.current_qualification_version_id
			where o.id = $1`, platformOrgID).Scan(&versionNo, &status); err != nil {
			t.Fatalf("读取当前资质版本: %v", err)
		}
		if versionNo != 5 || status != "approved" {
			t.Fatalf("当前资质版本不符合预期: version_no=%d status=%s", versionNo, status)
		}
	})
}

func beginTx(t *testing.T, ctx context.Context, pool *pgxpool.Pool) pgx.Tx {
	t.Helper()
	tx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("开启事务: %v", err)
	}
	return tx
}
