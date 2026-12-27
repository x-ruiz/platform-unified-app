include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "../../../stacks/apps//."
}

dependency "platform" {
  config_path = "../platform"

  mock_outputs = {
    project_id = "uap-dev-mock"
    region     = "us-central1"
  }
  mock_outputs_allowed_terraform_commands = ["validate"]
}

locals {
  manifests_dir = "${get_repo_root()}/apps"
}

inputs = {
  project_id = dependency.platform.outputs.project_id
  region     = dependency.platform.outputs.region
  apps = {
    for f in fileset(local.manifests_dir, "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(file("${local.manifests_dir}/${f}"))
  }
}
