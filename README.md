# terraform-aws-caf-ec2_instance

CAF-compliant Terraform module for one AWS EC2 instance (`aws_instance`) per module instance, built from interfaces, an instance profile and an image made or chosen beforehand. Aligned with aws provider `~> 6.68` (tested against `6.71.0`): every `aws_instance` argument and nested block is reachable through the single `ec2_instance` object.

It complements `terraform-aws-caf-linux_virtual_machine`, it does not replace it. That module bundles the security group, the IAM role and profile, the key pair, data volumes, an Elastic IP and a launch template with the instance, which suits a Linux VM that owns all of them. This module creates the instance alone and takes the rest as inputs, which suits an appliance whose interfaces, groups and role have their own lifecycle: a network appliance with several pre-made interfaces.

## Scope

| Always created | Created when the key is set |
| --- | --- |
| `aws_instance` | `aws_network_interface_attachment` for each `network_interfaces` entry above device index 0; the blocks of the instance (see TFVars Parameters) |

`aws_instance` is the only resource of the `aws_instance` prefix in provider 6.71.0 (checked with `scripts/coverage_check.sh`), so there is nothing to exclude inside the prefix.

Resources the module does not create, because they have their own lifecycle and a sibling module (or the caller) owns them. Each reaches the instance as a literal ID or through a lookup map:

- Network interfaces (`aws_network_interface`), security groups, the IAM role and instance profile, Elastic IPs, key pairs, EBS data volumes and attachments, launch templates.
- `aws_instance` `region` argument: set the region on the provider.

Secure defaults: IMDSv2 required, encrypted gp3 root and inline data volumes. No image, no instance type, no public IP and no network default: the caller says what the instance runs on and where it attaches.

## Usage

### ESLZ module block (`ESLZ/ec2_instance.tf`)

```hcl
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
```

Config is always a map keyed by name. See [`ESLZ/ec2_instance.tfvars`](ESLZ/ec2_instance.tfvars) for the full set of `ec2_instance` object parameters.

The lookup maps resolve foreign keys inside the module. Pass them straight from the modules that own the resources:

```hcl
subnet_ids             = { for k, v in module.vpc : k => v.subnet_ids }
security_group_ids     = { for k, v in module.security_group : k => v.id }
network_interface_ids  = { for k, v in module.network_interface : k => v.id }
instance_profile_names = { for k, v in module.iam_role : k => v.instance_profile_name }
```

A literal ID in the object (`subnet_id`, `vpc_security_group_ids`, `iam_instance_profile`, `network_interface_id`) wins over its key and stays available for a resource outside the composition. A key missing from its map fails the plan with a message naming the key.

### Appliance with several interfaces

Three interfaces made beforehand, attached by device index (0 management, 1 private, 2 public), an instance profile, the owner's image, an encrypted 60 GB gp3 root volume, bootstrap user data and termination protection:

```hcl
ec2_instances = {
  app-1a = {
    ami                      = "ami-0123456789abcdef0"
    instance_type            = "m5.large"
    iam_instance_profile_key = "app-1a"
    disable_api_termination  = true
    root_block_device        = { volume_size = 60 }
    network_interfaces = {
      app-1a-mgmt    = { device_index = 0 }
      app-1a-private = { device_index = 1 }
      app-1a-public  = { device_index = 2 }
    }
    user_data = "bootstrap-bucket=example-bootstrap/app-1a"
  }
}
```

