output "instance_id" {
  description = "EC2 instance ID used by the GitHub Actions deploy workflow."
  value       = aws_instance.web.id
}

output "public_ip" {
  description = "Public IPv4 address of the SpiderBook web server."
  value       = aws_instance.web.public_ip
}

output "website_url" {
  description = "HTTP URL for the deployed website."
  value       = "http://${aws_instance.web.public_ip}"
}
