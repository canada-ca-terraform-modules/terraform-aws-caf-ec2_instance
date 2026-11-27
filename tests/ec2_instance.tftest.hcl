# One run per feature, proving both presence (when configured) and absence (when not). The base object is the smallest valid
# instance; an appliance with three interfaces is its own run.
# A rejection run breaks only the rule it names and sits beside an accepting run of the same fixture.
# An argument the module passes through unchanged (instance_type, monitoring, ...) has no absence to observe in a plan:
# an unset optional argument is unknown until the provider answers, so only the blocks and the resources test their absence.

mock_provider "aws" {}

variables {
  env               = "Dev"
  userDefinedString = "myapp"
  tags              = { environment = "test" }
  subnet_ids        = { main = { app = "subnet-0123456789abcdef0", web = "subnet-0123456789abcdef1" } }
  security_group_ids = {
    app = "sg-0123456789abcdef0"
    web = "sg-0123456789abcdef1"
  }
  network_interface_ids = {
    Dev-app-mgmt    = "eni-0123456789abcdef0"
    Dev-app-private = "eni-0123456789abcdef1"
    Dev-app-public  = "eni-0123456789abcdef2"
  }
  instance_profile_names = { app = "Dev-app-profile" }
  ec2_instance = {
    ami           = "ami-0123456789abcdef0"
    instance_type = "t3.micro"
    vpc_key       = "main"
    subnet_key    = "app"
  }
}

# ---------------------------------------------------------------------------
# an appliance with three interfaces: pre-made interfaces by device index, an instance profile, the owner's image, IMDSv2,
# an encrypted 60 GB gp3 root volume, bootstrap user data and termination protection
# ---------------------------------------------------------------------------
run "appliance_instance_is_expressible" {
  command = plan

  variables {
    user_data = "bootstrap-bucket=example-bootstrap/app-1a"
    ec2_instance = {
      ami                      = "ami-0fedcba9876543210"
      instance_type            = "m5.large"
      iam_instance_profile_key = "app"
      disable_api_termination  = true
      root_block_device        = { volume_size = 60 }
      network_interfaces = {
        Dev-app-mgmt    = { device_index = 0 }
        Dev-app-private = { device_index = 1 }
        Dev-app-public  = { device_index = 2 }
      }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0123456789abcdef0"
    error_message = "The management interface must be the primary interface of the instance (device index 0)"
  }
  assert {
    condition     = { for k, a in aws_network_interface_attachment.this : k => [a.device_index, a.network_interface_id] } == { Dev-app-private = [1, "eni-0123456789abcdef1"], Dev-app-public = [2, "eni-0123456789abcdef2"] }
    error_message = "The private and public interfaces must attach at device index 1 and 2, with the addresses of their interfaces"
  }
  assert {
    condition     = length(aws_instance.this.network_interface) == 0
    error_message = "The deprecated network_interface block must not be used"
  }
  assert {
    condition     = output.network_interface_attachments == { Dev-app-private = { device_index = 1, network_interface_id = "eni-0123456789abcdef1" }, Dev-app-public = { device_index = 2, network_interface_id = "eni-0123456789abcdef2" } }
    error_message = "The network_interface_attachments output must list the interfaces attached above the primary one"
  }
  assert {
    condition     = aws_instance.this.iam_instance_profile == "Dev-app-profile"
    error_message = "The instance profile must resolve through instance_profile_names"
  }
  assert {
    condition     = aws_instance.this.ami == "ami-0fedcba9876543210" && aws_instance.this.instance_type == "m5.large"
    error_message = "The image and the instance type come from the caller"
  }
  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "required"
    error_message = "IMDSv2 must be required"
  }
  assert {
    condition     = aws_instance.this.root_block_device[0].encrypted && aws_instance.this.root_block_device[0].volume_type == "gp3" && aws_instance.this.root_block_device[0].volume_size == 60
    error_message = "The root volume must be an encrypted 60 GB gp3 volume"
  }
  assert {
    condition     = aws_instance.this.user_data == "bootstrap-bucket=example-bootstrap/app-1a"
    error_message = "The plain-text user data must reach the instance"
  }
  assert {
    condition     = aws_instance.this.disable_api_termination == true
    error_message = "Termination protection must be on"
  }
}

