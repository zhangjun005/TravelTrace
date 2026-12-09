-- 回滚第三批切片：游客注销与个人资料生命周期
-- 匿名化后的空手机号与口令哈希以占位值回填后才能恢复非空约束。

drop trigger if exists trg_iam_visitor_deletion_request_touch_updated_at
    on iam_visitor_deletion_request;
drop table if exists iam_visitor_deletion_request;

update iam_visitor_account set phone = 'deleted:' || id where phone is null;
update iam_visitor_account set password_hash = '!' where password_hash is null;

alter table if exists iam_visitor_account
    drop constraint if exists iam_visitor_account_deleted_status_check;
alter table if exists iam_visitor_account drop column if exists deleted_at;
alter table if exists iam_visitor_account alter column phone set not null;
alter table if exists iam_visitor_account alter column password_hash set not null;
