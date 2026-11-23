output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "IP range of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "azs" {
  description = "Availability Zones the subnets are in."
  value       = local.azs
}

output "public_subnet_ids" {
  description = "Public subnet IDs, one per AZ (load balancers, and nodes by default)."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnet IDs, one per AZ (no internet route)."
  value       = aws_subnet.private[*].id
}

output "public_route_table_id" {
  description = "Route table of the public subnets."
  value       = aws_route_table.public.id
}

output "private_route_table_id" {
  description = "Route table of the private subnets. A NAT route can be added here later."
  value       = aws_route_table.private.id
}

output "interface_endpoint_ids" {
  description = "Interface endpoint IDs by service short name (empty by default)."
  value       = { for k, v in aws_vpc_endpoint.interface : k => v.id }
}
