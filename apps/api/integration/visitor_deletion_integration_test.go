//go:build integration

package integration

import (
	"context"
	"os"
	"testing"
	"time"

	"traveltrace/api/internal/db"
	"traveltrace/api/seeds"
)

// TestVisitorDeletionBatchIntegration 验证第三批游客注销与个人资料生命周期的迁移与约束行为。
func TestVisitorDeletionBatchIntegration(t *testing.T) {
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

	t.Run("同一游客最多一个处理中申请", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		var visitorID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_account (display_name, phone, password_hash)
			values ('注销测试游客', '19900002001', 'not-a-real-hash')
			returning id`).Scan(&visitorID); err != nil {
			t.Fatalf("插入测试游客: %v", err)
		}
		if _, err := tx.Exec(ctx, `
			insert into iam_visitor_deletion_request (visitor_id) values ($1)`, visitorID); err != nil {
			t.Fatalf("插入首个注销申请: %v", err)
		}
		_, err := tx.Exec(ctx, `
			insert into iam_visitor_deletion_request (visitor_id) values ($1)`, visitorID)
		requireSQLState(t, err, "23505")
	})

	t.Run("注销申请状态约束", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		var visitorID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_account (display_name, phone, password_hash)
			values ('注销测试游客', '19900002002', 'not-a-real-hash')
			returning id`).Scan(&visitorID); err != nil {
			t.Fatalf("插入测试游客: %v", err)
		}
		_, err := tx.Exec(ctx, `
			insert into iam_visitor_deletion_request (visitor_id, status)
			values ($1, 'invalid-status')`, visitorID)
		requireSQLState(t, err, "23514")
	})

	t.Run("注销申请外键", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		_, err := tx.Exec(ctx, `
			insert into iam_visitor_deletion_request (visitor_id) values (999999999)`)
		requireSQLState(t, err, "23503")
	})

	t.Run("注销时间与账号状态", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		var visitorID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_account (display_name, phone, password_hash)
			values ('注销测试游客', '19900002003', 'not-a-real-hash')
			returning id`).Scan(&visitorID); err != nil {
			t.Fatalf("插入测试游客: %v", err)
		}
		// 预期约束失败会中止当前事务；用嵌套事务（savepoint）隔离，
		// 回滚到 savepoint 后外层事务仍可继续验证正常写入。
		nested, err := tx.Begin(ctx)
		if err != nil {
			t.Fatalf("开启嵌套事务: %v", err)
		}
		_, err = nested.Exec(ctx, `
			update iam_visitor_account set deleted_at = now() where id = $1`, visitorID)
		requireSQLState(t, err, "23514")
		if err := nested.Rollback(ctx); err != nil {
			t.Fatalf("回滚嵌套事务: %v", err)
		}

		if _, err := tx.Exec(ctx, `
			update iam_visitor_account set status = 'disabled', deleted_at = now() where id = $1`, visitorID); err != nil {
			t.Fatalf("停用并记录注销时间: %v", err)
		}
	})

	t.Run("撤回申请", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		var visitorID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_account (display_name, phone, password_hash)
			values ('注销测试游客', '19900002004', 'not-a-real-hash')
			returning id`).Scan(&visitorID); err != nil {
			t.Fatalf("插入测试游客: %v", err)
		}
		var requestID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_deletion_request (visitor_id) values ($1) returning id`, visitorID).Scan(&requestID); err != nil {
			t.Fatalf("插入注销申请: %v", err)
		}
		tag, err := tx.Exec(ctx, `
			update iam_visitor_deletion_request set status = 'withdrawn', withdrawn_at = now()
			where id = $1 and status = 'processing'`, requestID)
		if err != nil {
			t.Fatalf("撤回注销申请: %v", err)
		}
		if tag.RowsAffected() != 1 {
			t.Fatalf("撤回应影响 1 行，实际 %d", tag.RowsAffected())
		}
		tag, err = tx.Exec(ctx, `
			update iam_visitor_deletion_request set status = 'withdrawn', withdrawn_at = now()
			where id = $1 and status = 'processing'`, requestID)
		if err != nil {
			t.Fatalf("重复撤回: %v", err)
		}
		if tag.RowsAffected() != 0 {
			t.Fatalf("重复撤回不应影响行，实际 %d", tag.RowsAffected())
		}
	})

	t.Run("完成注销并匿名化", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		var visitorID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_account (display_name, phone, email, password_hash)
			values ('注销测试游客', '19900002005', 'delete@example.invalid', 'not-a-real-hash')
			returning id`).Scan(&visitorID); err != nil {
			t.Fatalf("插入测试游客: %v", err)
		}
		var requestID int64
		if err := tx.QueryRow(ctx, `
			insert into iam_visitor_deletion_request (visitor_id) values ($1) returning id`, visitorID).Scan(&requestID); err != nil {
			t.Fatalf("插入注销申请: %v", err)
		}
		if _, err := tx.Exec(ctx, `
			update iam_visitor_deletion_request
			set status = 'completed', completed_at = now(),
			    disposition = '{"anonymized":["display_name","phone","email","password_hash"]}'::jsonb,
			    retention_plan = '{"basis":"最小必要","expiry":"待上线前核实"}'::jsonb
			where id = $1 and status = 'processing'`, requestID); err != nil {
			t.Fatalf("完成注销申请: %v", err)
		}
		if _, err := tx.Exec(ctx, `
			update iam_visitor_account
			set display_name = '已注销用户', phone = null, email = null, password_hash = null,
			    status = 'disabled', deleted_at = now()
			where id = $1 and deleted_at is null`, visitorID); err != nil {
			t.Fatalf("匿名化账号: %v", err)
		}

		var phone, passwordHash *string
		var status string
		var deletedAt *time.Time
		if err := tx.QueryRow(ctx, `
			select phone, password_hash, status, deleted_at from iam_visitor_account where id = $1`, visitorID).
			Scan(&phone, &passwordHash, &status, &deletedAt); err != nil {
			t.Fatalf("读取匿名化结果: %v", err)
		}
		if phone != nil || passwordHash != nil {
			t.Fatalf("手机号与口令哈希应已清空: phone=%v password_hash=%v", phone, passwordHash)
		}
		if status != "disabled" || deletedAt == nil {
			t.Fatalf("账号应停用并记录注销时间: status=%s deleted_at=%v", status, deletedAt)
		}
	})

	t.Run("匿名化后允许多个空手机号", func(t *testing.T) {
		tx := beginTx(t, ctx, pool)
		defer func() { _ = tx.Rollback(ctx) }()

		for _, name := range []string{"匿名一", "匿名二"} {
			if _, err := tx.Exec(ctx, `
				insert into iam_visitor_account (display_name, phone, password_hash, status)
				values ($1, null, null, 'disabled')`, name); err != nil {
				t.Fatalf("插入匿名账号 %s: %v", name, err)
			}
		}
	})
}
