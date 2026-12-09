package seeds

import (
	"strings"
	"testing"
)

func TestSeedFilesAreEmbeddedAndNonEmpty(t *testing.T) {
	names, err := seedFileNames()
	if err != nil {
		t.Fatalf("list seed files: %v", err)
	}
	if len(names) == 0 {
		t.Fatal("no seed files embedded")
	}
	for _, name := range names {
		content, err := files.ReadFile(name)
		if err != nil {
			t.Fatalf("read seed %s: %v", name, err)
		}
		if strings.TrimSpace(string(content)) == "" {
			t.Fatalf("seed %s is empty", name)
		}
		if !strings.Contains(strings.ToLower(string(content)), "on conflict") &&
			!strings.Contains(strings.ToLower(string(content)), "where not exists") {
			t.Errorf("seed %s should stay idempotent (on conflict or where not exists)", name)
		}
	}
}

func TestPlatformSeedCoversSystemRoles(t *testing.T) {
	content, err := files.ReadFile("0001_platform.sql")
	if err != nil {
		t.Fatalf("read platform seed: %v", err)
	}
	text := string(content)
	for _, code := range []string{
		"platform_admin",
		"platform_staff",
		"agency_admin",
		"agency_staff",
		"supplier_admin",
		"supplier_staff",
	} {
		if !strings.Contains(text, "'"+code+"'") {
			t.Errorf("platform seed does not declare system role %q", code)
		}
	}
	for _, code := range []string{
		"accommodation",
		"attraction",
		"catering",
		"transport",
		"guide",
	} {
		if !strings.Contains(text, "'"+code+"'") {
			t.Errorf("platform seed does not declare service category %q", code)
		}
	}
}
