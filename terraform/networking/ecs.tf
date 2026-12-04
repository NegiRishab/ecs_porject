locals {
  ecs_name = "${var.project_name}-${var.environment}"

  # The app containers use Service Connect aliases for internal dependencies.
  redis_url = "redis://:${urlencode(var.app_environment["REDIS_PASSWORD"])}@redis:6379"
  mongo_uri = "mongodb://${urlencode(var.app_environment["MONGO_ROOT_USERNAME"])}:${urlencode(var.app_environment["MONGO_ROOT_PASSWORD"])}@mongodb:27017/devsync_chat?authSource=admin"
  postgres_url = "postgresql://${urlencode(var.app_environment["POSTGRES_USER"])}:${urlencode(var.app_environment["POSTGRES_PASSWORD"])}@postgres:5432/${var.app_environment["POSTGRES_DB"]}"

  # The standalone migration task is not launched as an ECS service, so it
  # uses the private Cloud Map DNS record rather than a Service Connect alias.
  migration_postgres_url = "postgresql://${urlencode(var.app_environment["POSTGRES_USER"])}:${urlencode(var.app_environment["POSTGRES_PASSWORD"])}@postgres.${local.ecs_name}.internal:5432/${var.app_environment["POSTGRES_DB"]}"

  backend_environment = merge({
    NODE_ENV                    = "production"
    PORT                        = "5000"
    CHAT_SERVICE_URL            = "http://chat:4000"
    DB_URL                      = local.postgres_url
    REDIS_URL                   = local.redis_url
    FRONTEND_URL                = "http://${aws_lb.main.dns_name}"
    PUBLIC_FRONTEND_URL         = "http://${aws_lb.main.dns_name}"
    JWT_SECRET                  = var.app_environment["JWT_SECRET"]
    JWT_EXPIRES_IN_HOURS        = lookup(var.app_environment, "JWT_EXPIRES_IN_HOURS", "24")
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
    NODE_ENV = "production"
    DB_URL   = local.migration_postgres_url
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

resource "aws_cloudwatch_log_group" "postgres" {
  name              = "/ecs/${local.ecs_name}/postgres"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "mongodb" {
  name              = "/ecs/${local.ecs_name}/mongodb"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "redis" {
  name              = "/ecs/${local.ecs_name}/redis"
  retention_in_days = var.log_retention_days
}

# Service Connect namespace for private service-to-service communication.
resource "aws_service_discovery_http_namespace" "main" {
  name        = "${local.ecs_name}.local"
  description = "ECS Service Connect namespace for DevSync."
}

# Private DNS namespace is also used by the standalone migration RunTask.
resource "aws_service_discovery_private_dns_namespace" "data" {
  name        = "${local.ecs_name}.internal"
  description = "Private DNS records for DevSync data services."
  vpc         = aws_vpc.main.id
}

resource "aws_service_discovery_service" "postgres" {
  name = "postgres"

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.data.id
    routing_policy = "MULTIVALUE"

    dns_records {
      ttl  = 10
      type = "A"
    }
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

resource "aws_service_discovery_service" "mongodb" {
  name = "mongodb"

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.data.id
    routing_policy = "MULTIVALUE"

    dns_records {
      ttl  = 10
      type = "A"
    }
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

resource "aws_service_discovery_service" "redis" {
  name = "redis"

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.data.id
    routing_policy = "MULTIVALUE"

    dns_records {
      ttl  = 10
      type = "A"
    }
  }

  health_check_custom_config {
    failure_threshold = 1
  }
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

resource "aws_ecs_task_definition" "postgres" {
  family                   = "${local.ecs_name}-postgres"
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
    name      = "postgres"
    image     = "postgres:16-alpine"
    essential = true
    portMappings = [{
      name          = "postgres"
      containerPort = 5432
      hostPort      = 5432
      protocol      = "tcp"
    }]
    environment = [
      { name = "POSTGRES_DB", value = var.app_environment["POSTGRES_DB"] },
      { name = "POSTGRES_USER", value = var.app_environment["POSTGRES_USER"] },
      { name = "POSTGRES_PASSWORD", value = var.app_environment["POSTGRES_PASSWORD"] }
    ]
    healthCheck = {
      command     = ["CMD-SHELL", "pg_isready -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\""]
      interval    = 10
      timeout     = 5
      retries     = 5
      startPeriod = 30
    }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.postgres.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution_managed]
}

resource "aws_ecs_task_definition" "mongodb" {
  family                   = "${local.ecs_name}-mongodb"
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
    name      = "mongodb"
    image     = "mongo:7"
    essential = true
    portMappings = [{
      name          = "mongodb"
      containerPort = 27017
      hostPort      = 27017
      protocol      = "tcp"
    }]
    environment = [
      { name = "MONGO_INITDB_ROOT_USERNAME", value = var.app_environment["MONGO_ROOT_USERNAME"] },
      { name = "MONGO_INITDB_ROOT_PASSWORD", value = var.app_environment["MONGO_ROOT_PASSWORD"] },
      { name = "MONGO_INITDB_DATABASE", value = "devsync_chat" }
    ]
    healthCheck = {
      command = [
        "CMD-SHELL",
        "mongosh --quiet --username \"$MONGO_INITDB_ROOT_USERNAME\" --password \"$MONGO_INITDB_ROOT_PASSWORD\" --authenticationDatabase admin --eval \"db.adminCommand('ping').ok\" | grep -q 1"
      ]
      interval    = 15
      timeout     = 10
      retries     = 5
      startPeriod = 45
    }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.mongodb.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution_managed]
}

resource "aws_ecs_task_definition" "redis" {
  family                   = "${local.ecs_name}-redis"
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
    name      = "redis"
    image     = "redis:7-alpine"
    essential = true
    portMappings = [{
      name          = "redis"
      containerPort = 6379
      hostPort      = 6379
      protocol      = "tcp"
    }]
    environment = [
      { name = "REDIS_PASSWORD", value = var.app_environment["REDIS_PASSWORD"] }
    ]
    command = [
      "sh",
      "-c",
      "exec redis-server --requirepass \"$REDIS_PASSWORD\" --save \"\" --appendonly no"
    ]
    healthCheck = {
      command     = ["CMD-SHELL", "redis-cli -a \"$REDIS_PASSWORD\" ping | grep -q PONG"]
      interval    = 10
      timeout     = 5
      retries     = 5
      startPeriod = 10
    }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.redis.name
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

resource "aws_lb_target_group" "frontend" {
  name        = "${var.project_name}-frontend-tg"
  port        = 8080
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.main.id

  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/"
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${local.ecs_name}-frontend-tg"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend.arn
  }
}

resource "aws_ecs_service" "postgres" {
  name            = "${local.ecs_name}-postgres"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.postgres.arn
  desired_count   = 1
  launch_type     = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [for az in local.availability_zones : aws_subnet.private[az].id]
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.postgres.arn
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn

    service {
      port_name      = "postgres"
      discovery_name = "postgres"

      client_alias {
        port     = 5432
        dns_name = "postgres"
      }
    }
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 200
  wait_for_steady_state               = true
  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_service_discovery_service.postgres
  ]
}

resource "aws_ecs_service" "mongodb" {
  name             = "${local.ecs_name}-mongodb"
  cluster          = aws_ecs_cluster.main.id
  task_definition  = aws_ecs_task_definition.mongodb.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [for az in local.availability_zones : aws_subnet.private[az].id]
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.mongodb.arn
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn

    service {
      port_name      = "mongodb"
      discovery_name = "mongodb"

      client_alias {
        port     = 27017
        dns_name = "mongodb"
      }
    }
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 200
  wait_for_steady_state               = true
  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_service_discovery_service.mongodb
  ]
}

resource "aws_ecs_service" "redis" {
  name             = "${local.ecs_name}-redis"
  cluster          = aws_ecs_cluster.main.id
  task_definition  = aws_ecs_task_definition.redis.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [for az in local.availability_zones : aws_subnet.private[az].id]
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.redis.arn
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn

    service {
      port_name      = "redis"
      discovery_name = "redis"

      client_alias {
        port     = 6379
        dns_name = "redis"
      }
    }
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 200
  wait_for_steady_state               = true
  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_service_discovery_service.redis
  ]
}

resource "aws_ecs_service" "backend" {
  name             = "${local.ecs_name}-backend"
  cluster          = aws_ecs_cluster.main.id
  task_definition  = aws_ecs_task_definition.backend.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [for az in local.availability_zones : aws_subnet.private[az].id]
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn

    service {
      port_name      = "backend"
      discovery_name = "backend"

      client_alias {
        port     = 5000
        dns_name = "backend"
      }
    }
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 200
  wait_for_steady_state               = true
  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_ecs_service.postgres,
    aws_ecs_service.redis
  ]
}

resource "aws_ecs_service" "chat" {
  name             = "${local.ecs_name}-chat"
  cluster          = aws_ecs_cluster.main.id
  task_definition  = aws_ecs_task_definition.chat.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [for az in local.availability_zones : aws_subnet.private[az].id]
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn

    service {
      port_name      = "chat"
      discovery_name = "chat"

      client_alias {
        port     = 4000
        dns_name = "chat"
      }
    }
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 200
  wait_for_steady_state               = true
  depends_on = [
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_ecs_service.backend,
    aws_ecs_service.mongodb,
    aws_ecs_service.redis
  ]
}

resource "aws_ecs_service" "frontend" {
  name             = "${local.ecs_name}-frontend"
  cluster          = aws_ecs_cluster.main.id
  task_definition  = aws_ecs_task_definition.frontend.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = [for az in local.availability_zones : aws_subnet.private[az].id]
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend.arn
    container_name   = "frontend"
    container_port   = 8080
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 90

  wait_for_steady_state = true
  depends_on = [
    aws_lb_listener.http,
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
    aws_ecs_service.backend,
    aws_ecs_service.chat
  ]
}
