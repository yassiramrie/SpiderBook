output "state_bucket_name" {
  description = "Set this as the TF_STATE_BUCKET GitHub repository variable."
  value       = aws_s3_bucket.terraform_state.bucket
}
