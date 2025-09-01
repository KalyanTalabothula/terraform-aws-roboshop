# 🔍 aws ssm parameter data source terraform

data "aws_ssm_parameter" "vpc_id" {
  name = "/${var.project}/${var.environment}/vpc_id"
}

data "aws_ssm_parameter" "private_subnet_ids" {
  name = "/${var.project}/${var.environment}/private_subnet_ids"
}

data "aws_ssm_parameter" "sg_id" {
  name = "/${var.project}/${var.environment}/${var.component}_sg_id"
}
# miru yedi ite component use chestunnaro ex: catalogue_sg_id andi vastumdi. dhanini sg_id ane dhani loki tisukuntunna. Locals lo common gha sg_id ani echhukuntunna ante. 

data "aws_ssm_parameter" "backend_alb_listener_arn" {
  name = "/${var.project}/${var.environment}/backend_alb_listener_arn"
}

data "aws_ssm_parameter" "frontend_alb_listener_arn" {
  name = "/${var.project}/${var.environment}/frontend_alb_listener_arn"
}

data "aws_ami" "joindevops" {
    owners = ["973714476881"]
    most_recent = true 

   filter {
    name   = "name"
    values = ["RHEL-9-DevOps-Practice"]
  }
    filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}