variable "location" {
  description = "The Azure region to deploy resources into."
  default     = "eastus"
  type        = string
}

variable "prefix" {
  description = "A prefix for all resources to ensure uniqueness."
  default     = "ragchat"
  type        = string
}
