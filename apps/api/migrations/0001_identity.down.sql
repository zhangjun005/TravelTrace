-- 回滚首批切片：身份、机构与访问基础
-- 与 0001_identity.up.sql 相反顺序删除

drop trigger if exists trg_iam_supplier_category_authorization_touch_updated_at
    on iam_supplier_category_authorization;
drop trigger if exists trg_iam_visitor_account_touch_updated_at on iam_visitor_account;
drop trigger if exists trg_iam_staff_account_touch_updated_at on iam_staff_account;
drop trigger if exists trg_iam_organization_touch_updated_at on iam_organization;

drop table if exists sys_audit_log;
drop table if exists iam_supplier_category_authorization;
drop table if exists iam_staff_role;
drop table if exists iam_role_permission;
drop table if exists iam_permission;
drop table if exists iam_role;
drop table if exists iam_visitor_status_record;
drop table if exists iam_visitor_account;

alter table if exists iam_organization drop constraint if exists fk_iam_organization_reviewed_by;
drop table if exists iam_staff_account;
drop table if exists iam_organization;
drop table if exists ref_service_category;

drop function if exists sys_touch_updated_at();
