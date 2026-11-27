## The core, always-created resource: the EC2 instance. aws_instance is the only resource of its prefix. The module makes
## nothing beside it but the attachments of the pre-made interfaces at a device index above 0: interfaces, security
## groups, the instance profile, volumes and addresses are made elsewhere and arrive through the lookup maps (variables.tf)
## or as literal ids.
locals {
  # A literal subnet_id wins; otherwise vpc_key and subnet_key resolve through subnet_ids.
  vpc-key         = try(var.ec2_instance.vpc_key, null)
  subnet-key      = try(var.ec2_instance.subnet_key, null)
  subnet-literal  = try(var.ec2_instance.subnet_id, null)
  subnet-resolved = try(var.subnet_ids[local.vpc-key][local.subnet-key], null)
  subnet-id       = local.subnet-literal != null ? local.subnet-literal : local.subnet-resolved
  subnet-missing  = local.subnet-key != null && local.subnet-literal == null && !contains(keys(try(var.subnet_ids[local.vpc-key], {})), local.subnet-key)

  # Security group keys resolve through security_group_ids and merge with the literal ids.
  security-group-keys    = tolist(try(var.ec2_instance.vpc_security_group_keys, []))
  security-group-missing = [for k in local.security-group-keys : k if !contains(keys(var.security_group_ids), k)]
  security-group-ids = concat(
    tolist(try(var.ec2_instance.vpc_security_group_ids, [])),
    [for k in local.security-group-keys : try(var.security_group_ids[k], null)]
  )

  # A literal iam_instance_profile wins; otherwise iam_instance_profile_key resolves through instance_profile_names.
  profile-literal = try(var.ec2_instance.iam_instance_profile, null)
  profile-key     = try(var.ec2_instance.iam_instance_profile_key, null)
  profile-missing = local.profile-key != null && local.profile-literal == null && !contains(keys(var.instance_profile_names), local.profile-key)
  instance-profile = local.profile-literal != null ? local.profile-literal : (
    local.profile-key != null ? try(var.instance_profile_names[local.profile-key], null) : null
  )

  # The key of each entry of network_interfaces is its key in network_interface_ids; a literal network_interface_id wins.
  network-interfaces = {
    for k, v in try(var.ec2_instance.network_interfaces, {}) : k => {
      device_index         = v.device_index
      network_interface_id = try(v.network_interface_id, null) != null ? v.network_interface_id : try(var.network_interface_ids[k], null)
      network_card_index   = try(v.network_card_index, null)
    }
  }
  # The provider takes the primary interface (device index 0 of network card 0) on the instance and every other one as an
  # attachment (the network_interface block is deprecated).
  network-interface-primary-keys = [for k, v in local.network-interfaces : k if v.device_index == 0 && coalesce(v.network_card_index, 0) == 0]
  network-attachments            = { for k, v in local.network-interfaces : k => v if !contains(local.network-interface-primary-keys, k) }
  network-interface-slots        = [for k, v in local.network-interfaces : "${coalesce(v.network_card_index, 0)}/${v.device_index}"]
  network-interface-unsupported  = [for k, v in try(var.ec2_instance.network_interfaces, {}) : k if try(v.delete_on_termination, null) != null]
  network-interface-missing = [
    for k, v in try(var.ec2_instance.network_interfaces, {}) : k
    if try(v.network_interface_id, null) == null && !contains(keys(var.network_interface_ids), k)
  ]

  primary-interface         = try(var.ec2_instance.primary_network_interface, null)
  primary-interface-key     = try(local.primary-interface.network_interface_key, null)
  primary-interface-literal = try(local.primary-interface.network_interface_id, null)
  primary-interface-missing = local.primary-interface != null && local.primary-interface-literal == null && (local.primary-interface-key == null || !contains(keys(var.network_interface_ids), local.primary-interface-key))
  primary-interface-id      = local.primary-interface-literal != null ? local.primary-interface-literal : try(var.network_interface_ids[local.primary-interface-key], null)

  # The primary interface is primary_network_interface, or the network_interfaces entry at device index 0.
  primary-entry-id = length(local.network-interface-primary-keys) == 1 ? local.network-interfaces[local.network-interface-primary-keys[0]].network_interface_id : null
  primary-id       = local.primary-interface != null ? local.primary-interface-id : local.primary-entry-id

  has-launch-template = try(var.ec2_instance.launch_template, null) != null
  has-interfaces      = length(local.network-interfaces) > 0 || local.primary-interface != null
}

