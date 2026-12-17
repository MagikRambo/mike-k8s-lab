terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.0"
    }
    onepassword = {
      source  = "1Password/onepassword"
      version = "~> 2.0"
    }
  }

  # Lives in the storage account this config creates. On a brand-new
  # subscription, comment this out for the first apply, then run
  # `terraform init -migrate-state` to move the state here.
  backend "azurerm" {
    resource_group_name  = "mike-dev-tfstate-rg"
    storage_account_name = "mikedevtfstate"
    container_name       = "tfstate"
    key                  = "bootstrap.tfstate"
  }
}

provider "azurerm" {
  features {}
}

provider "azuread" {}

provider "onepassword" {
  service_account_token = var.op_service_account_token
}
