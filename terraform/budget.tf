# Not part of the emulator rehearsal (AWS Budgets is not emulated).
# Created by hand first, then imported:
#   terraform import 'aws_budgets_budget.main[0]' <account-id>:bedrock-budget
resource "aws_budgets_budget" "main" {
  count = var.use_emulator ? 0 : 1

  name         = "bedrock-budget"
  budget_type  = "COST"
  limit_amount = "20"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_filter {
    name   = "TagKeyValue"
    values = ["user:Project$barakat-2026-capstone"]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_email]
  }
}
