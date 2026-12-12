locals {
  # Only these domains may enable external ingestion.
  # Changes to this list require platform-team approval (see .github/CODEOWNERS).
  external_ingestion_allowed_domains = ["energy"]

  base_configuration = {
    domain              = var.domain
    environment         = var.environment
    catalog_name        = var.catalog_name
    data_classification = var.data_classification
    owner_group         = var.owner_group
  }

  # The key only exists when the feature is on, so domains that don't use it
  # keep EXACTLY the same configuration as before.
  external_ingestion_configuration = var.external_ingestion == null ? {} : {
    external_ingestion = {
      source_name           = var.external_ingestion.source_name
      private_endpoint_name = var.external_ingestion.private_endpoint_name
      approval_ref          = var.external_ingestion.approval_ref
      target_catalog        = var.catalog_name
    }
  }
}

resource "terraform_data" "domain_configuration" {
  input = merge(local.base_configuration, local.external_ingestion_configuration)

  lifecycle {
    precondition {
      condition     = var.external_ingestion == null || contains(local.external_ingestion_allowed_domains, var.domain)
      error_message = "external_ingestion is not approved for domain '${var.domain}'. Allowed domains: ${join(", ", local.external_ingestion_allowed_domains)}. Request approval from the platform team."
    }
  }

  # In a real module, the following would go (pseudocode):
  #   azurerm_private_endpoint, databricks_connection (Unity Catalog),
  #   databricks_grants on the connection restricted to var.owner_group,
  #   all wrapped in count = var.external_ingestion == null ? 0 : 1
}