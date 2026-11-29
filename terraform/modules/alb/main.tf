# The public entrance to LibreChat: an Application Load Balancer (ALB) that
# ends HTTPS and forwards requests to the LibreChat pods, plus the DNS record
# llm.infrahive.in -> this ALB.
#
# Why Terraform makes the ALB (instead of a Kubernetes Ingress)
# --------------------------------------------------------------
# The usual EKS way is an Ingress object: the AWS Load Balancer Controller sees
# it and creates the ALB. But then the ALB belongs to the cluster, not to
# Terraform, and when the cluster is switched off (deleted) nobody deletes the
# ALB: it is orphaned and keeps billing ~USD 18/month. Likewise its DNS name is
# only known minutes after Argo CD syncs, so Terraform couldn't point
# llm.infrahive.in at it; that takes ExternalDNS, an extra in-cluster add-on
# with write access to the shared infrahive.in zone.
#
# Here it is the other way round:
#   Terraform  creates the ALB, its listeners, an empty "target group", the
#              security group rules and the DNS record. All of it sits behind
#              the cluster_enabled switch, so it is deleted (before the
#              cluster) at switch-off, and Terraform knows the DNS name.
#   Kubernetes only fills the target group: a TargetGroupBinding object
#              (gitops/apps/librechat) tells the Load Balancer Controller "keep
#              the IPs of the librechat Service's pods registered in this
#              target group". Pods come and go, the controller keeps it current.
#
# Nothing in the cluster can create load balancers or touch DNS for this app.

# ---------- security groups ----------
#
# A security group is a firewall around a network interface. Two rules matter:
#   internet -> ALB on 80/443        (on the ALB's own group)
#   ALB      -> pods on app_port     (on the nodes' group, since pods use the
#                                     node's network interfaces and so its group)

resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "Public load balancer for ${var.hostname}"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "${var.name}-alb" })
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  #checkov:skip=CKV_AWS_260:Public website; HTTPS from anywhere is the point
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from the internet"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  #checkov:skip=CKV_AWS_260:Port 80 only answers with a redirect to HTTPS
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from the internet (redirected to HTTPS)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_vpc" {
  security_group_id = aws_security_group.alb.id
  description       = "Forward requests and health checks to pods in the VPC"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "tcp"
  from_port         = var.app_port
  to_port           = var.app_port
}

# Added to the security group EKS made for the nodes. Terraform owns this one
# rule (not the group), and removes it before deleting the ALB's group, which
# AWS would otherwise refuse while another group still refers to it.
resource "aws_vpc_security_group_ingress_rule" "nodes_from_alb" {
  security_group_id            = var.cluster_security_group_id
  description                  = "${var.hostname} load balancer to app pods"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  tags                         = var.tags
}

# ---------- load balancer ----------

resource "aws_lb" "this" {
  #checkov:skip=CKV_AWS_91:Access logs (to S3) skipped in dev to keep costs and setup down
  #checkov:skip=CKV_AWS_150:No deletion protection: the on/off switch deletes the ALB on purpose
  #checkov:skip=CKV2_AWS_28:No WAF in dev (USD 5+/month); LibreChat has its own login and rate limits
  name               = var.name
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids

  # Reject requests with malformed headers instead of passing them on
  # (protects against HTTP request smuggling).
  drop_invalid_header_fields = true

  idle_timeout = var.idle_timeout

  tags = var.tags
}

# The pods' IPs get registered here by the TargetGroupBinding. "ip" mode sends
# traffic straight to pod IPs (the VPC CNI gives every pod a real VPC IP),
# skipping the extra hop through a NodePort.
resource "aws_lb_target_group" "app" {
  name        = "${var.name}-app"
  vpc_id      = var.vpc_id
  target_type = "ip"
  protocol    = "HTTP" # TLS ends at the ALB; inside the VPC it's plain HTTP
  port        = var.app_port

  # When a pod is being replaced, give its open requests 30s to finish
  # (the default is 300s, which makes every deploy slow).
  deregistration_delay = 30

  health_check {
    path                = var.health_check_path
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = var.tags
}

# Port 80: answer every request with "moved permanently to https://...".
resource "aws_lb_listener" "http" {
  #checkov:skip=CKV_AWS_2:HTTP listener only redirects to HTTPS
  #checkov:skip=CKV_AWS_103:HTTP listener only redirects to HTTPS
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      protocol    = "HTTPS"
      port        = "443"
      status_code = "HTTP_301"
    }
  }

  tags = var.tags
}

# Port 443: decrypt with the ACM certificate, forward to the pods.
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  certificate_arn   = var.certificate_arn
  # AWS's recommended policy: TLS 1.3, plus TLS 1.2 with modern ciphers only.
  ssl_policy = "ELBSecurityPolicy-TLS13-1-2-2021-06"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }

  tags = var.tags
}

# ---------- DNS ----------
#
# An "alias" record is Route 53's special A record that points at an AWS
# resource by name and follows its IP changes automatically (and is free to
# query). allow_overwrite = false: if a record with this name already exists
# and isn't ours, the apply fails instead of taking it over.

resource "aws_route53_record" "app" {
  zone_id         = var.zone_id
  name            = var.hostname
  type            = "A"
  allow_overwrite = false

  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = true
  }
}
