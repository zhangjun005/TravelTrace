// Command migrate applies or rolls back the embedded PostgreSQL migrations.
//
// 用法（apps/api 目录）：
//
//	DATABASE_URL=postgres://... go run ./cmd/migrate -direction up
//	DATABASE_URL=postgres://... go run ./cmd/migrate -direction down -steps 1
package main

import (
	"errors"
	"flag"
	"fmt"
	"log"
	"os"

	"github.com/golang-migrate/migrate/v4"

	"traveltrace/api/migrations"
)

func main() {
	direction := flag.String("direction", "up", "迁移方向：up 应用全部待执行迁移，down 回滚最近迁移")
	steps := flag.Int("steps", 1, "down 时回滚的迁移数量")
	flag.Parse()

	dsn := os.Getenv("DATABASE_URL")
	if dsn == "" {
		log.Fatal("DATABASE_URL 未设置，需指向目标 PostgreSQL")
	}
	if *direction == "down" && *steps < 1 {
		log.Fatal("-steps 必须大于 0")
	}

	migrator, err := migrations.New(dsn)
	if err != nil {
		log.Fatalf("初始化迁移失败: %v", err)
	}
	defer func() {
		sourceErr, databaseErr := migrator.Close()
		if sourceErr != nil || databaseErr != nil {
			log.Printf("关闭迁移器: source=%v database=%v", sourceErr, databaseErr)
		}
	}()

	var applyErr error
	switch *direction {
	case "up":
		applyErr = migrator.Up()
	case "down":
		applyErr = migrator.Steps(-*steps)
	default:
		log.Fatalf("未知方向 %q，可用 up 或 down", *direction)
	}
	if applyErr != nil && !errors.Is(applyErr, migrate.ErrNoChange) {
		log.Fatalf("执行迁移失败: %v", applyErr)
	}

	version, dirty, err := migrator.Version()
	if errors.Is(err, migrate.ErrNilVersion) {
		fmt.Println("当前无已应用迁移")
		return
	}
	if err != nil {
		log.Fatalf("读取迁移版本失败: %v", err)
	}
	fmt.Printf("迁移版本=%d dirty=%t\n", version, dirty)
}
