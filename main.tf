terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "~> 5.0"
    }

    archive = {
  source  = "hashicorp/archive"
  version = "~> 2.4"
  }
  }
}

provider "aws" {
  region = "eu-west-1"
}

resource "aws_dynamodb_table" "secret_table_summarizer" {
  name = "secret-table-dynamodb-summary"
  billing_mode = "PAY_PER_REQUEST"
  hash_key = "id"

  attribute {
    name = "id"
    type = "S"
  }
}

#IAM
resource "aws_iam_role" "lambda_role" {
  name = "summarizer-lambda-role"

assume_role_policy = jsonencode({
 Version = "2012-10-17"
  Statement = [{

    Action = "sts:AssumeRole"
    Effect = "Allow"

    Principal = {
      Service = "lambda.amazonaws.com"
    }
  }]
})
}

resource "aws_iam_role_policy" "lambda_permissions" {
  name = "summarizer-lambda-permissions"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect = "Allow"
        
        Action = [
          "bedrock:InvokeModel",
          "dynamodb:PutItem",
          "dynamodb:Scan",
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

#Lambda
data "archive_file" "lambda_zip" {
  type = "zip"
  source_file = "${path.module}/lambda/summarizer.py"
  output_path = "${path.module}/lambda/summarizer.zip"
}

resource "aws_lambda_function" "lambda_function" {
  filename = data.archive_file.lambda_zip.output_path
  function_name = "wizard-lambda-function"
  role = aws_iam_role.lambda_role.arn
  handler = "summarizer.lambda_handler"
  code_sha256 = data.archive_file.lambda_zip.output_base64sha256

  runtime = "python3.12"
  timeout = 30

  environment  {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.secret_table_summarizer.name
    }
  }

}