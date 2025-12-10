locals {
  default_node_runtime_version   = "22"
  default_node_artifacts         = ".serverless/*.zip|dist/*.zip|terraformAssets/**/*|*.tf|config/aws/app/**/*"
  default_node_package_command   = "npm run package"
  default_node_test_location     = "test-results/testResults.xml"
  default_node_test_format       = "JUNITXML"
  default_node_coverage_location = "coverage/clover.xml"
  default_node_coverage_format   = "CLOVERXML"
  node_config                    = try(var.build_config["node"], [])

  use_serverless = false # try block in reference code

  coverage_files = local.default_node_coverage_location
  coverage_config = {
    coverage = {
      files       = local.coverage_files
      file-format = local.default_node_coverage_format
    }
  }
  coverage = length(local.coverage_files) > 0 ? local.coverage_config : null

  test_files = local.default_node_test_location
  test_config = {
    tests = {
      files       = local.test_files
      file-format = local.default_node_test_format
    }
  }
  tests = length(local.test_files) > 0 ? local.test_config : null

  reports = local.tests != null && local.coverage != null ? merge(local.tests, local.coverage) : local.tests != null ? local.tests : local.coverage != null ? local.coverage : null
  reports_config = local.reports != null ? yamlencode({
    "reports" = local.reports
  }) : ""
}

resource "aws_codebuild_project" "build_node" {
  count = try(var.build_config["node"], null) != null ? 1 : 0
  # skip if no node

  name          = "${local.repo_name}-${local.cleaned_branch_name}-node-test-and-build"
  description   = "build project that will run tess and package lambdas written in nodejs"
  build_timeout = local.default_build_timeout_minutes
  service_role  = local.codebuild_role

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type                = local.default_build_compute_type
    image                       = local.default_build_image
    type                        = local.default_build_container_type
    image_pull_credentials_type = "CODEBUILD"
    certificate                 = var.cert
  }

  source {
    type = "CODEPIPELINE"
    buildspec = templatefile("${path.module}/buildspec-node.yml", {
      "node_version"    = local.node_version_to_use
      "use_serverless"  = local.use_serverless ? "yes" : "no"
      "artifacts"       = jsonencode(split("|", try(local.node_config["artifacts"], local.default_node_artifacts)))
      "package_command" = local.default_node_package_command
      "reports"         = local.reports_config
    })
  }

  vpc_config {
    vpc_id             = local.vpc
    subnets            = local.vpc_subnets
    security_group_ids = local.security_group_ids
  }
}
