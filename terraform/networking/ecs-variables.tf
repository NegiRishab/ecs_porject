variable "backend_image" {
  description = "Pinned existing DevSync backend image."
  type        = string
  default     = "ankit42098/devsync-main:sha-46986102dd729ae0fcc4950c74af4ddda67e118f-41198550343-1"
}

variable "chat_image" {
  description = "Pinned existing DevSync chat image."
  type        = string
  default     = "ankit42098/devsync-chat:sha-774e1cb4326affa1983cb354042501e99e1f8c10-41198535485-1"
}

variable "frontend_image" {
  description = "Pinned existing DevSync frontend image."
  type        = string
  default     = "ankit42098/devsync-frontend:sha-95c8b276bd3f2526d3ac8a8cbbaa59c389c6a880-41198514458-1"
}

variable "migration_image" {
  description = "Pinned one-shot DevSync TypeORM migration image."
  type        = string
  default     = "ankit42098/devsync-backend-migrate:sha-46986102dd729ae0fcc4950c74af4ddda67e118f-41198550343-1"
}

variable "app_environment" {
  description = "DevSync runtime settings and disposable database credentials. Stored in Terraform state and ECS task definitions."
  type        = map(string)
  sensitive   = true

  validation {
    condition = alltrue([
      for key in [
        "POSTGRES_DB",
        "POSTGRES_USER",
        "POSTGRES_PASSWORD",
        "REDIS_PASSWORD",
        "MONGO_ROOT_USERNAME",
        "MONGO_ROOT_PASSWORD",
        "JWT_SECRET"
      ] : contains(keys(var.app_environment), key)
    ])
    error_message = "app_environment must include POSTGRES_DB, POSTGRES_USER, POSTGRES_PASSWORD, REDIS_PASSWORD, MONGO_ROOT_USERNAME, MONGO_ROOT_PASSWORD and JWT_SECRET."
  }
}

variable "log_retention_days" {
  description = "CloudWatch log retention period."
  type        = number
  default     = 14
}

variable "enable_application_services" {
  description = "Start backend, chat and frontend only after the one-time database migration has completed."
  type        = bool
  default     = false
}
