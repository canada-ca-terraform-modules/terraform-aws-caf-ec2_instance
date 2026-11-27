variable "tags" {
  description = "Tags applied to the instance (merged with ec2_instance.tags)"
  type        = map(string)
  default     = {}
}

variable "env" {
  description = "(Required) env value used in name generation"
  type        = string
}

variable "userDefinedString" {
  description = "(Required) UserDefinedString part of the name of the EC2 instance"
  type        = string
}

variable "subnet_ids" {
  description = "Optional map of VPC key to a map of subnet key to its ID. Resolves ec2_instance.subnet_key within ec2_instance.vpc_key. e.g. { for k, v in module.vpc : k => v.subnet_ids }"
  type        = map(map(string))
  default     = {}
}

variable "security_group_ids" {
  description = "Optional map of security group key to its ID. Resolves ec2_instance.vpc_security_group_keys. e.g. { for k, v in module.security_group : k => v.id }"
  type        = map(string)
  default     = {}
}

variable "network_interface_ids" {
  description = "Optional map of network interface key to its ID. Resolves the keys of ec2_instance.network_interfaces and ec2_instance.primary_network_interface.network_interface_key. e.g. { for k, v in module.network_interface : k => v.id }"
  type        = map(string)
  default     = {}
}

variable "instance_profile_names" {
  description = "Optional map of instance profile key to its name. Resolves ec2_instance.iam_instance_profile_key. e.g. { for k, v in module.iam_role : k => v.instance_profile_name }"
  type        = map(string)
  default     = {}
}

variable "user_data" {
  description = "Plain-text user data for the instance (cloud-init, a shell script or a bootstrap setting). Mutually exclusive with ec2_instance.user_data_base64."
  type        = string
  default     = null
}

variable "ec2_instance" {
  description = "(Required) Object describing the EC2 instance (see TFVars Parameters in the README). Optional `name` key overrides the auto-derived \"<env>-<userDefinedString>-ec2\" Name tag value."
  type        = any
  default     = {}
}
