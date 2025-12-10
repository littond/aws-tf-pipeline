resource "aws_iam_role" "codepipeline_role" {
  name               = "codepipeline-${local.repo_name}-${local.cleaned_branch_name}"
  assume_role_policy = <<EOF
{
    "Version": "2012-10-17"
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "codepipeline.amazonaws.com"
            },
            "Action" : "sts:AssumeRole"
        }
    ]
}
EOF
}

data "aws_iam_policy_document" "codepipeline_policy_doc" {
  version = "2012-10-17"

  statement {
    sid    = "S3ArtifactStoreAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:GetBucketVersioning",
      "s3:PutObject",
    ]
    resources = [
      data.aws_s3_bucket.codepipeline.arn,
      "${data.aws_s3_bucket.codepipeline.arn}/*",
    ]
  }
  statement {
    sid    = "CodeBuildAccess"
    effect = "Allow"
    actions = [
      "codebuild:BatchGetBuilds",
      "codebuild:StartBuild"
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "codepipeline_policy" {
  name = "codepipeline_policy"
  role = aws_iam_role.codepipeline_role.id

  policy = data.aws_iam_policy_document
}
