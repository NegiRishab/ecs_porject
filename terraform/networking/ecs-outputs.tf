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

output "devsync_secret_arn" {
  description = "ARN of the Terraform-managed DevSync Secrets Manager secret."
  value       = aws_secretsmanager_secret.devsync.arn
}

output "service_connect_namespace" {
  description = "Cloud Map HTTP namespace used by ECS Service Connect."
  value       = aws_service_discovery_http_namespace.main.name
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

output "migration_task_definition_arn" {
  description = "One-shot migration task definition ARN."
  value       = aws_ecs_task_definition.migration.arn
}
