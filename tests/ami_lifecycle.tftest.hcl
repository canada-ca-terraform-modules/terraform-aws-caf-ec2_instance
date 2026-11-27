# The image is read when the instance is created and then ignored: a newer image in the configuration must not replace a
# running instance (a licensed appliance). The runs share one state, in order: the first creates the instance, the next
# one plans against it.
mock_provider "aws" {}

variables {
  env               = "Dev"
  userDefinedString = "app"
  user_data         = "bootstrap-bucket=example-bootstrap/app-1a"
  network_interface_ids = {
    Dev-app-mgmt = "eni-0123456789abcdef0"
  }
  ec2_instance = {
    ami                     = "ami-0aaaaaaaaaaaaaaaa"
    instance_type           = "m5.large"
    disable_api_termination = true
    network_interfaces = {
      Dev-app-mgmt = { device_index = 0 }
    }
  }
}

run "a_new_instance_is_created_from_the_image_the_configuration_names" {
  command = apply

  assert {
    condition     = aws_instance.this.ami == "ami-0aaaaaaaaaaaaaaaa"
    error_message = "A new instance must be created from the caller's image"
  }
}

run "a_newer_image_in_the_configuration_does_not_change_an_existing_instance" {
  command = plan

  variables {
    ec2_instance = {
      ami                     = "ami-0bbbbbbbbbbbbbbbb"
      instance_type           = "m5.large"
      disable_api_termination = true
      network_interfaces = {
        Dev-app-mgmt = { device_index = 0 }
      }
    }
  }

  assert {
    condition     = aws_instance.this.ami == "ami-0aaaaaaaaaaaaaaaa"
    error_message = "An image changed in the configuration must not be applied to an existing instance"
  }
}

run "another_argument_still_changes_an_existing_instance" {
  command = plan

  variables {
    ec2_instance = {
      ami                     = "ami-0bbbbbbbbbbbbbbbb"
      instance_type           = "m5.xlarge"
      disable_api_termination = true
      network_interfaces = {
        Dev-app-mgmt = { device_index = 0 }
      }
    }
  }

  assert {
    condition     = aws_instance.this.instance_type == "m5.xlarge" && aws_instance.this.ami == "ami-0aaaaaaaaaaaaaaaa"
    error_message = "Only the image is ignored: the other arguments still change the instance"
  }
}
