locals {
  repo_name           = var.repo_name
  cleaned_branch_name = replace(var.branch_name, "/[^\\.\\-_A-Za-z0-9]+/", "_")
  env_config          = { for e in var.var.deployment_tagets : e.name => e }
}

resource "aws_codepipeline" "codepipeline" {
  name     = "${local.repo_name}-${local.cleaned_branch_name}"
  region   = "us-east-2"
  role_arn = "" # TODO: need to figure out this still

  artifact_store {
    location = data.aws_s3_bucket.codepipeline.id # TODO: need to make the s3 bucket
    type     = "S3"
  }

  stage {
    name = "Source"

    action {
      category = "Source"
      owner    = "AWS"
      name     = "source"
      provider = "CodeCommit" # TODO: I dont have access to codecommit so I need to figure out how to link a repo to trigger
      version  = "1"

      configuration = {
        RepositoryName       = var.repo_name
        BranchName           = var.branch_name
        OutputArtifactFormat = "CODEBUILD_CLONE_REF" # full clone
        PollForSourceChanges = false
      }

      output_artifacts = ["source_output"]

    }
  }

  dynamic "stage" {
    for_each = var.build_config
    content {
      name = "Build-${title(stage.key)}"
      action {
        name             = "test-and-package-${stage.key}"
        category         = "Build"
        owner            = "AWS"
        provider         = "CodeBuild"
        input_artifacts  = ["source_output"]
        output_artifacts = ["build_output_${stage.key}"]
        version          = "1"
        run_order        = 1

        configuration = {
          ProjectName = "${local.repo_name}-${local.cleaned_branch_name}-${stage.key}-test-and-build"
          EnvironmentVariables = jsonencode([
            {
              name  = "BRANCH_NAME"
              value = var.branch_name
            }
          ])
        }
      }

    }
  }

  dynamic "stage" {
    for_each = var.deployment_tagets[*].name
    content {
      name = "${var.destroy_pipeline ? "Destroy" : "Deploy"}-${stage.value}"

      # Optional Plan action for Gated Deployments
      dynamic "action" {
        for_each = try(local.env_config[stage.value]["gated"], false) && !var.destroy_pipeline ? [stage.value] : []

        content {
          name            = "terraform-plan-${stage.value}"
          category        = "Build"
          owner           = "AWS"
          provider        = "CodeBuild"
          input_artifacts = ["terraform_output_${stage.value}"]
          version         = "1"
          run_order       = 1

          configuration = {
            ProjectName = aws_codebuild_project.terraform.name
            EnvironmentVariables = jsonencode(concate(local.tfActionPlan, [
              {
                name  = "TF_WORKSPACE"
                value = stage.value
              },
              {
                name  = "TF_DEPLOY_ROLE"
                value = "arn:aws:iam::${lookup(module.env.accounts_id_map, stage.value)}:role/${local.provisioning_role}" # TODO: need do define a provisioning rol TODO: dont know how to module.env.accoutns_id_map works
              },
              {
                name  = "SHOULD_ASSUME_ROLE"
                value = local.use_separate_provisioning_role ? 1 : 0 # TODO: I dont think i need this as i am not implementing that variable
              },
              {
                name  = "APPROVALS_PATH"
                value = replace(local.approvals_path, "{env}", stage.value) # TODO: not really sure if i need this
              },
              {
                name  = "TF_ROOT_PATH"
                value = "${var.terraform_base_directory}/${lookup(local.env_config[stage.value], "source_directory", "")}"
              }
            ]))
          }
        }
      }

      # Optional Plan destroy action for destroys
      dynamic "action" {
        for_each = var.destroy_pipeline ? [stage.value] : []

        content {
          name            = "terraform-plan-destroy-${stage.value}"
          category        = "Build"
          owner           = "AWS"
          provider        = "CodeBuild"
          input_artifacts = ["terraform_output_${stage.value}"]
          version         = "1"
          run_order       = 1

          configuration = {
            ProjectName = aws_codebuild_project.terraform.name
            EnvironmentVariables = jsonencode(concate(local.tfActionPlanDestroy, [
              {
                name  = "TF_WORKSPACE"
                value = stage.value
              },
              {
                name  = "TF_DESTROY_ROLE"
                value = "arn:aws:iam::${lookup(module.env.accounts_id_map, stage.value)}:role/${local.provisioning_role}" # TODO: need do define a provisioning rol TODO: dont know how to module.env.accoutns_id_map works
              },
              {
                name  = "SHOULD_ASSUME_ROLE"
                value = local.use_separate_provisioning_role ? 1 : 0 # TODO: I dont think i need this as i am not implementing that variable
              },
              {
                name  = "APPROVALS_PATH"
                value = replace(local.approvals_path, "{env}", stage.value) # TODO: not really sure if i need this
              },
              {
                name  = "TF_ROOT_PATH"
                value = "${var.terraform_base_directory}/${lookup(local.env_config[stage.value], "source_directory", "")}"
              }
            ]))
          }
        }
      }

      dynamic "action" {
        for_each = try(local.env_config[stage.value]["gated"], false) || var.destroy_pipeline ? [stage.value] : []
        content {
          name      = "manual-approval"
          category  = "Approval"
          owner     = "AWS"
          provider  = "Manual"
          version   = "1"
          run_order = 2
          configuration = {
            CustomData = "If you see this, you should probably replace it lmao"
          } # TODO: there was stuff for notifications/approvals link dont know if I need it
        }
      }

      # Optional destroy action for destroys
      dynamic "action" {
        for_each = var.destroy_pipeline ? [stage.value] : []

        content {
          name            = "terraform-destroy-${stage.value}"
          category        = "Build"
          owner           = "AWS"
          provider        = "CodeBuild"
          input_artifacts = ["terraform_output_${stage.value}"]
          version         = "1"
          run_order       = 4

          configuration = {
            ProjectName = aws_codebuild_project.terraform.name
            EnvironmentVariables = jsonencode(concate(local.tfActionDestroy, [
              {
                name  = "TF_WORKSPACE"
                value = stage.value
              },
              {
                name  = "TF_DEPLOY_ROLE"
                value = "arn:aws:iam::${lookup(module.env.accounts_id_map, stage.value)}:role/${local.provisioning_role}" # TODO: need do define a provisioning rol TODO: dont know how to module.env.accoutns_id_map works
              },
              {
                name  = "SHOULD_ASSUME_ROLE"
                value = local.use_separate_provisioning_role ? 1 : 0 # TODO: I dont think i need this as i am not implementing that variable
              },
              {
                name  = "TF_ROOT_PATH"
                value = "${var.terraform_base_directory}/${lookup(local.env_config[stage.value], "source_directory", "")}"
              }
            ]))
          }
        }
      }

      dynamic "action" {
        for_each = !var.destroy_pipeline && try(local.env_config[stage.value]["name"], "") == stage.value ? [stage.value] : []

        content {
          name            = "terraform-apply-${stage.value}"
          category        = "Build"
          owner           = "AWS"
          provider        = "CodeBuild"
          input_artifacts = try(local.env_config[stage.value]["gates"], false) ? ["terraform_output_${stage.value}"] : local.build_output_artifacts # TODO: i dont think i am doing build_output_artifacts dyamically
          version         = "1"
          run_order       = 4

          configuration = {
            ProjectName = aws_codebuild_project.terraform.name
            EnvironmentVariables = jsonencode(concate(local.tfActionApply, [
              {
                name  = "TF_WORKSPACE"
                value = stage.value
              },
              {
                name  = "TF_DEPLOY_ROLE"
                value = "arn:aws:iam::${lookup(module.env.accounts_id_map, stage.value)}:role/${local.provisioning_role}" # TODO: need do define a provisioning rol TODO: dont know how to module.env.accoutns_id_map works
              },
              {
                name  = "SHOULD_ASSUME_ROLE"
                value = local.use_separate_provisioning_role ? 1 : 0 # TODO: I dont think i need this as i am not implementing that variable
              },
              {
                name  = "TF_ROOT_PATH"
                value = "${var.terraform_base_directory}/${lookup(local.env_config[stage.value], "source_directory", "")}"
              }
            ]))
          }
        }
      }

      dynamic "action" {
        for_each = try(local.env_config[stage.value]["name"], "") == stage.value && local.create_integration_test && stage.value != "prd" && !try(local.env_config[stage.value]["skip_integration_test"], false) && !var.destroy_pipeline ? ["test"] : []

        content {
          name            = "integration-test-${stage.value}"
          category        = "Test"
          owner           = "AWS"
          provider        = "CodeBuild"
          input_artifacts = ["output_source"]
          version         = "1"
          run_order       = 5

          configuration = {
            ProjectName = "${local.repo_name}-${local.cleaned_branch_name}-integration-test"
            EnviromentVariables = jsondecode([
              {
                name  = "TARGET_ACCOUNT"
                value = stage.name
              },
              {
                name  = "TEST_ROLE"
                value = "arn:aws:iam::${lookup(module.env.account_id_map, stage.value)}:role/${local.provisioning_role}"
              } # TODO: figure out provisioning_role
            ])
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = terraform.workspace != "default"
      error_message = "please select the workspace that matches the target account"
    }
  }
}

data "aws_s3_bucket" "codepipeline" {
  bucket = "sp00ky-ops-ue2-codepipeline"
}

data "aws_iam_role" "ops_team_role" {
  name = "codebuild-sp00ky"
}

data "aws_iam_role" "ops_devops_role" {
  name = "codebuild-devops"
}