# ---------------------------------------------------------------------------
# secure defaults, and the image and instance type the caller must give
# ---------------------------------------------------------------------------
run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "required"
    error_message = "IMDSv2 must be required by default"
  }
  assert {
    condition     = aws_instance.this.root_block_device[0].encrypted && aws_instance.this.root_block_device[0].volume_type == "gp3"
    error_message = "The root volume must be encrypted gp3 by default"
  }
  assert {
    condition     = aws_instance.this.ami == "ami-0123456789abcdef0" && aws_instance.this.instance_type == "t3.micro"
    error_message = "The image and instance type must be the caller's"
  }
}

run "root_volume_and_imds_are_overridable" {
  command = plan

  variables {
    ec2_instance = {
      ami               = "ami-0123456789abcdef0"
      instance_type     = "t3.micro"
      root_block_device = { volume_size = 30, volume_type = "gp2", encrypted = false, kms_key_id = "arn:aws:kms:ca-central-1:111122223333:key/11111111-2222-3333-4444-555555555555", delete_on_termination = false, tags = { disk = "root" } }
      metadata_options  = { http_tokens = "optional", http_put_response_hop_limit = 2, http_endpoint = "enabled", http_protocol_ipv6 = "disabled", instance_metadata_tags = "enabled" }
    }
  }

  assert {
    condition     = aws_instance.this.root_block_device[0].volume_size == 30 && aws_instance.this.root_block_device[0].volume_type == "gp2" && aws_instance.this.root_block_device[0].encrypted == false && aws_instance.this.root_block_device[0].delete_on_termination == false
    error_message = "root_block_device must be overridable"
  }
  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "optional" && aws_instance.this.metadata_options[0].http_put_response_hop_limit == 2 && aws_instance.this.metadata_options[0].instance_metadata_tags == "enabled"
    error_message = "metadata_options must be overridable"
  }
}

run "image_is_required" {
  command = plan

  variables {
    ec2_instance = {
      instance_type = "t3.micro"
    }
  }

  expect_failures = [aws_instance.this]
}

run "instance_type_is_required" {
  command = plan

  variables {
    ec2_instance = {
      ami = "ami-0123456789abcdef0"
    }
  }

  expect_failures = [aws_instance.this]
}

run "launch_template_supplies_image_and_instance_type" {
  command = plan

  variables {
    ec2_instance = {
      launch_template = { id = "lt-0123456789abcdef0", version = "$Default" }
    }
  }

  assert {
    condition     = length(aws_instance.this.launch_template) == 1 && aws_instance.this.launch_template[0].id == "lt-0123456789abcdef0" && aws_instance.this.launch_template[0].version == "$Default"
    error_message = "An existing launch template must be referenced"
  }
}

run "launch_template_is_absent_by_default" {
  command = plan

  assert {
    condition     = length(aws_instance.this.launch_template) == 0
    error_message = "No launch template must be set unless configured"
  }
}

# ---------------------------------------------------------------------------
# subnet: a literal wins, otherwise vpc_key and subnet_key resolve through subnet_ids
# ---------------------------------------------------------------------------
run "subnet_resolves_through_the_lookup_map" {
  command = plan

  assert {
    condition     = aws_instance.this.subnet_id == "subnet-0123456789abcdef0"
    error_message = "subnet_key must resolve within vpc_key through subnet_ids"
  }
}

run "literal_subnet_wins_over_the_key" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      vpc_key       = "main"
      subnet_key    = "app"
      subnet_id     = "subnet-0aaaaaaaaaaaaaaaa"
    }
  }

  assert {
    condition     = aws_instance.this.subnet_id == "subnet-0aaaaaaaaaaaaaaaa"
    error_message = "A literal subnet_id must win over subnet_key"
  }
}

run "unknown_subnet_key_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      vpc_key       = "main"
      subnet_key    = "nope"
    }
  }

  expect_failures = [aws_instance.this]
}

run "subnet_key_without_vpc_key_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      subnet_key    = "app"
    }
  }

  expect_failures = [aws_instance.this]
}

