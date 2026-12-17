variable "db_password" {
  type        = string
  description = "PostgreSQL administrator password"
  sensitive   = true
}

variable "db_username" {
  type        = string
  description = "PostgreSQL administrator login"
  default     = "labuser"
}

variable "db_name" {
  type        = string
  description = "Application database name"
  default     = "labdb"
}

variable "location" {
  type        = string
  description = "Azure region"
  default     = "North Europe"
}

variable "resource_group_name" {
  type        = string
  description = "Azure resource group name"
  default     = "lab-resources-eu"
}

variable "acr_name" {
  type        = string
  description = "Globally unique Azure Container Registry name"
  default     = "labacrpavlo2026"
}

variable "pg_server_name" {
  type        = string
  description = "Globally unique Azure PostgreSQL Flexible Server name"
  default     = "lab-pg-pavlo-2026"
}

variable "github_repository" {
  type        = string
  description = "GitHub repository in owner/repo format for OIDC trust"
  default     = "brozhko/lab-app"
}

variable "image_tag" {
  type        = string
  description = "Initial container image tag in ACR"
  default     = "initial"
}

variable "alert_email" {
  type        = string
  description = "Email address for Azure Monitor alerts"
  sensitive   = true
}

variable "cache_enabled" {
  type        = bool
  description = "Enable or disable Redis cache-aside in the API"
  default     = true
}

variable "cache_ttl_seconds" {
  type        = number
  description = "Cache TTL in seconds for GET /api/posts"
  default     = 45
}
