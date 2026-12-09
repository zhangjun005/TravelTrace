-- name: GetCurrentQualificationVersion :one
SELECT v.id, v.org_id, v.version_no, v.status, v.legal_name, v.license_no, v.reviewed_at
FROM iam_organization o
JOIN iam_org_qualification_version v ON v.id = o.current_qualification_version_id
WHERE o.id = $1;

-- name: CreateQualificationVersion :one
INSERT INTO iam_org_qualification_version (
    org_id, version_no, status, legal_name, license_no, material, submitted_by_staff_id, submitted_at
)
VALUES (
    $1,
    (SELECT coalesce(max(version_no), 0) + 1 FROM iam_org_qualification_version WHERE org_id = $1),
    'pending',
    $2,
    $3,
    $4,
    $5,
    now()
)
RETURNING id, org_id, version_no, status;

-- name: ListPendingQualificationVersions :many
SELECT id, org_id, version_no, submitted_at
FROM iam_org_qualification_version
WHERE status = 'pending'
ORDER BY submitted_at
LIMIT $1;

-- name: ApproveQualificationVersion :exec
UPDATE iam_org_qualification_version
SET status = 'approved', reviewed_by_staff_id = $2, reviewed_at = now(), review_comment = $3
WHERE id = $1 AND status = 'pending';

-- name: WithdrawQualificationVersion :exec
UPDATE iam_org_qualification_version
SET status = 'withdrawn', withdrawn_at = now()
WHERE id = $1 AND status = 'pending';

-- name: SetCurrentQualificationVersion :exec
UPDATE iam_organization
SET current_qualification_version_id = $2
WHERE id = $1;

-- name: GetOrgPublicProfile :one
SELECT org_id, intro, logo_ref, contact_phone, contact_email, business_hours, service_area, updated_at
FROM iam_org_public_profile
WHERE org_id = $1;

-- name: UpsertOrgPublicProfile :exec
INSERT INTO iam_org_public_profile (
    org_id, intro, logo_ref, contact_phone, contact_email, business_hours, service_area, updated_by_staff_id
)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
ON CONFLICT (org_id) DO UPDATE SET
    intro = excluded.intro,
    logo_ref = excluded.logo_ref,
    contact_phone = excluded.contact_phone,
    contact_email = excluded.contact_email,
    business_hours = excluded.business_hours,
    service_area = excluded.service_area,
    updated_by_staff_id = excluded.updated_by_staff_id;

-- name: InsertOrgPublicProfileRevision :exec
INSERT INTO iam_org_public_profile_revision (org_id, snapshot, changed_by_staff_id)
VALUES ($1, $2, $3);
