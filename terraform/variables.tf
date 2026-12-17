variable "aws_region" {
  description = "AWS region for SpiderBook resources."
  type        = string
  default     = "ap-southeast-3"
}

variable "instance_type" {
  description = "EC2 instance type for the static website."
  type        = string
  default     = "t3.micro"
}

variable "project_name" {
  description = "Name prefix used for AWS resources."
  type        = string
  default     = "spiderbook"
}

variable "alert_email" {
  description = "Email address for CloudWatch alarm notifications."
  type        = string
  default     = "yassiramrien97@gmail.com"
}
