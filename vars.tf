variable "repo_name" {
  description = "name of the repository which is the source for the project to be built/deployed"
}

variable "branch_name" {
  description = "name of the branch which should be selected when building/deploying the project"
}

variable "build_config" {
  description = "configurations for different projects i.e. node"
}

variable "deployment_tagets" {
  description = "enviroments to deploy to"
  type        = list(map(any))
  default = [
    { name = "tst", gated = true }
  ]
}

variable "destroy_pipeline" {
  description = "controls if we are building or destroying resources"
  type        = bool
  default     = false
}
