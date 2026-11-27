output "object" {
  description = "Returns the full aws_instance resource object"
  value       = aws_instance.this
  sensitive   = true
}

output "id" {
  description = "Returns the ID of the instance"
  value       = aws_instance.this.id
}

output "arn" {
  description = "Returns the ARN of the instance"
  value       = aws_instance.this.arn
}

output "name" {
  description = "Returns the Name tag of the instance"
  value       = local.instance-name
}

# --- resource-specific outputs below this line ---

output "private_ip" {
  description = "Private IPv4 address of the instance"
  value       = aws_instance.this.private_ip
}

output "public_ip" {
  description = "Auto-assigned public IPv4 address of the instance (null when none)"
  value       = aws_instance.this.public_ip
}

output "availability_zone" {
  description = "Availability zone the instance runs in"
  value       = aws_instance.this.availability_zone
}

output "primary_network_interface_id" {
  description = "ID of the primary network interface"
  value       = aws_instance.this.primary_network_interface_id
}

output "network_interface_attachments" {
  description = "Map of key of ec2_instance.network_interfaces to its device_index and network_interface_id, for the interfaces attached after the instance runs (every one above the primary interface)"
  value       = { for k, a in aws_network_interface_attachment.this : k => { device_index = a.device_index, network_interface_id = a.network_interface_id } }
}

output "iam_instance_profile_name" {
  description = "Name of the instance profile attached to the instance (null when none)"
  value       = local.instance-profile
}
