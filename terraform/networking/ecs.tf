locals {
  ecs_name = "${var.project_name}-${var.environment}"

  # Application values are supplied in the local, Git-ignored terraform.tfvars.
  # Terraform records the resulting task definitions (including these values)
  # in terraform.tfstate. ALB URLs are generated from the ALB resource itself.
  redis_url = "redis://:${var.app_environment["REDIS_PASSWORD"]}@${var.app_environment["DB_PRIVATE_IP"]}:6379"
  mongo_uri = "mongodb://${var.app_environment["MONGO_ROOT_USERNAME"]}:${var.app_environment["MONGO_ROOT_PASSWORD"]}@${var.app_environment["DB_PRIVATE_IP"]}:27017/devsync_chat?authSource=admin"

  backend_environment = merge({
    NODE_ENV                  = "production"
    PORT                      = "5000"
    CHAT_SERVICE_URL          = "http://chat:4000"
    NODE_EXTRA_CA_CERTS       = "/etc/ssl/certs/rds-global-bundle.pem"
    DB_URL                    = var.app_environment["DB_URL"]
    REDIS_URL                 = local.redis_url
    FRONTEND_URL              = "http://${aws_lb.main.dns_name}"
    PUBLIC_FRONTEND_URL       = "http://${aws_lb.main.dns_name}"
    JWT_SECRET                = var.app_environment["JWT_SECRET"]
    JWT_EXPIRES_IN_HOURS      = lookup(var.app_environment, "JWT_EXPIRES_IN_HOURS", "24")
    JWT_REFRESH_EXPIRES_IN_DAYS = lookup(var.app_environment, "JWT_REFRESH_EXPIRES_IN_DAYS", "7")
  }, {
    CLOUDINARY_CLOUD_NAME = lookup(var.app_environment, "CLOUDINARY_CLOUD_NAME", "")
    CLOUDINARY_API_KEY    = lookup(var.app_environment, "CLOUDINARY_API_KEY", "")
    CLOUDINARY_API_SECRET = lookup(var.app_environment, "CLOUDINARY_API_SECRET", "")
    ELASTIC_EMAIL_API_KEY = lookup(var.app_environment, "ELASTIC_EMAIL_API_KEY", "")
    ELASTIC_EMAIL_FROM    = lookup(var.app_environment, "ELASTIC_EMAIL_FROM", "")
  })

  chat_environment = {
    NODE_ENV         = "production"
    PORT             = "4000"
    MAIN_SERVICE_URL = "http://backend:5000"
    MONGO_URI        = local.mongo_uri
    FRONTEND_URL     = "http://${aws_lb.main.dns_name}"
    REDIS_URL        = local.redis_url
    JWT_SECRET       = var.app_environment["JWT_SECRET"]
  }

  migration_environment = {
    NODE_ENV            = "production"
    DB_URL              = var.app_environment["DB_URL"]
    NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/rds-global-bundle.pem"
  }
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
    environment = [for name, value in local.backend_environment : {
      name  = name
      value = value
    }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.backend.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution_managed]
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
    environment = [for name, value in local.chat_environment : {
      name  = name
      value = value
    }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.chat.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution_managed]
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

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution_managed]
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
    environment = [for name, value in local.migration_environment : {
      name  = name
      value = value
    }]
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