# ---------------------------------------------------------------------------
# security groups: literal ids and keys resolved through security_group_ids
# ---------------------------------------------------------------------------
run "security_groups_resolve_through_the_lookup_map_and_merge_with_literals" {
  command = plan

  variables {
    ec2_instance = {
      ami                     = "ami-0123456789abcdef0"
      instance_type           = "t3.micro"
      vpc_key                 = "main"
      subnet_key              = "app"
      vpc_security_group_keys = ["app", "web"]
      vpc_security_group_ids  = ["sg-0aaaaaaaaaaaaaaaa"]
    }
  }

  assert {
    condition     = aws_instance.this.vpc_security_group_ids == toset(["sg-0123456789abcdef0", "sg-0123456789abcdef1", "sg-0aaaaaaaaaaaaaaaa"])
    error_message = "Security group keys and literal ids must merge"
  }
}

run "unknown_security_group_key_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami                     = "ami-0123456789abcdef0"
      instance_type           = "t3.micro"
      vpc_key                 = "main"
      subnet_key              = "app"
      vpc_security_group_keys = ["nope"]
    }
  }

  expect_failures = [aws_instance.this]
}

# ---------------------------------------------------------------------------
# network interfaces: attached by device index, the key resolving through network_interface_ids
# ---------------------------------------------------------------------------
run "network_interfaces_are_absent_by_default" {
  command = plan

  assert {
    condition     = length(aws_instance.this.network_interface) == 0 && length(aws_instance.this.primary_network_interface) == 0 && length(aws_instance.this.secondary_network_interface) == 0 && length(aws_network_interface_attachment.this) == 0
    error_message = "No network interface block or attachment must exist unless configured"
  }
}

run "network_interface_literal_id_wins_over_the_key" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      network_interfaces = {
        Dev-app-mgmt    = { device_index = 0, network_interface_id = "eni-0aaaaaaaaaaaaaaaa", network_card_index = 0 }
        Dev-app-private = { device_index = 1, network_interface_id = "eni-0bbbbbbbbbbbbbbbb", network_card_index = 0 }
      }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0aaaaaaaaaaaaaaaa"
    error_message = "A literal network_interface_id must win over the lookup for the primary interface"
  }
  assert {
    condition     = aws_network_interface_attachment.this["Dev-app-private"].network_interface_id == "eni-0bbbbbbbbbbbbbbbb" && aws_network_interface_attachment.this["Dev-app-private"].network_card_index == 0
    error_message = "A literal network_interface_id must win over the lookup for an attached interface, and its network card index must pass through"
  }
}

run "network_interfaces_attach_by_device_index_whatever_their_keys" {
  command = plan

  variables {
    network_interface_ids = { a-public = "eni-0123456789abcdef2", b-mgmt = "eni-0123456789abcdef0", c-private = "eni-0123456789abcdef1" }
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      network_interfaces = {
        a-public  = { device_index = 2 }
        b-mgmt    = { device_index = 0 }
        c-private = { device_index = 1 }
      }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0123456789abcdef0"
    error_message = "The interface at device index 0 is the primary interface, not the first key"
  }
  assert {
    condition     = { for a in values(aws_network_interface_attachment.this) : a.device_index => a.network_interface_id } == { 1 = "eni-0123456789abcdef1", 2 = "eni-0123456789abcdef2" }
    error_message = "Every other interface must attach at its own device index"
  }
}

run "network_interface_delete_on_termination_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      network_interfaces = {
        Dev-app-mgmt    = { device_index = 0 }
        Dev-app-private = { device_index = 1, delete_on_termination = false }
      }
    }
  }

  expect_failures = [aws_instance.this]
}

run "network_interfaces_without_a_primary_are_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      network_interfaces = {
        Dev-app-private = { device_index = 1 }
      }
    }
  }

  expect_failures = [aws_instance.this]
}

run "two_primary_interfaces_are_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami                       = "ami-0123456789abcdef0"
      instance_type             = "t3.micro"
      primary_network_interface = { network_interface_key = "Dev-app-mgmt" }
      network_interfaces = {
        Dev-app-private = { device_index = 0 }
      }
    }
  }

  expect_failures = [aws_instance.this]
}