resource "aws_instance" "this" {
  ami           = try(var.ec2_instance.ami, null)
  instance_type = try(var.ec2_instance.instance_type, null)

  # Networking. With network_interfaces or primary_network_interface the interfaces carry the subnet and the security groups.
  subnet_id                   = local.subnet-id
  availability_zone           = try(var.ec2_instance.availability_zone, null)
  private_ip                  = try(var.ec2_instance.private_ip, null)
  secondary_private_ips       = try(var.ec2_instance.secondary_private_ips, null)
  ipv6_address_count          = try(var.ec2_instance.ipv6_address_count, null)
  ipv6_addresses              = try(var.ec2_instance.ipv6_addresses, null)
  enable_primary_ipv6         = try(var.ec2_instance.enable_primary_ipv6, null)
  associate_public_ip_address = try(var.ec2_instance.associate_public_ip_address, null)
  source_dest_check           = try(var.ec2_instance.source_dest_check, null)
  vpc_security_group_ids      = length(local.security-group-ids) > 0 ? local.security-group-ids : null
  security_groups             = try(var.ec2_instance.security_groups, null)

  # Identity and access
  iam_instance_profile = local.instance-profile
  key_name             = try(var.ec2_instance.key_name, null)

  # Placement
  tenancy                    = try(var.ec2_instance.tenancy, null)
  host_id                    = try(var.ec2_instance.host_id, null)
  host_resource_group_arn    = try(var.ec2_instance.host_resource_group_arn, null)
  placement_group            = try(var.ec2_instance.placement_group, null)
  placement_group_id         = try(var.ec2_instance.placement_group_id, null)
  placement_partition_number = try(var.ec2_instance.placement_partition_number, null)

  # Behaviour
  monitoring                           = try(var.ec2_instance.monitoring, null)
  ebs_optimized                        = try(var.ec2_instance.ebs_optimized, null)
  disable_api_termination              = try(var.ec2_instance.disable_api_termination, null)
  disable_api_stop                     = try(var.ec2_instance.disable_api_stop, null)
  instance_initiated_shutdown_behavior = try(var.ec2_instance.instance_initiated_shutdown_behavior, null)
  hibernation                          = try(var.ec2_instance.hibernation, null)
  get_password_data                    = try(var.ec2_instance.get_password_data, null)
  force_destroy                        = try(var.ec2_instance.force_destroy, null)

  user_data                   = var.user_data
  user_data_base64            = try(var.ec2_instance.user_data_base64, null)
  user_data_replace_on_change = try(var.ec2_instance.user_data_replace_on_change, null)

  # Tags - Merging tags provided by ESLZ with tags provided by the user. Name is last so the naming standard wins.
  tags        = merge(var.tags, try(var.ec2_instance.tags, {}), local.module_tag, { Name = local.instance-name })
  volume_tags = local.volume_tags

  root_block_device {
    delete_on_termination = try(var.ec2_instance.root_block_device.delete_on_termination, null)
    encrypted             = try(var.ec2_instance.root_block_device.encrypted, true)
    iops                  = try(var.ec2_instance.root_block_device.iops, null)
    kms_key_id            = try(var.ec2_instance.root_block_device.kms_key_id, null)
    throughput            = try(var.ec2_instance.root_block_device.throughput, null)
    volume_size           = try(var.ec2_instance.root_block_device.volume_size, null)
    volume_type           = try(var.ec2_instance.root_block_device.volume_type, "gp3")
    tags                  = local.volume_tags == null ? merge(local.volume_base_tags, try(var.ec2_instance.root_block_device.tags, {})) : null
  }

  # IMDSv2 is required unless the caller says otherwise.
  metadata_options {
    http_endpoint               = try(var.ec2_instance.metadata_options.http_endpoint, null)
    http_protocol_ipv6          = try(var.ec2_instance.metadata_options.http_protocol_ipv6, null)
    http_put_response_hop_limit = try(var.ec2_instance.metadata_options.http_put_response_hop_limit, null)
    http_tokens                 = try(var.ec2_instance.metadata_options.http_tokens, "required")
    instance_metadata_tags      = try(var.ec2_instance.metadata_options.instance_metadata_tags, null)
  }

  dynamic "ebs_block_device" {
    for_each = try(var.ec2_instance.ebs_block_devices, [])
    content {
      device_name           = ebs_block_device.value.device_name
      delete_on_termination = try(ebs_block_device.value.delete_on_termination, null)
      encrypted             = try(ebs_block_device.value.encrypted, true)
      iops                  = try(ebs_block_device.value.iops, null)
      kms_key_id            = try(ebs_block_device.value.kms_key_id, null)
      snapshot_id           = try(ebs_block_device.value.snapshot_id, null)
      throughput            = try(ebs_block_device.value.throughput, null)
      volume_size           = try(ebs_block_device.value.volume_size, null)
      volume_type           = try(ebs_block_device.value.volume_type, null)
      tags                  = local.volume_tags == null ? merge(local.volume_base_tags, try(ebs_block_device.value.tags, {})) : null
    }
  }

  dynamic "ephemeral_block_device" {
    for_each = try(var.ec2_instance.ephemeral_block_devices, [])
    content {
      device_name  = ephemeral_block_device.value.device_name
      no_device    = try(ephemeral_block_device.value.no_device, null)
      virtual_name = try(ephemeral_block_device.value.virtual_name, null)
    }
  }

  dynamic "capacity_reservation_specification" {
    for_each = try(var.ec2_instance.capacity_reservation_specification, null) != null ? [var.ec2_instance.capacity_reservation_specification] : []
    content {
      capacity_reservation_preference = try(capacity_reservation_specification.value.capacity_reservation_preference, null)

      dynamic "capacity_reservation_target" {
        for_each = try(capacity_reservation_specification.value.capacity_reservation_target, null) != null ? [capacity_reservation_specification.value.capacity_reservation_target] : []
        content {
          capacity_reservation_id                 = try(capacity_reservation_target.value.capacity_reservation_id, null)
          capacity_reservation_resource_group_arn = try(capacity_reservation_target.value.capacity_reservation_resource_group_arn, null)
        }
      }
    }
  }

  dynamic "cpu_options" {
    for_each = try(var.ec2_instance.cpu_options, null) != null ? [var.ec2_instance.cpu_options] : []
    content {
      amd_sev_snp           = try(cpu_options.value.amd_sev_snp, null)
      core_count            = try(cpu_options.value.core_count, null)
      nested_virtualization = try(cpu_options.value.nested_virtualization, null)
      threads_per_core      = try(cpu_options.value.threads_per_core, null)
    }
  }

  dynamic "credit_specification" {
    for_each = try(var.ec2_instance.credit_specification, null) != null ? [var.ec2_instance.credit_specification] : []
    content {
      cpu_credits = try(credit_specification.value.cpu_credits, null)
    }
  }

  dynamic "enclave_options" {
    for_each = try(var.ec2_instance.enclave_options, null) != null ? [var.ec2_instance.enclave_options] : []
    content {
      enabled = try(enclave_options.value.enabled, null)
    }
  }

  dynamic "instance_market_options" {
    for_each = try(var.ec2_instance.instance_market_options, null) != null ? [var.ec2_instance.instance_market_options] : []
    content {
      market_type = try(instance_market_options.value.market_type, null)

      dynamic "spot_options" {
        for_each = try(instance_market_options.value.spot_options, null) != null ? [instance_market_options.value.spot_options] : []
        content {
          instance_interruption_behavior = try(spot_options.value.instance_interruption_behavior, null)
          max_price                      = try(spot_options.value.max_price, null)
          spot_instance_type             = try(spot_options.value.spot_instance_type, null)
          valid_until                    = try(spot_options.value.valid_until, null)
        }
      }
    }
  }

  # An existing launch template; the module creates none.
  dynamic "launch_template" {
    for_each = local.has-launch-template ? [var.ec2_instance.launch_template] : []
    content {
      id      = try(launch_template.value.id, null)
      name    = try(launch_template.value.name, null)
      version = try(launch_template.value.version, null)
    }
  }

  dynamic "maintenance_options" {
    for_each = try(var.ec2_instance.maintenance_options, null) != null ? [var.ec2_instance.maintenance_options] : []
    content {
      auto_recovery = try(maintenance_options.value.auto_recovery, null)
    }
  }

  # The pre-made interface at device index 0; the others are attached by aws_network_interface_attachment below.
  dynamic "primary_network_interface" {
    for_each = local.primary-id != null ? [local.primary-id] : []
    content {
      network_interface_id = primary_network_interface.value
    }
  }

  dynamic "private_dns_name_options" {
    for_each = try(var.ec2_instance.private_dns_name_options, null) != null ? [var.ec2_instance.private_dns_name_options] : []
    content {
      enable_resource_name_dns_a_record    = try(private_dns_name_options.value.enable_resource_name_dns_a_record, null)
      enable_resource_name_dns_aaaa_record = try(private_dns_name_options.value.enable_resource_name_dns_aaaa_record, null)
      hostname_type                        = try(private_dns_name_options.value.hostname_type, null)
    }
  }

  dynamic "secondary_network_interface" {
    for_each = try(var.ec2_instance.secondary_network_interfaces, [])
    content {
      network_card_index       = secondary_network_interface.value.network_card_index
      secondary_subnet_id      = secondary_network_interface.value.secondary_subnet_id
      delete_on_termination    = try(secondary_network_interface.value.delete_on_termination, null)
      device_index             = try(secondary_network_interface.value.device_index, null)
      interface_type           = try(secondary_network_interface.value.interface_type, null)
      private_ip_address_count = try(secondary_network_interface.value.private_ip_address_count, null)
    }
  }

  dynamic "timeouts" {
    for_each = try(var.ec2_instance.timeouts, null) != null ? [var.ec2_instance.timeouts] : []
    content {
      create = try(timeouts.value.create, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
      read   = try(timeouts.value.read, null)
    }
  }

  lifecycle {
    # The image is only read at creation: a newer image given by the caller must not replace a running instance
    # (a licensed appliance). ignore_changes cannot be conditional, so every instance of the module ignores it, as
    # terraform-aws-caf-linux_virtual_machine does; replacing the instance on purpose is a `-replace` (see the README).
    ignore_changes = [ami]

    precondition {
      condition     = try(var.ec2_instance.volume_tags, null) == null || (try(var.ec2_instance.root_block_device.tags, null) == null && alltrue([for device in try(var.ec2_instance.ebs_block_devices, []) : try(device.tags, null) == null]))
      error_message = "volume_tags owns the tags of every volume: it cannot be set together with root_block_device.tags or the tags of an ebs_block_devices entry."
    }

    precondition {
      condition     = !local.subnet-missing
      error_message = "ec2_instance.subnet_key needs ec2_instance.vpc_key, and the subnet_key must exist under that VPC in subnet_ids."
    }
    precondition {
      condition     = length(local.security-group-missing) == 0
      error_message = "ec2_instance.vpc_security_group_keys not found in security_group_ids: ${join(", ", local.security-group-missing)}."
    }
    precondition {
      condition     = !local.profile-missing
      error_message = "ec2_instance.iam_instance_profile_key ${local.profile-key != null ? local.profile-key : ""} is not a key of instance_profile_names."
    }
    precondition {
      condition     = length(local.network-interface-missing) == 0
      error_message = "ec2_instance.network_interfaces keys not found in network_interface_ids (and without a network_interface_id): ${join(", ", local.network-interface-missing)}."
    }
    precondition {
      condition     = !local.primary-interface-missing
      error_message = "ec2_instance.primary_network_interface needs a network_interface_id, or a network_interface_key that exists in network_interface_ids."
    }
    precondition {
      condition     = length(local.network-interface-unsupported) == 0
      error_message = "ec2_instance.network_interfaces does not take delete_on_termination (the provider fixes it for an interface attached after launch): ${join(", ", local.network-interface-unsupported)}."
    }
    precondition {
      condition     = length(local.network-interface-slots) == length(distinct(local.network-interface-slots)) && length(local.network-interface-primary-keys) <= 1
      error_message = "ec2_instance.network_interfaces must give each interface its own device_index (per network_card_index)."
    }
    precondition {
      condition     = local.primary-interface == null || length(local.network-interface-primary-keys) == 0
      error_message = "The primary interface is given twice: ec2_instance.primary_network_interface and a network_interfaces entry at device_index 0."
    }
    precondition {
      condition     = length(local.network-interfaces) == 0 || local.primary-interface != null || length(local.network-interface-primary-keys) == 1
      error_message = "ec2_instance.network_interfaces needs the primary interface: an entry at device_index 0 (network_card_index 0), or ec2_instance.primary_network_interface."
    }
    precondition {
      condition     = !local.has-interfaces || (local.subnet-id == null && local.subnet-key == null && length(local.security-group-ids) == 0)
      error_message = "With ec2_instance.network_interfaces or primary_network_interface, the interfaces carry the subnet and the security groups: do not set subnet_id, subnet_key, vpc_security_group_ids or vpc_security_group_keys (AWS rejects both on one launch)."
    }
    precondition {
      condition     = try(var.ec2_instance.ami, null) != null || local.has-launch-template
      error_message = "Set ec2_instance.ami (the image has no default), or an ec2_instance.launch_template that supplies it."
    }
    precondition {
      condition     = try(var.ec2_instance.instance_type, null) != null || local.has-launch-template
      error_message = "Set ec2_instance.instance_type (it has no default), or an ec2_instance.launch_template that supplies it."
    }
    precondition {
      condition     = var.user_data == null || try(var.ec2_instance.user_data_base64, null) == null
      error_message = "user_data and ec2_instance.user_data_base64 are mutually exclusive."
    }
  }
}

# The interfaces at a device index above 0 attach once the instance is running, the replacement of the deprecated
# network_interface block. Each key is the key of the entry of network_interfaces.
resource "aws_network_interface_attachment" "this" {
  for_each = local.network-attachments

  instance_id          = aws_instance.this.id
  network_interface_id = each.value.network_interface_id
  device_index         = each.value.device_index
  network_card_index   = each.value.network_card_index
}

# The provider tags an instance's volumes with its default tags only at creation; this data source lets each volume carry them,
# so a later change of the default tags reaches the volumes in place.
data "aws_default_tags" "this" {}
