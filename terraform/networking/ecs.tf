locals {
  ecs_name = "${var.project_name}-${var.environment}"

  # Read the ignored local .env file. Lines beginning with # and blank lines
  # are ignored. Values may contain additional '=' characters.
  env_file_lines = split("\n", file("${path.module}/.env"))

  env_file_values = {
    for line in local.env_file_lines :
    trimspace(regex("^([^#=][^=]*)=(.*)$", trimspace(line))[0]) =>
    trimspace(regex("^([^#=][^=]*)=(.*)$", trimspace(line))[1])
    if can(regex("^([^#=][^=]*)=(.*)$", trimspace(line)))
  }

  # Compose previously assembled these connection strings from component
  # variables. Build the same final values for ECS.
  devsync_secret_values = merge(local.env_file_values, {
    REDIS_URL = "redis://:${local.env_file_values["REDIS_PASSWORD"]}@${local.env_file_values["DB_PRIVATE_IP"]}:6379"
    MONGO_URI = "mongodb://${local.env_file_values["MONGO_ROOT_USERNAME"]}:${local.env_file_values["MONGO_ROOT_PASSWORD"]}@${local.env_file_values["DB_PRIVATE_IP"]}:27017/devsync_chat?authSource=admin"

    # The ALB DNS name is Terraform-managed and can change if the ALB is replaced.
    FRONTEND_URL        = "http://${aws_lb.main.dns_name}"
    PUBLIC_FRONTEND_URL = "http://${aws_lb.main.dns_name}"
  })
}

resource "aws_secretsmanager_secret" "devsync" {
  name                    = "devsync"
  description             = "DevSync application environment configuration managed by Terraform."
  recovery_window_in_days = 7

  tags = {
    Name = "devsync"
  }
}

resource "aws_secretsmanager_secret_version" "devsync" {
  secret_id     = aws_secretsmanager_secret.devsync.id
  secret_string = jsonencode(local.devsync_secret_values)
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

resource "aws_iam_role_policy" "ecs_read_devsync_secret" {
  name = "${local.ecs_name}-read-devsync-secret"
  role = aws_iam_role.ecs_task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = aws_secretsmanager_secret.devsync.arn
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
      { name = "NODE_EXTRA_CA_CERTS", value = "/etc/ssl/certs/rds-global-bundle.pem" }
    ]
    secrets = [
      for key in [
        "DB_URL",
        "REDIS_URL",
        "FRONTEND_URL",
        "PUBLIC_FRONTEND_URL",
        "JWT_SECRET",
        "JWT_EXPIRES_IN_HOURS",
        "JWT_REFRESH_EXPIRES_IN_DAYS",
        "CLOUDINARY_CLOUD_NAME",
        "CLOUDINARY_API_KEY",
        "CLOUDINARY_API_SECRET",
        "ELASTIC_EMAIL_API_KEY",
        "ELASTIC_EMAIL_FROM"
      ] : {
        name      = key
        valueFrom = "${aws_secretsmanager_secret.devsync.arn}:${key}::"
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
    aws_iam_role_policy.ecs_read_devsync_secret,
    aws_secretsmanager_secret_version.devsync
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
      { name = "MAIN_SERVICE_URL", value = "http://backend:5000" }
    ]
    secrets = [
      for key in [
        "MONGO_URI",
        "FRONTEND_URL",
        "REDIS_URL",
        "JWT_SECRET"
      ] : {
        name      = key
        valueFrom = "${aws_secretsmanager_secret.devsync.arn}:${key}::"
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
    aws_iam_role_policy.ecs_read_devsync_secret,
    aws_secretsmanager_secret_version.devsync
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
    environment = [
      { name = "NODE_ENV", value = "production" },
      { name = "NODE_EXTRA_CA_CERTS", value = "/etc/ssl/certs/rds-global-bundle.pem" }
    ]
    secrets = [
      {
        name      = "DB_URL"
        valueFrom = "${aws_secretsmanager_secret.devsync.arn}:DB_URL::"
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

  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_iam_role_policy.ecs_read_devsync_secret,
    aws_secretsmanager_secret_version.devsync
  ]
}
