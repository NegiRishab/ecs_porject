output "ecs_cluster_name" {
  description = "ECS cluster name."
  value       = aws_ecs_cluster.main.name
}

output "ecs_cluster_arn" {
  description = "ECS cluster ARN."
  value       = aws_ecs_cluster.main.arn
}

output "ecs_task_execution_role_arn" {
  description = "ECS task execution role ARN."
  value       = aws_iam_role.ecs_task_execution.arn
}

output "service_connect_namespace" {
  description = "Cloud Map HTTP namespace used by ECS Service Connect."
  value       = aws_service_discovery_http_namespace.main.name
}

output "data_private_dns_namespace" {
  description = "Private DNS namespace used by the standalone migration task."
  value       = aws_service_discovery_private_dns_namespace.data.name
}

output "frontend_url" {
  description = "Public URL of the DevSync frontend through the ALB."
  value       = "http://${aws_lb.main.dns_name}"
}

output "frontend_target_group_arn" {
  description = "Frontend ALB target group ARN."
  value       = aws_lb_target_group.frontend.arn
}

output "backend_task_definition_arn" {
  description = "Backend task definition ARN."
  value       = aws_ecs_task_definition.backend.arn
}

output "chat_task_definition_arn" {
  description = "Chat task definition ARN."
  value       = aws_ecs_task_definition.chat.arn
}

output "frontend_task_definition_arn" {
  description = "Frontend task definition ARN."
  value       = aws_ecs_task_definition.frontend.arn
}

output "postgres_task_definition_arn" {
  description = "PostgreSQL task definition ARN."
  value       = aws_ecs_task_definition.postgres.arn
}

output "mongodb_task_definition_arn" {
  description = "MongoDB task definition ARN."
  value       = aws_ecs_task_definition.mongodb.arn
}

output "redis_task_definition_arn" {
  description = "Redis task definition ARN."
  value       = aws_ecs_task_definition.redis.arn
}

output "migration_task_definition_arn" {
  description = "One-shot migration task definition ARN."
  value       = aws_ecs_task_definition.migration.arn
}

output "private_subnet_ids" {
  description = "Private subnet IDs for Fargate tasks."
  value       = [for az in local.availability_zones : aws_subnet.private[az].id]
}

output "ecs_tasks_security_group_id" {
  description = "Security group attached to all Fargate tasks."
  value       = aws_security_group.tasks.id
}
