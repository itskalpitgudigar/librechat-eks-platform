output "target_group_arn" {
  description = "Target group the LibreChat pods are registered in (by the TargetGroupBinding in gitops/apps/librechat)."
  value       = aws_lb_target_group.app.arn
}

output "dns_name" {
  description = "AWS-generated DNS name of the load balancer."
  value       = aws_lb.this.dns_name
}

output "url" {
  description = "Public URL of the app."
  value       = "https://${var.hostname}"
}
