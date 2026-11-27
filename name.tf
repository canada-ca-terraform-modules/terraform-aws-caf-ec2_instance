## Names follow Documentation/Standards/AWS-Naming-and-Tagging-Suffixes.md: <env>-<userDefinedString>-<suffix>
## (ec2 for an EC2 instance, already in the standard), letters, digits and hyphens, case kept.
## aws_instance has no name argument: the name is its Name tag, a value of at most 256 characters with no begin/end rule.
## The base is capped at 252 so that "<base>-ec2" fits 256. The module creates nothing else that is named.
locals {
  name-regex     = "/[^0-9A-Za-z-]/"
  env-compliant  = replace(var.env, local.name-regex, "")
  name-compliant = replace(var.userDefinedString, local.name-regex, "")

  # Truncate, then trim: the cut (or an empty env) can leave a leading/trailing hyphen.
  base-name-auto = trim(substr("${local.env-compliant}-${local.name-compliant}", 0, 252), "-")

  instance-name-custom = trim(substr(replace(try(var.ec2_instance.name, null) != null ? var.ec2_instance.name : "", local.name-regex, ""), 0, 256), "-")
  instance-name        = local.instance-name-custom != "" ? local.instance-name-custom : trim("${local.base-name-auto}-ec2", "-")
}
