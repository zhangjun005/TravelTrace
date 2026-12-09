-- name: GetPlatformOrganization :one
SELECT id, org_type, name, status
FROM iam_organization
WHERE org_type = 'platform'
ORDER BY id
LIMIT 1;

-- name: GetStaffByPhone :one
SELECT id, org_id, display_name, phone, password_hash, status
FROM iam_staff_account
WHERE phone = $1;

-- name: CreateStaffAccount :one
INSERT INTO iam_staff_account (org_id, display_name, phone, email, password_hash)
VALUES ($1, $2, $3, $4, $5)
RETURNING id, org_id, display_name, phone, status;

-- name: GetSystemRole :one
SELECT id, org_type, code
FROM iam_role
WHERE org_type = $1 AND org_id IS NULL AND code = $2;

-- name: AssignStaffRole :exec
INSERT INTO iam_staff_role (staff_id, role_id, granted_by_staff_id)
VALUES ($1, $2, $3)
ON CONFLICT DO NOTHING;

-- name: InsertAuditLog :exec
INSERT INTO sys_audit_log (actor_type, actor_id, actor_org_id, action, object_type, object_id, reason)
VALUES ($1, $2, $3, $4, $5, $6, $7);