The keys of `network_interfaces` are keys of `network_interface_ids`. The entry at `device_index` 0 (network card 0) is the primary interface of the instance (`primary_network_interface`; give it there instead, not both); every other entry is attached with an `aws_network_interface_attachment` as soon as the instance is running, which is the provider's replacement of the deprecated `network_interface` block. So the primary interface exists at launch and the others a few seconds after: an appliance that reads all its interfaces in the first seconds of its boot must be tested for it. Changing from the block to the attachments does not replace an instance that was made with the block, but its attachments are new to the state: import each (`eni-attach-` id) before the apply, or AWS refuses to attach an interface that is already attached. A later change of the primary interface replaces the instance. `delete_on_termination` is not accepted: the provider fixes it for an attached interface. IMDSv2 is required by default. With `network_interfaces` or `primary_network_interface` the interfaces carry the subnet and the security groups, so a precondition rejects `subnet_id`, `subnet_key`, `vpc_security_group_ids` and `vpc_security_group_keys` beside them (AWS refuses both on one launch). The private address, the source and destination check and the groups belong to the interfaces.

## Naming

`aws_instance` has no name argument: the name is the `Name` tag, `<env>-<userDefinedString>-<suffix>` with the suffix `ec2` from `Documentation/Standards/AWS-Naming-and-Tagging-Suffixes.md` (already listed there). Letters, digits and hyphens are kept with their case, anything else is stripped. A tag value holds at most 256 characters with no begin or end rule; the base is cut at 252 characters so the suffix fits, and a hyphen the cut or an empty `env` leaves is trimmed. Set `ec2_instance.name` to replace the whole name (same sanitizing, cut at 256). The `Name` tag always wins over a `Name` in `tags` or `ec2_instance.tags`. The boundaries (minimum, maximum, the cut, a hyphen at the cut, an empty `env`, a custom name) are test runs in `tests/naming.tftest.hcl`.

## Image changes

The instance ignores changes to its image (`lifecycle { ignore_changes = [ami] }`), as `terraform-aws-caf-linux_virtual_machine` does. A newer image given in `ec2_instance.ami` shows no change in the plan for an existing instance, so a licensed appliance is never replaced by an image update; only an instance created afterwards uses it. `ignore_changes` cannot be conditional in Terraform, so every instance of the module ignores the image. Other arguments still change the instance as usual.

A change to `user_data` is not ignored: for a running instance the provider stops and starts it in place (or replaces it with `user_data_replace_on_change`), so read the plan before changing the bootstrap setting of a licensed appliance.

To move an instance to a newer image on purpose, replace it:

1. Set the new ID in `ec2_instance.ami`.
2. Apply with the instance named in `-replace`: `terragrunt apply -replace='module.ec2_instance["<key>"].aws_instance.this'` from a blueprint, or `tofu apply -replace='aws_instance.this'` when the module is used on its own. Read the plan first: it must show only the instance replaced.

The replacement destroys the old instance and its root volume, and the private IP changes unless the interface (or `private_ip`) pins it. A licensed appliance also needs its licence moved to the new instance. Termination protection (`disable_api_termination`) also blocks Terraform: destroying or replacing the instance fails while it is on, unless `force_destroy = true` (the provider then lifts the protection before terminating). Turn it off in a first apply, then replace.

## TFVars Parameters

### Instance (`ec2_instance`)

