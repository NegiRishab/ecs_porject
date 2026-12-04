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

variable "backend_secret_parameter_arns" {
  description = "SSM Parameter Store SecureString ARNs keyed by backend environment variable name. Values are references, never secret values."
  type        = map(string)
  default     = {}
}

variable "chat_secret_parameter_arns" {
  description = "SSM Parameter Store SecureString ARNs keyed by chat environment variable name."
  type        = map(string)
  default     = {}
}

variable "migration_secret_parameter_arns" {
  description = "SSM Parameter Store SecureString ARNs keyed by migration environment variable name."
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  description = "CloudWatch log retention period."
  type        = number
  default     = 14
}

variable "cloudinary_cloud_name" {
  description = "Non-secret Cloudinary cloud name passed to the backend."
  type        = string
  default     = ""
}

variable "elastic_email_from" {
  description = "Verified Elastic Email sender address passed to the backend."
  type        = string
  default     = ""
}
