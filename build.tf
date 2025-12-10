locals {
  default_build_timeout_minutes = "15"
  default_build_compute_type    = "BUILD_GENERAL1_SMALL"
  default_build_image           = "aws/codebuild/standard:7.0"
  default_build_container_type  = "LINUX_CONTAINER"
  # not including npm registry configuration
  default_integration_node_build     = "npm run testIntegration"
  default_integration_node_pre_build = "npm install --no-audit" # TODO: use npm ci
  using_node                         = true
  node_version_to_use                = local.default_node_runtime_version

  # TODO: not sure on values here
  vpc                        = ""
  vpc_subnets                = []
  security_group_ids         = []
  auth_integration_pre_build = [] # TODO: I have absolute zero desire to copy this right now

  integration_runtime            = "nodejs"
  integration_runtime_version    = local.node_version_to_use
  integration_pre_build_commands = local.default_integration_node_pre_build
  integration_build_commands     = local.default_integration_node_pre_build

}
