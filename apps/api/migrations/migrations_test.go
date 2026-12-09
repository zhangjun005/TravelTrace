package migrations

import (
	"io/fs"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

var migrationName = regexp.MustCompile(`^(\d{4})_([a-z0-9_]+)\.(up|down)\.sql$`)

func TestMigrationsArePairedAndSequential(t *testing.T) {
	entries, err := fs.ReadDir(files, ".")
	if err != nil {
		t.Fatalf("read embedded migrations: %v", err)
	}

	type pair struct {
		up   bool
		down bool
	}
	pairs := make(map[int]*pair)
	maxVersion := 0
	for _, entry := range entries {
		if entry.IsDir() {
			continue
		}
		match := migrationName.FindStringSubmatch(entry.Name())
		if match == nil {
			t.Fatalf("unexpected migration file name %q", entry.Name())
		}
		version, err := strconv.Atoi(match[1])
		if err != nil {
			t.Fatalf("invalid migration version in %q: %v", entry.Name(), err)
		}
		if pairs[version] == nil {
			pairs[version] = &pair{}
		}
		switch match[3] {
		case "up":
			pairs[version].up = true
		case "down":
			pairs[version].down = true
		}
		if version > maxVersion {
			maxVersion = version
		}
	}
	if maxVersion == 0 {
		t.Fatal("no migrations embedded")
	}
	for version := 1; version <= maxVersion; version++ {
		current, ok := pairs[version]
		if !ok {
			t.Fatalf("migration version %d is missing", version)
		}
		if !current.up || !current.down {
			t.Fatalf("migration version %d must have both up and down files", version)
		}
	}
}

func TestFirstMigrationDefinesIdentityTables(t *testing.T) {
	content, err := files.ReadFile("0001_identity.up.sql")
	if err != nil {
		t.Fatalf("read first migration: %v", err)
	}
	text := string(content)
	tables := []string{
		"ref_service_category",
		"iam_organization",
		"iam_staff_account",
		"iam_visitor_account",
		"iam_visitor_status_record",
		"iam_role",
		"iam_permission",
		"iam_role_permission",
		"iam_staff_role",
		"iam_supplier_category_authorization",
		"sys_audit_log",
	}
	for _, table := range tables {
		if !strings.Contains(text, "create table "+table+" (") {
			t.Errorf("first migration does not define table %q", table)
		}
	}
}

func TestSecondMigrationDefinesOrgProfile(t *testing.T) {
	content, err := files.ReadFile("0002_org_profile.up.sql")
	if err != nil {
		t.Fatalf("read second migration: %v", err)
	}
	text := string(content)
	for _, table := range []string{
		"iam_org_qualification_version",
		"iam_org_public_profile",
		"iam_org_public_profile_revision",
	} {
		if !strings.Contains(text, "create table "+table+" (") {
			t.Errorf("second migration does not define table %q", table)
		}
	}
	for _, fragment := range []string{
		"current_qualification_version_id",
		"drop column application_material",
		"uq_iam_org_qualification_version_pending",
	} {
		if !strings.Contains(text, fragment) {
			t.Errorf("second migration is missing %q", fragment)
		}
	}
}

func TestThirdMigrationDefinesVisitorDeletion(t *testing.T) {
	content, err := files.ReadFile("0003_visitor_deletion.up.sql")
	if err != nil {
		t.Fatalf("read third migration: %v", err)
	}
	text := string(content)
	if !strings.Contains(text, "create table iam_visitor_deletion_request (") {
		t.Error("third migration does not define iam_visitor_deletion_request")
	}
	for _, fragment := range []string{
		"uq_iam_visitor_deletion_request_active",
		"iam_visitor_account_deleted_status_check",
		"add column deleted_at",
		"alter column phone drop not null",
		"alter column password_hash drop not null",
	} {
		if !strings.Contains(text, fragment) {
			t.Errorf("third migration is missing %q", fragment)
		}
	}
}
