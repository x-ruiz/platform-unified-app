include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "../../../stacks/platform//."
}

inputs = {
  env                   = "dev"
  budget_amount         = 20
  smoke_service_enabled = true
}
