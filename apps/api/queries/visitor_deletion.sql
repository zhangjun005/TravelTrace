-- name: CreateVisitorDeletionRequest :one
INSERT INTO iam_visitor_deletion_request (visitor_id, status)
VALUES ($1, 'processing')
RETURNING id, visitor_id, status, requested_at;

-- name: GetVisitorDeletionRequest :one
SELECT id, visitor_id, status, requested_at, withdrawn_at, completed_at
FROM iam_visitor_deletion_request
WHERE visitor_id = $1
ORDER BY requested_at DESC
LIMIT 1;

-- name: WithdrawVisitorDeletionRequest :exec
UPDATE iam_visitor_deletion_request
SET status = 'withdrawn', withdrawn_at = now()
WHERE id = $1 AND status = 'processing';

-- name: CompleteVisitorDeletionRequest :exec
UPDATE iam_visitor_deletion_request
SET status = 'completed',
    completed_at = now(),
    handled_by_staff_id = $2,
    disposition = $3,
    retention_plan = $4
WHERE id = $1 AND status = 'processing';

-- name: AnonymizeVisitorAccount :exec
UPDATE iam_visitor_account
SET display_name = '已注销用户',
    phone = NULL,
    email = NULL,
    password_hash = NULL,
    status = 'disabled',
    deleted_at = now()
WHERE id = $1 AND deleted_at IS NULL;

-- name: ListProcessingDeletionRequests :many
SELECT id, visitor_id, requested_at
FROM iam_visitor_deletion_request
WHERE status = 'processing'
ORDER BY requested_at
LIMIT $1;
