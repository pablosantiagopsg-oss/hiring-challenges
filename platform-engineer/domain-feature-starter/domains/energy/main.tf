terraform {
  required_version = ">= 1.4.0"
}

module "domain" {
  source = "../../modules/domain"

  domain              = "energy"
  environment         = "dev"
  catalog_name        = "energy_dev"
  data_classification = "confidential"
  owner_group         = "grp-energy-data"
  external_ingestion = {
    source_name           = "external-db"
    private_endpoint_name = "pe-energy-dev-external-db"
    approval_ref          = "TCK-1234" # approval ticket reference
  }
}

output "domain_configuration" {
  value = module.domain.configuration
}
