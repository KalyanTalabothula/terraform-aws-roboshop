# 🔍 aws target group terraform

resource "aws_lb_target_group" "main" {
  name     = "${var.project}-${var.environment}-${var.component}"   #roboshop-dev-${var.component}
  port     = local.tg_port # catalogue port no 8080 ni open chestunamdhi
  protocol = "HTTP"  # Load-balancer catalogue ni hit chesetappudu HTTP pina hit chestumdhi 
  vpc_id   = local.vpc_id
  deregistration_delay = 120

  health_check {
    healthy_threshold = 2 
    interval = 5
    matcher = "200-299"
    path = local.health_check_path  # backend ki "/health" vs frontend ki "/" only. 
    port = local.tg_port
    #protocol = "HTTP" # default gha untumdhi, no need to mention here. 
    timeout = 2
    unhealthy_threshold = 3
  }
}

# prati backend component lo /health ani okati undi dhanipina hit cheste health or unhealthy ani telustumdhi

# 🔍 catalogue instance ni create chestunna
resource "aws_instance" "main" {
  ami           = local.ami_id
  instance_type = "t3.micro"
  vpc_security_group_ids = [local.sg_id]  
  subnet_id = local.private_subnet_id
  #iam_instance_profile = "EC2RoleToFetchSSMParameters"  # <-- role name
 
  tags = merge(
    local.common_tags,
    {
      Name = "${var.project}-${var.environment}-${var.component}"  # <-- hypne(-)
    }
  )
}

resource "terraform_data" "main" {
  triggers_replace = [
    aws_instance.main.id  # aws instance anedi create inappudu automatic gha edi trigger avutumdhi..
  ]
  
  provisioner "file" {
    source      = "bootstrap.sh" # bootstrap.sh anedi akkad undali file ansible lo 
    destination = "/tmp/${var.component}.sh"  # <--- 
  }

  connection {
    type     = "ssh"
    user     = "ec2-user"     
    password = "DevOps321"
    host     = aws_instance.main.private_ip    
  }

    provisioner "remote-exec" {
    inline = [
      "chmod +x /tmp/${var.component}.sh",
      "sudo sh /tmp/${var.component}.sh ${var.component} ${var.environment}"
    ]
  }
}

# 🔍 aws_ec2_instance_state 
resource "aws_ec2_instance_state" "main" {
  instance_id = aws_instance.main.id
  state       = "stopped"   # we have 2-options stopped & running only, NO DELETE option. 
  depends_on = [ terraform_data.main ]
}

# 🔍 aws ami from instance terraform
resource "aws_ami_from_instance" "main" {
  name               = "${var.project}-${var.environment}-${var.component}"
  source_instance_id = aws_instance.main.id 
  depends_on = [ aws_ec2_instance_state.main ]  # instance mottam stop ina tarawata, nenu AMI tisukovali. 

  tags = merge(
    local.common_tags,
    {
      Name = "${var.project}-${var.environment}-${var.component}"
    }
  )
}

# 🔍 aws command line to terminate ec2
resource "terraform_data" "main_delete" {   # <-- for delete ec2 instance
  triggers_replace = [
    aws_instance.main.id  
  ]

  # make sure you have aws configure in your laptop 
    provisioner "local-exec" {  # <-- local-exec
    command = "aws ec2 terminate-instances --instance-ids ${aws_instance.main.id}"
  }

  depends_on = [ aws_ami_from_instance.main ] # aws AMI create ina taruwata gha 
}

# 🔍 aws launch template terraform 
resource "aws_launch_template" "main" {
  name = "${var.project}-${var.environment}-${var.component}"  # This name will display in console
  image_id = aws_instance.main.id
  instance_initiated_shutdown_behavior = "terminate" # ASG traffic tagginappudu STOP cheyatam kadu, terminate cheyali
  instance_type = "t3.micro"
  vpc_security_group_ids = [local.sg_id]   # < -- 
  update_default_version = true # Whenever u give terraform apply command --> New version will become default
  
  # EC2/Instance tags created by ASG
  tag_specifications {
    resource_type = "instance"

    tags = merge(
      local.common_tags,
      {
        Name = "${var.project}-${var.environment}-${var.component}"
      }
    )
  }

  # This tag is for volume created by ASG
  tag_specifications {
    resource_type = "volume"

    tags = merge(
      local.common_tags,
      {
        Name = "${var.project}-${var.environment}-${var.component}"
      }
    )
  }

  # Launch template tags 
    tags = merge(
      local.common_tags,
      {
        Name = "${var.project}-${var.environment}-${var.component}"
      }
    )

}

# 👉 So in your code: That’s why you mentioned { tag_specifications } only for instance and volume – because those are the ones that need tagging at creation time. The launch template itself is tagged separately using { tags }.

# 🔍 aws autoscaling group terraform 
resource "aws_autoscaling_group" "main" {
    name                 = "${var.project}-${var.environment}-${var.component}"
  desired_capacity   = 1
  max_size           = 10     # you wish
  min_size           = 1    # minimum 1 ite yeppudu run avutu undali, traffic unna lekapoeena
  target_group_arns = [aws_lb_target_group.main.arn] # its list []
  vpc_zone_identifier = local.private_subnet_ids # both private-subnets we are giving 
  health_check_grace_period = 90 # Launch chesina instance oka 90sec time istumdhi, then it will start health check
  health_check_type = "ELB" # ELB 0r ALB both are same names only. 

  launch_template {
    id      = aws_launch_template.main.id
    version = aws_launch_template.main.latest_version
  }

  dynamic "tag" {
    for_each = merge(
      local.common_tags,
      {
        Name = "${var.project}-${var.environment}-${var.component}"
      }
    )
    content {
     key                 = tag.key
    value               = tag.value 
    propagate_at_launch = true
    }

  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
    triggers = ["launch_template"] 
  }

  timeouts {
    #update  = "15m" # create within 15 mins lopu. 
    delete = "15m" # max 15 mins lopu delete avvali.
  }
}

# 🔍 aws autoscaling policy terraform
resource "aws_autoscaling_policy" "main" {
  name                   = "${var.project}-${var.environment}-${var.component}"
  autoscaling_group_name = aws_autoscaling_group.main.name
  policy_type            = "TargetTrackingScaling" # Target ni track chestu scale cheyatam
  #cooldown = 120  # yenta time taruwata dhini metrics collect chesukovachhu

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = 75.0
  }
}

# 🔍 aws listener rule terraform
resource "aws_lb_listener_rule" "main" {
  listener_arn = local.alb_listener_arn  # <---
  priority     = var.rule_priority # priority anedhi change avutumdhi.. user must pass the priority 

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.main.arn
  }

  condition {  # yela vaste dhinni forward cheyali ante
    host_header {
      values = [local.rule_header_url] #catalogue.backend-dev.daws84s.site
    }
  }
}


