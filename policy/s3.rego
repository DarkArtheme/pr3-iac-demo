# Запрет публичных ACL для S3 (методичка §4.2.1, синтаксис OPA 1.x)
# Вход: JSON-план Terraform (terraform show -json tfplan.binary > tfplan.json)
package terraform.aws.s3

public_acls := {"public-read", "public-read-write"}

deny contains msg if {
	rc := input.resource_changes[_]
	rc.type == "aws_s3_bucket"
	rc.change.after.acl in public_acls
	msg := sprintf("S3 bucket '%s' has %s ACL", [rc.address, rc.change.after.acl])
}
