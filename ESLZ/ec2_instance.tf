terraform {
  required_version = ">= 1.9"
}

variable "ec2_instances" {
  description = "EC2 instances to deploy, keyed by name"
  type        = any
  default     = {}
}

variable "subnet_ids" {
  description = "Map of VPC config-name to a map of subnet config-name to its ID, e.g. { for k, v in module.vpc : k => v.subnet_ids }. An instance picks a subnet with vpc_key and subnet_key."
  type        = map(map(string))
  default     = {}
}

variable "security_group_ids" {
  description = "Map of security group config-name to its ID, e.g. { for k, v in module.security_group : k => v.id }. An instance picks groups with vpc_security_group_keys."
  type        = map(string)
  default     = {}
}

variable "network_interface_ids" {
  description = "Map of network interface config-name to its ID, e.g. { for k, v in module.network_interface : k => v.id }. An instance attaches them with network_interfaces, keyed by the same names."
  type        = map(string)
  default     = {}
}

variable "instance_profile_names" {
  description = "Map of instance profile config-name to its name, e.g. { for k, v in module.iam_role : k => v.instance_profile_name }. An instance picks one with iam_instance_profile_key."
  type        = map(string)
  default     = {}
}

module "ec2_instance" {
  source   = "github.com/canada-ca-terraform-modules/terraform-aws-caf-ec2_instance.git?ref=v1.0.0"
  for_each = var.ec2_instances

  userDefinedString      = each.key
  env                    = var.env
  subnet_ids             = var.subnet_ids
  security_group_ids     = var.security_group_ids
  network_interface_ids  = var.network_interface_ids
  instance_profile_names = var.instance_profile_names
  user_data              = try(each.value.user_data_file, null) != null ? file("${path.cwd}/${each.value.user_data_file}") : try(each.value.user_data, null)
  ec2_instance           = each.value
  tags                   = var.tags
}
