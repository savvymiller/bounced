provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

module "dynamodb_table" {
  source = "../../modules/dynamodb-table"

  project     = var.project
  environment = var.environment

  # Non-prod: cheaper and faster to tear down/recreate while the
  # schema is still settling.
  deletion_protection_enabled = false
  point_in_time_recovery      = false
}

module "auth" {
  source = "../../modules/auth"

  project     = var.project
  environment = var.environment
}

module "api" {
  source = "../../modules/api"

  project     = var.project
  environment = var.environment

  table_name = module.dynamodb_table.table_name
  table_arn  = module.dynamodb_table.table_arn

  lambda_source_dir     = "${path.module}/../../../../services/api/lambda"
  cognito_app_client_id = module.auth.user_pool_client_id
  cognito_issuer        = module.auth.issuer
}
