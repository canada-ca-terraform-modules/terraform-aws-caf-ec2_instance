# Changelog

All notable changes to this module are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
This file must be updated as part of every change to this module.

## [Unreleased]

### Changed

- The root and EBS volumes of the instance carry the provider's default tags, the module's `tags` and their own `tags` (which
  win), read through a new `aws_default_tags` data source. The provider applies its default tags to a volume only when the
  instance is created, so a later change of the default tags now reaches the volumes in place. When `volume_tags` is set it
  owns the tags of every volume, merged over the same default and module tags, and the block devices carry none; a
  precondition rejects `volume_tags` beside a block device's `tags` (the provider rejects both together). Existing instances
  plan an in-place update of their volumes' tags. New `volume_tags` test file.

- The README, the tfvars example, the comments and the tests describe a network appliance with several interfaces, with no product, design
  document or product named (the example keys and the instance test are `app-` and `appliance_`). No behaviour changes.

- Removed the provider's deprecation warning of the `network_interface` block: the interface at device index 0 is `primary_network_interface`
  and the others are `aws_network_interface_attachment` resources, with the device indexes and addresses unchanged. An instance made with the
  block is not replaced (a plan showed none), but the attachments of its interfaces above device index 0 are
  new to the state and AWS refuses to attach an interface that is already attached: import each one (`terraform import` with its
  `eni-attach-` id) before the apply. A new instance attaches those interfaces right after it is running instead of in the launch request. The `delete_on_termination` of a `network_interfaces` entry is no longer accepted.

### Added

- The README says that a `user_data` change stops and starts a running instance, and the tests of the naming boundaries are the evidence of the naming section.
- Initial release: one `aws_instance` per module instance, declared with a single `ec2_instance = each.value`, for an instance whose
  network interfaces, security groups and instance profile are made elsewhere. It complements `terraform-aws-caf-linux_virtual_machine`
  (which bundles those resources) and creates nothing besides the instance. Every argument and nested block of the provider schema is
  reachable.
- Pre-made interfaces: `network_interfaces` (a map attached by `device_index`, the key resolved through the `network_interface_ids`
  lookup map or given as a literal `network_interface_id`), `primary_network_interface` and `secondary_network_interfaces`. The entry
  at device index 0 is the primary interface of the instance and every other entry is an `aws_network_interface_attachment` (the
  provider deprecates the `network_interface` block, which the module does not use), for the three interfaces of a
  network appliance (management 0, private 1, public 2). Preconditions reject `delete_on_termination` (the provider
  fixes it for an attached interface), a repeated device index, a primary interface given twice and interfaces without a primary.
  The `network_interface_attachments` output lists the attached interfaces by key.
- Foreign keys through lookup maps with literal escape hatches: `subnet_key` with `vpc_key` (`subnet_ids`), `vpc_security_group_keys`
  (`security_group_ids`), `iam_instance_profile_key` (`instance_profile_names`). A precondition names a missing key, and rejects a subnet
  or security group beside network interfaces (AWS refuses both on one launch).
- The image has no default: `ami` and `instance_type` come from the caller (or an existing `launch_template`), and a precondition says so.
- The instance ignores changes to `ami` after creation (`lifecycle { ignore_changes = [ami] }`), so a newer image never replaces a
  running, licensed instance; the README, Image changes, describes replacing it on purpose. `disable_api_termination` gives termination
  protection.
- Secure defaults: IMDSv2 required, encrypted gp3 root and inline data volumes. Plain-text `user_data` through its own variable,
  exclusive with `user_data_base64`.
- Provider `~> 6.68`, tested against `6.71.0`; `scripts/coverage_check.sh` reports full parity for the `aws_instance` prefix. Test runs
  cover each feature (present and absent), an appliance with three interfaces, the image drift and the Name tag limits. The Name tag is
  `<env>-<userDefinedString>-ec2` (the suffix is in `Documentation/Standards/AWS-Naming-and-Tagging-Suffixes.md`), letters, digits and
  hyphens with the case kept, at most 256 characters.
