# The volumes of the instance carry the provider's default tags, the module's tags and their own, so a change to the default tags
# reaches the root and EBS volumes as an in-place update (the provider applies default tags to a volume only at creation).

mock_provider "aws" {
  mock_data "aws_default_tags" {
    defaults = { tags = { owner = "team-x", costcenter = "cc-1" } }
  }
}

variables {
  env               = "Dev"
  userDefinedString = "myapp"
  tags              = { environment = "test" }
}

run "the_volumes_carry_the_default_tags_and_the_module_tags" {
  command = plan

  variables {
    ec2_instance = merge({ ami = "ami-0123456789abcdef0", instance_type = "t3.micro" }, { ebs_block_devices = [{ device_name = "/dev/sdh", volume_size = 5 }] })
  }

  assert {
    condition     = aws_instance.this.root_block_device[0].tags == tomap({ owner = "team-x", costcenter = "cc-1", environment = "test" })
    error_message = "The root volume must carry the provider's default tags and the module's tags"
  }
  assert {
    condition     = one(aws_instance.this.ebs_block_device).tags == tomap({ owner = "team-x", costcenter = "cc-1", environment = "test" })
    error_message = "An EBS volume must carry the provider's default tags and the module's tags"
  }
}

run "a_tag_of_the_volume_wins_over_the_default_and_module_tags" {
  command = plan

  variables {
    ec2_instance = merge({ ami = "ami-0123456789abcdef0", instance_type = "t3.micro" }, {
      root_block_device = { tags = { owner = "team-y", environment = "prod" } }
      ebs_block_devices = [{ device_name = "/dev/sdh", volume_size = 5, tags = { owner = "team-z" } }]
    })
  }

  assert {
    condition     = aws_instance.this.root_block_device[0].tags == tomap({ owner = "team-y", costcenter = "cc-1", environment = "prod" })
    error_message = "A tag set on the root volume must win over the default and module tags"
  }
  assert {
    condition     = one(aws_instance.this.ebs_block_device).tags == tomap({ owner = "team-z", costcenter = "cc-1", environment = "test" })
    error_message = "A tag set on an EBS volume must win over the default and module tags"
  }
}

# volume_tags, when set, owns the tags of every volume (the provider rejects it beside the block devices' tags), and it carries
# the default and module tags too.
run "volume_tags_carries_the_default_and_module_tags_and_leaves_the_block_devices_untagged" {
  command = plan

  variables {
    ec2_instance = merge({ ami = "ami-0123456789abcdef0", instance_type = "t3.micro" }, { volume_tags = { owner = "team-v" }, ebs_block_devices = [{ device_name = "/dev/sdh", volume_size = 5 }] })
  }

  assert {
    condition     = aws_instance.this.volume_tags == tomap({ owner = "team-v", costcenter = "cc-1", environment = "test" })
    error_message = "volume_tags must carry the default and module tags, its own tags winning"
  }
  assert {
    condition     = aws_instance.this.root_block_device[0].tags == null && one(aws_instance.this.ebs_block_device).tags == null
    error_message = "With volume_tags set, the block devices must carry no tags of their own"
  }
}

run "volume_tags_beside_the_tags_of_a_block_device_is_rejected" {
  command = plan

  variables {
    ec2_instance = merge({ ami = "ami-0123456789abcdef0", instance_type = "t3.micro" }, { volume_tags = { owner = "team-v" }, ebs_block_devices = [{ device_name = "/dev/sdh", volume_size = 5, tags = { owner = "team-z" } }] })
  }

  expect_failures = [aws_instance.this]
}
