output "dynamodb_table_name" {
  value = module.dynamodb_table.table_name
}

output "dynamodb_table_arn" {
  value = module.dynamodb_table.table_arn
}

output "dynamodb_stream_arn" {
  value = module.dynamodb_table.stream_arn
}

output "api_endpoint" {
  value = module.api.api_endpoint
}

output "cognito_user_pool_id" {
  description = "Use with `aws cognito-idp admin-create-user --user-pool-id ...` to make a test user."
  value       = module.auth.user_pool_id
}

output "cognito_app_client_id" {
  description = "App client ID the Flutter client signs in with."
  value       = module.auth.user_pool_client_id
}