run "primary_network_interface_beside_attached_interfaces_is_accepted" {
  command = plan

  variables {
    ec2_instance = {
      ami                       = "ami-0123456789abcdef0"
      instance_type             = "t3.micro"
      primary_network_interface = { network_interface_key = "Dev-app-mgmt" }
      network_interfaces = {
        Dev-app-private = { device_index = 1 }
      }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0123456789abcdef0" && aws_network_interface_attachment.this["Dev-app-private"].device_index == 1
    error_message = "primary_network_interface and network_interfaces at a later device index must combine"
  }
}

run "network_interface_outside_the_lookup_map_with_a_literal_id_is_accepted" {
  command = plan

  variables {
    network_interface_ids = {}
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      network_interfaces = {
        external = { device_index = 0, network_interface_id = "eni-0aaaaaaaaaaaaaaaa" }
      }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0aaaaaaaaaaaaaaaa"
    error_message = "An interface outside the composition must be reachable by its literal id"
  }
}

run "unknown_network_interface_key_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      network_interfaces = {
        Dev-app-nope = { device_index = 0 }
      }
    }
  }

  expect_failures = [aws_instance.this]
}

run "network_interfaces_with_an_instance_level_subnet_are_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      vpc_key       = "main"
      subnet_key    = "app"
      network_interfaces = {
        Dev-app-mgmt = { device_index = 0 }
      }
    }
  }

  expect_failures = [aws_instance.this]
}

run "network_interfaces_with_instance_level_security_groups_are_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami                    = "ami-0123456789abcdef0"
      instance_type          = "t3.micro"
      vpc_security_group_ids = ["sg-0123456789abcdef0"]
      network_interfaces = {
        Dev-app-mgmt = { device_index = 0 }
      }
    }
  }

  expect_failures = [aws_instance.this]
}

run "primary_network_interface_resolves_by_key" {
  command = plan

  variables {
    ec2_instance = {
      ami                       = "ami-0123456789abcdef0"
      instance_type             = "t3.micro"
      primary_network_interface = { network_interface_key = "Dev-app-mgmt" }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0123456789abcdef0"
    error_message = "primary_network_interface.network_interface_key must resolve through network_interface_ids"
  }
}

run "primary_network_interface_literal_id_wins" {
  command = plan

  variables {
    ec2_instance = {
      ami                       = "ami-0123456789abcdef0"
      instance_type             = "t3.micro"
      primary_network_interface = { network_interface_key = "Dev-app-mgmt", network_interface_id = "eni-0aaaaaaaaaaaaaaaa" }
    }
  }

  assert {
    condition     = one(aws_instance.this.primary_network_interface).network_interface_id == "eni-0aaaaaaaaaaaaaaaa"
    error_message = "A literal network_interface_id must win over the key"
  }
}

run "unknown_primary_network_interface_key_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami                       = "ami-0123456789abcdef0"
      instance_type             = "t3.micro"
      primary_network_interface = { network_interface_key = "nope" }
    }
  }

  expect_failures = [aws_instance.this]
}

run "secondary_network_interfaces_are_rendered" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      vpc_key       = "main"
      subnet_key    = "app"
      secondary_network_interfaces = [
        { network_card_index = 1, secondary_subnet_id = "subnet-0123456789abcdef1", device_index = 1, interface_type = "secondary", private_ip_address_count = 1, delete_on_termination = true }
      ]
    }
  }

  assert {
    condition     = one(aws_instance.this.secondary_network_interface).secondary_subnet_id == "subnet-0123456789abcdef1" && one(aws_instance.this.secondary_network_interface).network_card_index == 1
    error_message = "secondary_network_interfaces must render secondary_network_interface blocks"
  }
}

# ---------------------------------------------------------------------------
# instance profile: a literal name wins, otherwise the key resolves through instance_profile_names
# ---------------------------------------------------------------------------
run "instance_profile_is_absent_by_default" {
  command = plan

  assert {
    condition     = output.iam_instance_profile_name == null
    error_message = "No instance profile must be attached unless configured"
  }
}

