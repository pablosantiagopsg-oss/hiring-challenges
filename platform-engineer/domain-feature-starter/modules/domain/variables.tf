variable "domain" {
  description = "Short domain identifier."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.domain))
    error_message = "Domain must start with a lowercase letter and contain only lowercase letters, digits, or hyphens."
  }
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "Environment must be dev, test, or prod."
  }
}

variable "catalog_name" {
  description = "Example catalog name for the domain/environment."
  type        = string
}

variable "data_classification" {
  description = "Example data classification for the domain."
  type        = string

  validation {
    condition     = contains(["internal", "confidential", "restricted"], var.data_classification)
    error_message = "Use an approved example classification: internal, confidential, or restricted."
  }
}

variable "owner_group" {
  description = "Example owner group for the domain."
  type        = string
}

variable "external_ingestion" {
  description = "Optional feature: ingestion from an approved external database over private connectivity. null(default) -> disabled. Only domains in local.external_ingestion_allowed_domains may set it."
  type = object({
    source_name           = string # approved external source name
    private_endpoint_name = string # name of private endpoint to establish external connection
    approval_ref          = string # security approval ref
  })
  default = null

  validation {
    condition     = var.external_ingestion == null || can(regex("^[a-z][a-z0-9-]*$", var.external_ingestion.source_name))
    error_message = "source_name must be lowercase letters, digits or hyphens."
  }
}