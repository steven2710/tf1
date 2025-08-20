#Khai provider
provider "aws" {
    region = "ap-southeast-1"
}

variable "server_port" {
    description = "The port the server will use for HTTP requests"
    type = number
    default = 8080
}

# Create NSG (Network Security Group)
resource "aws_security_group" "instance" {
    name = "terraform-example-instance-1"
    ingress {
        from_port = var.server_port
        to_port = var.server_port
        protocol = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }
}
#Get NSG Id
output "security_group_id" {
        value = aws_security_group.instance.id
        description = "NSG_ID"
    }
#aws_security_group.instance.id

variable "number_example" {
    description = "An example of a number variable in Terraform"
    type = number
    default = 42
}

variable "list_example" {
    description = "An example of a list in Terraform"
    type = list
    default = ["a", "b", "c"]
}

variable "list_numeric_example" {
    description = "An example of a numeric list in Terraform"
    type = list(number)
    default = [1, 2, 3]
}

variable "map_example" {
    description = "An example of a map in Terraform"
    type = map(string)
    default = {
        key1 = "value1"
        key2 = "value2"
        key3 = "value3"
    }
}


variable "object_example" {
    description = "An example of a structural type in Terraform"
    type = object ({
        name = string
        age = number
        tags = list(string)
        enabled = bool
    })
    default = {
    name = "value1"
    age = 42
    tags = ["a", "b", "c"]
    enabled = true
}
}

variable "object_example_with_error" {
description = "An example of a structural type in Terraform with an error"
type = object({
    name = string
    age = number
    tags = list(string)
    enabled = bool
    })
default = {
    name = "value1"
    age = 42
    tags = ["a", "b", "c"]
    enabled = false
    }
}

#ASG(auto scaling group)
#Step 1: The first step in creating an ASG is to create a launch template, which specifies how to configure each EC2 Instance in the ASG
resource "aws_launch_template" "example" {
    name = "launch_template_for_webserver"
    image_id = "ami-0779c82fbb81e731c"
    instance_type = "t2.micro"
    vpc_security_group_ids = [aws_security_group.instance.id]
    user_data = base64encode(<<-EOF
        #!/bin/bash
        echo "Hello, World" > index.xhtml
        nohup busybox httpd -f -p ${var.server_port} &
        EOF
        )
    # Required when using a launch configuration with an auto scaling group.
    lifecycle {
    create_before_destroy = true
    }
}

#Step 3: Use default VPC

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
    filter {
    name = "vpc-id"
    values = [data.aws_vpc.default.id]
    }
}

output "default_vpc_subnet" {
        value = data.aws_subnets.default.ids
        description = "subnets of default vpc"
    }

#Step 2: Now you can create the ASG itself using the aws_autoscaling_group resource:

resource "aws_autoscaling_group" "example" {
    launch_template {
        name = aws_launch_template.example.name
    }
    vpc_zone_identifier = data.aws_subnets.default.ids
    target_group_arns = [aws_lb_target_group.asg.arn]
    health_check_type = "ELB"
    min_size = 2
    max_size = 10
    tag {
        key = "Name"
        value = "terraform-asg-example"
        propagate_at_launch = true
    }
}

#Create Loadbalancing


#Step 1: Define security group for ALB

resource "aws_security_group" "alb" {
    name = "terraform-example-alb"
    # Allow inbound HTTP requests
    ingress {
        from_port = 80
        to_port = 80
        protocol = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }
    # Allow all outbound requests
    egress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
}

#Step 2: Define listener
resource "aws_lb" "app_lb" {
    name = "aws-lb-app"
    load_balancer_type = "application"
    subnets = data.aws_subnets.default.ids
    security_groups = [aws_security_group.alb.id]
}
#Step 3: Define listener

resource "aws_lb_listener" "http" {
    load_balancer_arn = aws_lb.app_lb.arn
    port = 80
    protocol = "HTTP"
# By default, return a simple 404 page
    default_action {
    type = "fixed-response"
    fixed_response {
        content_type = "text/plain"
        message_body = "404: page not found"
        status_code = 404
        }
    }
}
#Step 4: Create target group
resource "aws_lb_target_group" "asg" {
    name = "terraform-asg-example"
    port = var.server_port
    protocol = "HTTP"
    vpc_id = data.aws_vpc.default.id
    health_check {
        path = "/"
        protocol = "HTTP"
        matcher = "200"
        interval = 15
        timeout = 3
        healthy_threshold = 2
        unhealthy_threshold = 2
    }
}

#Step 5: Tie all pieces together
resource "aws_lb_listener_rule" "asg" {
    listener_arn = aws_lb_listener.http.arn
    priority = 100
    condition {
        path_pattern {
        values = ["*"]
        }
    }
    action {
        type = "forward"
        target_group_arn = aws_lb_target_group.asg.arn
    }
}
#Print out the domain name of LB and used this to test http request because ALB will receive HTTP request from end-user
output "alb_dns_name" {
    value = aws_lb.app_lb.dns_name
    description = "The domain name of the load balancer"
}