run "instance_profile_literal_name_wins_over_the_key" {
  command = plan

  variables {
    ec2_instance = {
      ami                      = "ami-0123456789abcdef0"
      instance_type            = "t3.micro"
      iam_instance_profile     = "existing-profile"
      iam_instance_profile_key = "app"
    }
  }

  assert {
    condition     = aws_instance.this.iam_instance_profile == "existing-profile" && output.iam_instance_profile_name == "existing-profile"
    error_message = "A literal iam_instance_profile must win over the key"
  }
}

run "unknown_instance_profile_key_is_rejected" {
  command = plan

  variables {
    ec2_instance = {
      ami                      = "ami-0123456789abcdef0"
      instance_type            = "t3.micro"
      iam_instance_profile_key = "nope"
    }
  }

  expect_failures = [aws_instance.this]
}

# ---------------------------------------------------------------------------
# user data: plain text through the variable, or base64 in the object, not both
# ---------------------------------------------------------------------------
run "user_data_is_unset_by_default" {
  command = plan

  assert {
    condition     = aws_instance.this.user_data == null
    error_message = "No plain-text user data must be set unless configured"
  }
}

run "user_data_base64_is_passed_through" {
  command = plan

  variables {
    ec2_instance = {
      ami                         = "ami-0123456789abcdef0"
      instance_type               = "t3.micro"
      user_data_base64            = "dm1zZXJpZXM="
      user_data_replace_on_change = true
    }
  }

  assert {
    condition     = aws_instance.this.user_data_base64 == "dm1zZXJpZXM=" && aws_instance.this.user_data_replace_on_change == true
    error_message = "user_data_base64 must reach the instance"
  }
}

run "user_data_and_user_data_base64_are_exclusive" {
  command = plan

  variables {
    user_data = "plain"
    ec2_instance = {
      ami              = "ami-0123456789abcdef0"
      instance_type    = "t3.micro"
      user_data_base64 = "dm1zZXJpZXM="
    }
  }

  expect_failures = [aws_instance.this]
}

# ---------------------------------------------------------------------------
# termination protection
# ---------------------------------------------------------------------------
run "termination_protection_can_be_turned_on" {
  command = plan

  variables {
    ec2_instance = {
      ami                     = "ami-0123456789abcdef0"
      instance_type           = "t3.micro"
      disable_api_termination = true
      disable_api_stop        = true
    }
  }

  assert {
    condition     = aws_instance.this.disable_api_termination == true && aws_instance.this.disable_api_stop == true
    error_message = "disable_api_termination and disable_api_stop must pass through"
  }
}

# ---------------------------------------------------------------------------
# pass-through arguments of the instance
# ---------------------------------------------------------------------------
run "instance_arguments_pass_through" {
  command = plan

  variables {
    ec2_instance = {
      ami                                  = "ami-0123456789abcdef0"
      instance_type                        = "t3.micro"
      vpc_key                              = "main"
      subnet_key                           = "app"
      availability_zone                    = "ca-central-1a"
      private_ip                           = "10.0.0.10"
      secondary_private_ips                = ["10.0.0.11"]
      ipv6_address_count                   = 1
      enable_primary_ipv6                  = true
      associate_public_ip_address          = false
      source_dest_check                    = false
      key_name                             = "ops"
      security_groups                      = ["default"]
      tenancy                              = "default"
      placement_group                      = "pg"
      placement_partition_number           = 1
      monitoring                           = true
      ebs_optimized                        = true
      instance_initiated_shutdown_behavior = "stop"
      hibernation                          = false
      get_password_data                    = false
      force_destroy                        = true
      volume_tags                          = { disk = "all" }
    }
  }

  assert {
    condition     = aws_instance.this.availability_zone == "ca-central-1a" && aws_instance.this.private_ip == "10.0.0.10" && aws_instance.this.source_dest_check == false && aws_instance.this.key_name == "ops" && aws_instance.this.monitoring == true && aws_instance.this.ebs_optimized == true
    error_message = "Instance arguments must pass through"
  }
  assert {
    condition     = aws_instance.this.volume_tags["disk"] == "all" && aws_instance.this.instance_initiated_shutdown_behavior == "stop" && aws_instance.this.placement_partition_number == 1
    error_message = "Instance arguments must pass through"
  }
}

