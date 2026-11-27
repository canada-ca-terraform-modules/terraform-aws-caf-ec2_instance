locals {
  module_tag = {
    "module" = basename(abspath(path.module))
  }
}

# Every volume of the instance carries the provider's default tags and the module's tags, its own tags winning: through each
# block device's tags, or through volume_tags when the caller sets it (the provider rejects both together).
locals {
  volume_base_tags = merge(data.aws_default_tags.this.tags, var.tags)
  volume_tags      = try(var.ec2_instance.volume_tags, null) == null ? null : merge(local.volume_base_tags, var.ec2_instance.volume_tags)
}