| Key | Type | Required | Default |
| --- | --- | --- | --- |
| name | string, custom Name tag (letters, digits, hyphens; case kept) | No | `<env>-<userDefinedString>-ec2` |
| ami | AMI ID; read only when the instance is created (see Image changes) | One of `ami` or `launch_template` | n/a |
| instance_type | string | One of `instance_type` or `launch_template` | n/a |
| vpc_key | key in `subnet_ids` | With `subnet_key` | n/a |
| subnet_key | key of a subnet under `vpc_key` in `subnet_ids` | One of `subnet_key` or `subnet_id`, unless interfaces are used | n/a |
| subnet_id | literal subnet ID, wins over `subnet_key` | See above | n/a |
| vpc_security_group_keys | list of keys of `security_group_ids` | No | [] |
| vpc_security_group_ids | list of literal SG IDs, merged with the keys | No | [] |
| security_groups | list of SG names (default VPC only) | No | provider default |
| iam_instance_profile_key | key of `instance_profile_names` | No | null |
| iam_instance_profile | literal instance profile name, wins over the key | No | null |
| key_name | existing key pair name | No | null |
| associate_public_ip_address, availability_zone, private_ip, secondary_private_ips, ipv6_address_count, ipv6_addresses, enable_primary_ipv6, source_dest_check | see provider docs | No | provider default |
| monitoring, ebs_optimized, disable_api_termination, disable_api_stop, instance_initiated_shutdown_behavior, hibernation, get_password_data, force_destroy | see provider docs; `disable_api_termination = true` is termination protection | No | provider default |
| tenancy, host_id, host_resource_group_arn, placement_group, placement_group_id, placement_partition_number | see provider docs | No | provider default |
| user_data_base64, user_data_replace_on_change | see provider docs; `user_data_base64` and the `user_data` variable are mutually exclusive | No | null |
| volume_tags | map of strings: tags of every volume, merged over the provider's default tags and the module's `tags`; cannot be set with a block device's `tags` | No | null (each block device carries the default and module tags instead) |
| tags | map of strings, merged with the `tags` variable | No | {} |
| root_block_device | `delete_on_termination`, `encrypted`, `iops`, `kms_key_id`, `throughput`, `volume_size`, `volume_type`, `tags` (merged over the provider's default tags and the module's `tags`, its own winning) | No | `encrypted = true`, `volume_type = "gp3"` |
| ebs_block_devices | list of `device_name` (required), `delete_on_termination`, `encrypted` (default true), `iops`, `kms_key_id`, `snapshot_id`, `throughput`, `volume_size`, `volume_type`, `tags` (merged as for `root_block_device`) | No | [] |
| ephemeral_block_devices | list of `device_name` (required), `no_device`, `virtual_name` | No | [] |
| metadata_options | `http_endpoint`, `http_protocol_ipv6`, `http_put_response_hop_limit`, `http_tokens`, `instance_metadata_tags` | No | `http_tokens = "required"` |
| cpu_options | `amd_sev_snp`, `core_count`, `nested_virtualization`, `threads_per_core` | No | absent |
| credit_specification | `cpu_credits` | No | absent |
| enclave_options | `enabled` | No | absent |
| maintenance_options | `auto_recovery` | No | absent |
| private_dns_name_options | `enable_resource_name_dns_a_record`, `enable_resource_name_dns_aaaa_record`, `hostname_type` | No | absent |
| capacity_reservation_specification | `capacity_reservation_preference`, `capacity_reservation_target.{capacity_reservation_id,capacity_reservation_resource_group_arn}` | No | absent |
| instance_market_options | `market_type`, `spot_options.{instance_interruption_behavior,max_price,spot_instance_type,valid_until}` | No | absent |
| launch_template | `id` or `name`, `version` of an existing launch template; it may supply `ami` and `instance_type` | No | absent |
| timeouts | `create`, `update`, `delete`, `read` | No | absent |

### Network interfaces

| Key | Type | Required | Default |
| --- | --- | --- | --- |
| network_interfaces | map of name to `{ device_index (required), network_interface_id, network_card_index }`; the name is the key in `network_interface_ids`, a literal `network_interface_id` wins; the entry at device index 0 is the primary interface, the others are attached (see Usage) | No | {} |
| primary_network_interface | `network_interface_key` (key of `network_interface_ids`) or `network_interface_id` | No | absent |
| secondary_network_interfaces | list of `network_card_index` and `secondary_subnet_id` (required), `delete_on_termination`, `device_index`, `interface_type`, `private_ip_address_count` | No | [] |

### Variables

