locals {
  ecs_name = "${var.project_name}-${var.environment}"

  all_app_secret_arns = distinct(concat(
    values(var.backend_secret_parameter_arns),
    values(var.chat_secret_parameter_arns),
    values(var.migration_secret_parameter_arns)
  ))
}

resource "aws_ecs_cluster" "main" {
  name = "${local.ecs_name}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = {
    Name = "${local.ecs_name}-cluster"
  }
}

resource "aws_iam_role" "ecs_task_execution" {
  name = "${local.ecs_name}-task-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = {
    Name = "${local.ecs_name}-task-execution-role"
  }
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_managed" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_read_app_parameters" {
  count = length(local.all_app_secret_arns) > 0 ? 1 : 0

  name = "${local.ecs_name}-read-app-parameters"
  role = aws_iam_role.ecs_task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameters"]
      Resource = local.all_app_secret_arns
    }]
  })
}

resource "aws_cloudwatch_log_group" "backend" {
  name              = "/ecs/${local.ecs_name}/backend"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "chat" {
  name              = "/ecs/${local.ecs_name}/chat"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "frontend" {
  name              = "/ecs/${local.ecs_name}/frontend"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "migration" {
  name              = "/ecs/${local.ecs_name}/migration"
  retention_in_days = var.log_retention_days
}

resource "aws_service_discovery_http_namespace" "main" {
  name        = "${local.ecs_name}.local"
  description = "Service Connect namespace for DevSync application services."
}

resource "aws_ecs_task_definition" "backend" {
  family                   = "${local.ecs_name}-backend"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name      = "backend"
    image     = var.backend_image
    essential = true
    portMappings = [{
      name          = "backend"
      containerPort = 5000
      hostPort      = 5000
      protocol      = "tcp"
      appProtocol   = "http"
    }]
    environment = [
      { name = "NODE_ENV", value = "production" },
      { name = "PORT", value = "5000" },
      { name = "CHAT_SERVICE_URL", value = "http://chat:4000" },
      { name = "FRONTEND_URL", value = "http://${aws_lb.main.dns_name}" },
      { name = "PUBLIC_FRONTEND_URL", value = "http://${aws_lb.main.dns_name}" },
      { name = "JWT_EXPIRES_IN_HOURS", value = "24" },
      { name = "JWT_REFRESH_EXPIRES_IN_DAYS", value = "7" },
      { name = "CLOUDINARY_CLOUD_NAME", value = var.cloudinary_cloud_name },
      { name = "ELASTIC_EMAIL_FROM", value = var.elastic_email_from }
    ]
    secrets = [
      for key, value in var.backend_secret_parameter_arns : {
        name      = key
        valueFrom = value
      }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.backend.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_iam_role_policy.ecs_read_app_parameters
  ]
}

resource "aws_ecs_task_definition" "chat" {
  family                   = "${local.ecs_name}-chat"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name      = "chat"
    image     = var.chat_image
    essential = true
    portMappings = [{
      name          = "chat"
      containerPort = 4000
      hostPort      = 4000
      protocol      = "tcp"
      appProtocol   = "http"
    }]
    environment = [
      { name = "NODE_ENV", value = "production" },
      { name = "PORT", value = "4000" },
      { name = "FRONTEND_URL", value = "http://${aws_lb.main.dns_name}" },
      { name = "MAIN_SERVICE_URL", value = "http://backend:5000" }
    ]
    secrets = [
      for key, value in var.chat_secret_parameter_arns : {
        name      = key
        valueFrom = value
      }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.chat.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_iam_role_policy.ecs_read_app_parameters
  ]
}

resource "aws_ecs_task_definition" "frontend" {
  family                   = "${local.ecs_name}-frontend"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name      = "frontend"
    image     = var.frontend_image
    essential = true
    portMappings = [{
      name          = "frontend"
      containerPort = 8080
      hostPort      = 8080
      protocol      = "tcp"
      appProtocol   = "http"
    }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.frontend.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_iam_role_policy.ecs_read_app_parameters
  ]
}

resource "aws_ecs_task_definition" "migration" {
  family                   = "${local.ecs_name}-migration"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name      = "backend-migrate"
    image     = var.migration_image
    essential = true
    environment = [
      { name = "NODE_ENV", value = "production" }
    ]
    secrets = [
      for key, value in var.migration_secret_parameter_arns : {
        name      = key
        valueFrom = value
      }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.migration.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution_managed]
}
