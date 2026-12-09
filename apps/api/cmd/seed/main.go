// Command seed applies idempotent initialization data and can create the first
// platform administrator. Credentials come from the environment and never from
// the repository:
//
//	DATABASE_URL=postgres://... \
//	TT_ADMIN_PHONE=13800000000 TT_ADMIN_PASSWORD=... go run ./cmd/seed
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"os"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/bcrypt"

	"traveltrace/api/internal/db"
	"traveltrace/api/internal/store"
	"traveltrace/api/seeds"
)

func main() {
	adminName := flag.String("admin-name", "平台管理员", "平台首位管理员展示名")
	flag.Parse()

	dsn := os.Getenv("DATABASE_URL")
	if dsn == "" {
		log.Fatal("DATABASE_URL 未设置，需指向目标 PostgreSQL")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	pool, err := db.NewPool(ctx, dsn)
	if err != nil {
		log.Fatalf("连接数据库失败: %v", err)
	}
	defer pool.Close()

	if err := seeds.Apply(ctx, pool); err != nil {
		log.Fatalf("应用种子失败: %v", err)
	}
	fmt.Println("种子数据已应用")

	phone := strings.TrimSpace(os.Getenv("TT_ADMIN_PHONE"))
	password := os.Getenv("TT_ADMIN_PASSWORD")
	if phone == "" {
		fmt.Println("未设置 TT_ADMIN_PHONE，跳过平台首位管理员创建")
		return
	}
	if len(password) < 8 {
		log.Fatal("TT_ADMIN_PASSWORD 至少需要 8 个字符")
	}
	if err := ensurePlatformAdmin(ctx, pool, *adminName, phone, password); err != nil {
		log.Fatalf("创建平台首位管理员失败: %v", err)
	}
}

func ensurePlatformAdmin(ctx context.Context, pool *pgxpool.Pool, displayName, phone, password string) error {
	queries := store.New(pool)
	existing, err := queries.GetStaffByPhone(ctx, phone)
	switch {
	case err == nil:
		fmt.Printf("平台首位管理员已存在，跳过（staff_id=%d）\n", existing.ID)
		return nil
	case !errors.Is(err, pgx.ErrNoRows):
		return fmt.Errorf("查询账号: %w", err)
	}

	org, err := queries.GetPlatformOrganization(ctx)
	if err != nil {
		return fmt.Errorf("读取平台运营机构: %w", err)
	}
	role, err := queries.GetSystemRole(ctx, store.GetSystemRoleParams{
		OrgType: "platform",
		Code:    "platform_admin",
	})
	if err != nil {
		return fmt.Errorf("读取平台管理员角色: %w", err)
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		return fmt.Errorf("生成口令哈希: %w", err)
	}

	tx, err := pool.Begin(ctx)
	if err != nil {
		return fmt.Errorf("开始事务: %w", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	queries = queries.WithTx(tx)

	account, err := queries.CreateStaffAccount(ctx, store.CreateStaffAccountParams{
		OrgID:        org.ID,
		DisplayName:  displayName,
		Phone:        phone,
		Email:        nil,
		PasswordHash: string(hash),
	})
	if err != nil {
		return fmt.Errorf("创建管理员账号: %w", err)
	}
	if err := queries.AssignStaffRole(ctx, store.AssignStaffRoleParams{
		StaffID:          account.ID,
		RoleID:           role.ID,
		GrantedByStaffID: nil,
	}); err != nil {
		return fmt.Errorf("分配管理员角色: %w", err)
	}
	reason := "部署初始化平台首位管理员"
	if err := queries.InsertAuditLog(ctx, store.InsertAuditLogParams{
		ActorType:  "system",
		ActorOrgID: &org.ID,
		Action:     "staff.seed_admin",
		ObjectType: "iam_staff_account",
		ObjectID:   &account.ID,
		Reason:     &reason,
	}); err != nil {
		return fmt.Errorf("写入初始化审计: %w", err)
	}
	if err := tx.Commit(ctx); err != nil {
		return fmt.Errorf("提交事务: %w", err)
	}
	fmt.Printf("平台首位管理员已创建（staff_id=%d, org_id=%d）\n", account.ID, org.ID)
	return nil
}