# ---------------------------------------------------------------------------
# optional blocks: absent by default, rendered when set
# ---------------------------------------------------------------------------
run "optional_blocks_are_absent_by_default" {
  command = plan

  assert {
    condition     = length(aws_instance.this.ebs_block_device) == 0 && length(aws_instance.this.ephemeral_block_device) == 0 && length(aws_instance.this.cpu_options) == 0 && length(aws_instance.this.credit_specification) == 0 && length(aws_instance.this.enclave_options) == 0 && length(aws_instance.this.instance_market_options) == 0 && length(aws_instance.this.maintenance_options) == 0 && length(aws_instance.this.private_dns_name_options) == 0 && length(aws_instance.this.capacity_reservation_specification) == 0
    error_message = "No optional block must exist unless configured"
  }
}

run "optional_blocks_are_rendered_when_set" {
  command = plan

  variables {
    ec2_instance = {
      ami                                = "ami-0123456789abcdef0"
      instance_type                      = "t3.micro"
      ebs_block_devices                  = [{ device_name = "/dev/sdh", volume_size = 5 }]
      ephemeral_block_devices            = [{ device_name = "/dev/sdi", virtual_name = "ephemeral0" }]
      cpu_options                        = { core_count = 1, threads_per_core = 1 }
      credit_specification               = { cpu_credits = "unlimited" }
      enclave_options                    = { enabled = true }
      maintenance_options                = { auto_recovery = "default" }
      private_dns_name_options           = { hostname_type = "resource-name", enable_resource_name_dns_a_record = true, enable_resource_name_dns_aaaa_record = false }
      capacity_reservation_specification = { capacity_reservation_preference = "open" }
      instance_market_options            = { market_type = "spot", spot_options = { max_price = "0.05", spot_instance_type = "one-time", instance_interruption_behavior = "terminate" } }
    }
  }

  assert {
    condition     = one(aws_instance.this.ebs_block_device).device_name == "/dev/sdh" && one(aws_instance.this.ebs_block_device).encrypted == true && one(aws_instance.this.ephemeral_block_device).virtual_name == "ephemeral0"
    error_message = "Inline volumes must render, encrypted by default"
  }
  assert {
    condition     = aws_instance.this.cpu_options[0].core_count == 1 && aws_instance.this.credit_specification[0].cpu_credits == "unlimited" && aws_instance.this.enclave_options[0].enabled == true && aws_instance.this.maintenance_options[0].auto_recovery == "default"
    error_message = "cpu_options, credit_specification, enclave_options and maintenance_options must render"
  }
  assert {
    condition     = aws_instance.this.private_dns_name_options[0].hostname_type == "resource-name" && aws_instance.this.capacity_reservation_specification[0].capacity_reservation_preference == "open"
    error_message = "private_dns_name_options and capacity_reservation_specification must render"
  }
  assert {
    condition     = aws_instance.this.instance_market_options[0].market_type == "spot" && aws_instance.this.instance_market_options[0].spot_options[0].max_price == "0.05"
    error_message = "instance_market_options with spot_options must render"
  }
}

run "capacity_reservation_target_is_rendered" {
  command = plan

  variables {
    ec2_instance = {
      ami                                = "ami-0123456789abcdef0"
      instance_type                      = "t3.micro"
      capacity_reservation_specification = { capacity_reservation_target = { capacity_reservation_id = "cr-0123456789abcdef0" } }
    }
  }

  assert {
    condition     = aws_instance.this.capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_id == "cr-0123456789abcdef0"
    error_message = "capacity_reservation_target must render"
  }
}

run "timeouts_are_rendered_when_set" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      timeouts      = { create = "20m", update = "20m", delete = "30m", read = "5m" }
    }
  }

  assert {
    condition     = aws_instance.this.timeouts.create == "20m" && aws_instance.this.timeouts.delete == "30m"
    error_message = "timeouts must render"
  }
}

# ---------------------------------------------------------------------------
# outputs
# ---------------------------------------------------------------------------
run "outputs_expose_the_instance" {
  command = plan

  assert {
    condition     = output.name == "Dev-myapp-ec2" && output.availability_zone == aws_instance.this.availability_zone
    error_message = "The outputs must expose the name and the instance attributes"
  }
}
