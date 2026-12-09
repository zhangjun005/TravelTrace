package db

import (
	"context"
	"testing"
)

func TestNewPoolRejectsInvalidDSN(t *testing.T) {
	if _, err := NewPool(context.Background(), "postgres://user:pass@[::1/db"); err == nil {
		t.Fatal("expected an error for an invalid database url")
	}
}
