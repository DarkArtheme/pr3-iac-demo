# Организационная политика: у каждого ресурса с поддержкой тегов есть тег Environment
package terraform.aws.tags

deny contains msg if {
	rc := input.resource_changes[_]
	"tags" in object.keys(rc.change.after)
	not rc.change.after.tags.Environment
	msg := sprintf("Resource '%s' has no Environment tag", [rc.address])
}
