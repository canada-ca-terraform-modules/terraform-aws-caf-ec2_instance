## One example instance per key; the key becomes userDefinedString (Name tag: <env>-<key>-ec2).
## The first is a network appliance: three interfaces made
## beforehand and attached by device index, an instance profile, the owner's image, termination protection. Every optional key of
## the second is listed commented out; group headings match the README.

ec2_instances = {
  app-1a = {
    ami                      = "ami-0123456789abcdef0" # the owner's appliance image; no default, and ignored after the instance exists (README, Image changes)
    instance_type            = "m5.large"              # R&D tenant size
    iam_instance_profile_key = "app-1a"                # key of instance_profile_names: the role with SSM core and read access to its bootstrap folder
    disable_api_termination  = true                    # termination protection; Terraform cannot destroy or replace it until this is off (or force_destroy = true)
    root_block_device        = { volume_size = 60 }    # GB; encrypted gp3 by default
    # IMDSv2 is required by default.
    network_interfaces = {                  # key of each entry = key in network_interface_ids
      app-1a-mgmt    = { device_index = 0 } # management, Mgmt tier
      app-1a-private = { device_index = 1 } # private tier
      app-1a-public  = { device_index = 2 } # public tier
    }
    user_data = "bootstrap-bucket=example-bootstrap/app-1a" # plain text: bootstrap bucket and folder
    # user_data_file = "scripts/bootstrap.txt"                         # read relative to the terragrunt working dir
    tags = { workload = "appliance" } # merged with the ESLZ-level tags
  }

  example01 = {
    ami           = "ami-0123456789abcdef0" # Required: an image id; no default
    instance_type = "t3.small"              # Required

    # --- networking: ONE of subnet (subnet_key with vpc_key, or a literal subnet_id) or network interfaces below ---
    vpc_key    = "client1" # key of subnet_ids
    subnet_key = "app-1a"  # key of that VPC's subnets
    # subnet_id = "subnet-0123456789abcdef0"
    # vpc_security_group_keys = ["app"]                    # keys of security_group_ids
    # vpc_security_group_ids  = ["sg-0123456789abcdef0"]   # literal ids, merged with the keys
    # security_groups = ["default"]                        # names, default VPC only
    # associate_public_ip_address = true
    # availability_zone / private_ip / secondary_private_ips / ipv6_address_count / ipv6_addresses / enable_primary_ipv6 / source_dest_check

    # --- network interfaces: replace the subnet and the security groups above ---
    # network_interfaces = {                                # device_index 0 is the primary interface, the others are attached once the instance runs
    #   app-mgmt = { device_index = 0 }                      # key in network_interface_ids
    #   other   = { device_index = 1, network_interface_id = "eni-0123456789abcdef0", network_card_index = 0 }
    # }
    # primary_network_interface = { network_interface_key = "app-mgmt" } # or network_interface_id = "eni-0123456789abcdef0"
    # secondary_network_interfaces = [{ network_card_index = 1, secondary_subnet_id = "subnet-0123456789abcdef1", device_index = 1, interface_type = "secondary", private_ip_address_count = 1, delete_on_termination = true }]

    # --- identity ---
    # iam_instance_profile_key = "app"        # key of instance_profile_names
    # iam_instance_profile     = "existing"   # literal name, wins over the key
    # key_name = "existing-key"

    # --- storage ---
    root_block_device = { volume_size = 30 } # size in GB; encrypted gp3 by default
    # root_block_device = { volume_size, volume_type, encrypted, kms_key_id, iops, throughput, delete_on_termination, tags }
    # ebs_block_devices = [{ device_name = "/dev/sdh", volume_size = 5 }] # encrypted by default; also volume_type, iops, throughput, kms_key_id, snapshot_id, delete_on_termination, tags
    # ephemeral_block_devices = [{ device_name = "/dev/sdi", virtual_name = "ephemeral0" }]
    # volume_tags = { backup = "daily" }

    # --- behaviour ---
    # user_data = "plain text"                # or user_data_file = "scripts/cloud-init.yaml"; user_data_base64 is exclusive with both
    # user_data_replace_on_change = true
    # disable_api_termination = true
    # disable_api_stop = true
    # instance_initiated_shutdown_behavior = "stop"
    # monitoring = true
    # ebs_optimized = true
    # hibernation = true
    # get_password_data / force_destroy (true lets Terraform terminate an instance that has termination protection)
    # metadata_options = { http_tokens = "required", http_put_response_hop_limit = 1, http_endpoint = "enabled", http_protocol_ipv6 = "disabled", instance_metadata_tags = "disabled" }

    # --- placement ---
    # tenancy / host_id / host_resource_group_arn / placement_group / placement_group_id / placement_partition_number
    # cpu_options = { core_count = 1, threads_per_core = 1 } # also amd_sev_snp, nested_virtualization
    # credit_specification = { cpu_credits = "unlimited" }
    # maintenance_options = { auto_recovery = "default" }
    # enclave_options = { enabled = true }
    # private_dns_name_options = { hostname_type = "resource-name", enable_resource_name_dns_a_record = true, enable_resource_name_dns_aaaa_record = false }
    # capacity_reservation_specification = { capacity_reservation_preference = "open", capacity_reservation_target = { capacity_reservation_id = "cr-123" } }
    # instance_market_options = { market_type = "spot", spot_options = { max_price = "0.05", spot_instance_type = "one-time", instance_interruption_behavior = "terminate", valid_until = "2027-01-01T00:00:00Z" } }
    # launch_template = { id = "lt-0123456789abcdef0", version = "$Default" } # an existing template; id or name; supplies ami and instance_type when they are not set
    # timeouts = { create = "10m", update = "10m", delete = "10m", read = "10m" }

    # name = "custom-name" # replaces <env>-<key>-ec2 (letters, digits and hyphens kept, at most 256 characters)
    tags = { workload = "example" } # merged with the ESLZ-level tags
  }
}
