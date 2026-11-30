# Asserts the user pool/app client are configured safely for a public
# mobile client, and that the role/venue scaffolding a future manager
# dashboard needs actually exists. Runs fully offline via mock_provider —
# no AWS credentials, no real API calls, safe to run in CI on every PR.
#
#   terraform test

mock_provider "aws" {}

variables {
  project     = "tapid"
  environment = "test"
}

run "app_client_has_no_secret" {
  command = plan

  assert {
    condition     = aws_cognito_user_pool_client.app.generate_secret == false
    error_message = "A secret can't be kept safely in a distributed mobile app — generate_secret must stay false"
  }

  assert {
    condition     = contains(aws_cognito_user_pool_client.app.explicit_auth_flows, "ALLOW_USER_PASSWORD_AUTH")
    error_message = "The client signs in via USER_PASSWORD_AUTH — the app client must allow that flow"
  }
}

run "scanner_and_manager_groups_exist" {
  command = plan

  assert {
    condition     = aws_cognito_user_group.scanner.name == "scanner"
    error_message = "A 'scanner' group must exist for the door-scanning role"
  }

  assert {
    condition     = aws_cognito_user_group.manager.name == "manager"
    error_message = "A 'manager' group must exist for the future dashboard role"
  }
}

run "venue_attribute_exists_for_future_multi_tenant_dashboard" {
  command = plan

  assert {
    condition = anytrue([
      for s in aws_cognito_user_pool.users.schema : s.name == "venueId" && s.mutable == true
    ])
    error_message = "A mutable custom:venueId attribute must exist — it's the per-user venue mapping a multi-venue dashboard needs"
  }
}

run "email_is_auto_verified_for_self_service_signup" {
  command = plan

  assert {
    condition     = contains(aws_cognito_user_pool.users.auto_verified_attributes, "email")
    error_message = "email must be auto-verified — the app's self-service SignUp/ConfirmSignUp flow depends on Cognito emailing a verification code"
  }
}
