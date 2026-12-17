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

output "grafana_port_forward_command" {
  description = "SSM command to access Grafana locally without exposing it publicly."
  value       = "aws ssm start-session --target ${aws_instance.web.id} --document-name AWS-StartPortForwardingSession --parameters '{\"portNumber\":[\"3001\"],\"localPortNumber\":[\"3001\"]}'"
}