| Variable | Type | Resolves |
| --- | --- | --- |
| env, userDefinedString | string | the Name tag |
| tags | map of strings | tags of the instance |
| user_data | string, plain text | `user_data` of the instance |
| subnet_ids | map of VPC key to a map of subnet key to ID | `vpc_key` and `subnet_key` |
| security_group_ids | map of key to ID | `vpc_security_group_keys` |
| network_interface_ids | map of key to ID | the keys of `network_interfaces` and `primary_network_interface.network_interface_key` |
| instance_profile_names | map of key to name | `iam_instance_profile_key` |

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.68 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.71.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_instance.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance) | resource |
| [aws_network_interface_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/network_interface_attachment) | resource |
| [aws_default_tags.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/default_tags) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_ec2_instance"></a> [ec2\_instance](#input\_ec2\_instance) | (Required) Object describing the EC2 instance (see TFVars Parameters in the README). Optional `name` key overrides the auto-derived "<env>-<userDefinedString>-ec2" Name tag value. | `any` | `{}` | no |
| <a name="input_env"></a> [env](#input\_env) | (Required) env value used in name generation | `string` | n/a | yes |
| <a name="input_instance_profile_names"></a> [instance\_profile\_names](#input\_instance\_profile\_names) | Optional map of instance profile key to its name. Resolves ec2\_instance.iam\_instance\_profile\_key. e.g. { for k, v in module.iam\_role : k => v.instance\_profile\_name } | `map(string)` | `{}` | no |
| <a name="input_network_interface_ids"></a> [network\_interface\_ids](#input\_network\_interface\_ids) | Optional map of network interface key to its ID. Resolves the keys of ec2\_instance.network\_interfaces and ec2\_instance.primary\_network\_interface.network\_interface\_key. e.g. { for k, v in module.network\_interface : k => v.id } | `map(string)` | `{}` | no |
| <a name="input_security_group_ids"></a> [security\_group\_ids](#input\_security\_group\_ids) | Optional map of security group key to its ID. Resolves ec2\_instance.vpc\_security\_group\_keys. e.g. { for k, v in module.security\_group : k => v.id } | `map(string)` | `{}` | no |
| <a name="input_subnet_ids"></a> [subnet\_ids](#input\_subnet\_ids) | Optional map of VPC key to a map of subnet key to its ID. Resolves ec2\_instance.subnet\_key within ec2\_instance.vpc\_key. e.g. { for k, v in module.vpc : k => v.subnet\_ids } | `map(map(string))` | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to the instance (merged with ec2\_instance.tags) | `map(string)` | `{}` | no |
| <a name="input_userDefinedString"></a> [userDefinedString](#input\_userDefinedString) | (Required) UserDefinedString part of the name of the EC2 instance | `string` | n/a | yes |
| <a name="input_user_data"></a> [user\_data](#input\_user\_data) | Plain-text user data for the instance (cloud-init, a shell script or a bootstrap setting). Mutually exclusive with ec2\_instance.user\_data\_base64. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_arn"></a> [arn](#output\_arn) | Returns the ARN of the instance |
| <a name="output_availability_zone"></a> [availability\_zone](#output\_availability\_zone) | Availability zone the instance runs in |
| <a name="output_iam_instance_profile_name"></a> [iam\_instance\_profile\_name](#output\_iam\_instance\_profile\_name) | Name of the instance profile attached to the instance (null when none) |
| <a name="output_id"></a> [id](#output\_id) | Returns the ID of the instance |
| <a name="output_name"></a> [name](#output\_name) | Returns the Name tag of the instance |
| <a name="output_network_interface_attachments"></a> [network\_interface\_attachments](#output\_network\_interface\_attachments) | Map of key of ec2\_instance.network\_interfaces to its device\_index and network\_interface\_id, for the interfaces attached after the instance runs (every one above the primary interface) |
| <a name="output_object"></a> [object](#output\_object) | Returns the full aws\_instance resource object |
| <a name="output_primary_network_interface_id"></a> [primary\_network\_interface\_id](#output\_primary\_network\_interface\_id) | ID of the primary network interface |
| <a name="output_private_ip"></a> [private\_ip](#output\_private\_ip) | Private IPv4 address of the instance |
| <a name="output_public_ip"></a> [public\_ip](#output\_public\_ip) | Auto-assigned public IPv4 address of the instance (null when none) |
<!-- END_TF_DOCS -->
