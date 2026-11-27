# Naming: <env>-<userDefinedString>-ec2 in the Name tag (aws_instance has no name argument): letters, digits and hyphens,
# case kept, at most 256 characters (a tag value), no begin/end rule beyond the hyphen the cut can leave. The base is capped at 252
# so that "<base>-ec2" fits 256. The boundary lengths below were brute-forced against a mirror of name.tf (12,900 input shapes:
# env and name lengths 0 to 300 with hyphens at every position the cut can land on, custom names of 0 to 299 characters).

mock_provider "aws" {}

variables {
  env               = "Dev"
  userDefinedString = "myapp"
  tags              = { environment = "test" }
  ec2_instance = {
    ami           = "ami-0123456789abcdef0"
    instance_type = "t3.micro"
  }
}

run "naming_convention" {
  command = plan

  assert {
    condition     = aws_instance.this.tags["Name"] == "Dev-myapp-ec2"
    error_message = "Name tag must default to <env>-<userDefinedString>-ec2 and keep its case"
  }
  assert {
    condition     = output.name == "Dev-myapp-ec2"
    error_message = "The name output must be the Name tag"
  }
}

run "naming_convention_minimum_length" {
  command = plan

  variables {
    env               = "a"
    userDefinedString = "b"
  }

  assert {
    condition     = aws_instance.this.tags["Name"] == "a-b-ec2"
    error_message = "A one-character env and userDefinedString must still produce a Name tag"
  }
}

run "naming_convention_strips_disallowed_characters" {
  command = plan

  variables {
    env               = "G3Pg"
    userDefinedString = "Main app_1!"
  }

  assert {
    condition     = aws_instance.this.tags["Name"] == "G3Pg-Mainapp1-ec2"
    error_message = "Characters outside letters, digits and hyphens must be stripped"
  }
}

run "naming_convention_maximum_length" {
  command = plan

  variables {
    userDefinedString = join("", [for i in range(300) : "x"])
  }

  assert {
    condition     = length(aws_instance.this.tags["Name"]) == 256 && endswith(aws_instance.this.tags["Name"], "-ec2")
    error_message = "Name tag must be cut to exactly 256 characters and keep its suffix"
  }
}

run "naming_convention_truncation_boundary" {
  command = plan

  # "Dev-" is 4 characters: 248 characters of name fill the 252-character base exactly (256 with the suffix), 247 leave one free.
  variables {
    userDefinedString = join("", [for i in range(248) : "x"])
  }

  assert {
    condition     = length(aws_instance.this.tags["Name"]) == 256
    error_message = "A base that fills the cap exactly must give a 256-character name"
  }
}

run "naming_convention_one_below_the_boundary" {
  command = plan

  variables {
    userDefinedString = join("", [for i in range(247) : "x"])
  }

  assert {
    condition     = length(aws_instance.this.tags["Name"]) == 255
    error_message = "A base one below the cap must give a 255-character name"
  }
}

run "naming_convention_cut_landing_on_a_hyphen" {
  command = plan

  # The base is "Dev-" + 247 x + "-" + "yyyy": the 252-character cut ends on the hyphen at position 252, which is trimmed.
  variables {
    userDefinedString = "${join("", [for i in range(247) : "x"])}-yyyy"
  }

  assert {
    condition     = !strcontains(aws_instance.this.tags["Name"], "--") && length(aws_instance.this.tags["Name"]) == 255
    error_message = "A hyphen left at the end of the cut must be trimmed before the suffix, not doubled"
  }
}

run "naming_convention_empty_env_and_name" {
  command = plan

  variables {
    env               = "-"
    userDefinedString = "!"
  }

  assert {
    condition     = aws_instance.this.tags["Name"] == "ec2"
    error_message = "A base that sanitizes to nothing must not leave a leading hyphen"
  }
}

run "naming_custom_name_override" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      name          = "G3Cg-Security-app-vm 1!"
    }
  }

  assert {
    condition     = aws_instance.this.tags["Name"] == "G3Cg-Security-app-vm1"
    error_message = "A custom name replaces the derived one, sanitized and with its case kept"
  }
}

run "naming_custom_name_is_capped_and_trimmed" {
  command = plan

  # 255 characters then a hyphen: the 256-character cut ends on the hyphen, which is trimmed.
  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      name          = "${join("", [for i in range(255) : "z"])}-y"
    }
  }

  assert {
    condition     = length(aws_instance.this.tags["Name"]) == 255 && !endswith(aws_instance.this.tags["Name"], "-")
    error_message = "A custom name goes through the same cut and trim as the derived one"
  }
}

run "naming_custom_name_null_falls_back_to_the_derived_name" {
  command = plan

  variables {
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      name          = null
    }
  }

  assert {
    condition     = aws_instance.this.tags["Name"] == "Dev-myapp-ec2"
    error_message = "A null name must give the derived name"
  }
}

run "name_tag_follows_the_naming_standard_not_the_object_tags" {
  command = plan

  variables {
    tags = { Name = "from-wrapper", environment = "test" }
    ec2_instance = {
      ami           = "ami-0123456789abcdef0"
      instance_type = "t3.micro"
      tags          = { Name = "from-object", workload = "app" }
    }
  }

  assert {
    condition     = aws_instance.this.tags["Name"] == "Dev-myapp-ec2" && aws_instance.this.tags["workload"] == "app" && aws_instance.this.tags["environment"] == "test"
    error_message = "The Name tag follows the naming standard; the other tags of the wrapper and the object are merged"
  }
  assert {
    condition     = aws_instance.this.tags["module"] == "terraform-aws-caf-ec2_instance"
    error_message = "The module tag must be set"
  }
}
