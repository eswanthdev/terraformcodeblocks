variable "region" {
  description = "Where the order service runs"
  type        = string
  default     = "ap-south-1"
}

variable "api_size" {
  description = "Server size for the API"
  type        = string
  default     = "t3.large"
}

variable "worker_disk_type" {
  description = "Disk type for the worker. No default: the pipeline sets it."
  type        = string
}

variable "db_password" {
  description = "Set by the pipeline, never written here"
  type        = string
  sensitive   = true
}
