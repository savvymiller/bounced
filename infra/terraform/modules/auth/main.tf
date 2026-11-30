# Cognito User Pool backing real per-user auth for the Flutter client,
# replacing the single shared static bearer token that used to live in
# the api module's demo_api_token variable.
#
# Also lays groundwork for a future manager dashboard (not built yet):
# the custom:venueId attribute is the per-user venue mapping a multi-venue
# dashboard will need, and the scanner/manager groups are the role split
# it will gate on. Neither is enforced anywhere today — this module just
# makes both cheap to add later instead of reworking auth from scratch.

data "aws_region" "current" {}

resource "aws_cognito_user_pool" "users" {
  name = "${var.project}-${var.environment}-users"

  username_attributes = ["email"]

  # Lets the app's own self-service SignUp/ConfirmSignUp flow work:
  # Cognito emails a 6-digit code to the address on SignUp, and the
  # account can't sign in until that code is submitted. Admin-created
  # users (e.g. the demo account) are unaffected — they're created
  # already-confirmed.
  auto_verified_attributes = ["email"]

  password_policy {
    minimum_length    = 8
    require_lowercase = true
    require_numbers   = true
    require_symbols   = false
    require_uppercase = true
  }

  schema {
    name                     = "venueId"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    required                 = false

    string_attribute_constraints {
      min_length = 1
      max_length = 64
    }
  }
}

resource "aws_cognito_user_pool_client" "app" {
  name         = "${var.project}-${var.environment}-app-client"
  user_pool_id = aws_cognito_user_pool.users.id

  # No secret: a secret can't be kept safely in a distributed mobile app.
  generate_secret = false

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  prevent_user_existence_errors = "ENABLED"
}

resource "aws_cognito_user_group" "scanner" {
  name         = "scanner"
  user_pool_id = aws_cognito_user_pool.users.id
}

resource "aws_cognito_user_group" "manager" {
  name         = "manager"
  user_pool_id = aws_cognito_user_pool.users.id
}
