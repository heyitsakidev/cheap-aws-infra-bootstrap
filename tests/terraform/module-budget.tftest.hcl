mock_provider "aws" {}

variables {
  name               = "acme-prod"
  monthly_budget_usd = 50
  alert_emails       = ["a@example.com"]
}

run "four_notifications" {
  command = plan
  module {
    source = "./modules/budget"
  }
  assert {
    condition     = length(aws_budgets_budget.this.notification) == 4
    error_message = "50/80/100 actual + 100 forecast expected"
  }
  assert {
    condition     = length([for n in aws_budgets_budget.this.notification : n if n.notification_type == "FORECASTED" && n.threshold == 100]) == 1 && length([for n in aws_budgets_budget.this.notification : n if n.notification_type == "ACTUAL"]) == 3
    error_message = "notification mix wrong"
  }
}

run "monthly_usd_cost_budget" {
  command = plan
  module {
    source = "./modules/budget"
  }
  assert {
    condition     = aws_budgets_budget.this.budget_type == "COST" && aws_budgets_budget.this.time_unit == "MONTHLY" && aws_budgets_budget.this.limit_unit == "USD" && aws_budgets_budget.this.limit_amount == "50"
    error_message = "monthly USD cost budget expected"
  }
}

run "no_filter_by_default" {
  command = plan
  module {
    source = "./modules/budget"
  }
  assert {
    condition     = length(aws_budgets_budget.this.cost_filter) == 0
    error_message = "no filter expected"
  }
}

run "tag_filter_applied_when_set" {
  command = plan
  module {
    source = "./modules/budget"
  }
  variables {
    tag_filters = { Environment = "prod" }
  }
  assert {
    condition     = length(aws_budgets_budget.this.cost_filter) == 1
    error_message = "tag filter expected"
  }
  assert {
    condition     = contains(one(aws_budgets_budget.this.cost_filter).values, "user:Environment$prod")
    error_message = "tag filter value must be the literal user:<key>$<value>"
  }
}

run "rejects_zero_budget" {
  command = plan
  module {
    source = "./modules/budget"
  }
  variables {
    monthly_budget_usd = 0
  }
  expect_failures = [var.monthly_budget_usd]
}

run "rejects_empty_emails" {
  command = plan
  module {
    source = "./modules/budget"
  }
  variables {
    alert_emails = []
  }
  expect_failures = [var.alert_emails]
}
