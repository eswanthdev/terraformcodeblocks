# terraformcodeblocks

Sample infrastructure code for testing the CostLens code check. Nothing here is deployed.

- `orders/` is Terraform for a made-up order service.
- `reports/` is a CloudFormation template for a made-up reporting job.
- `azure-shop/` is Terraform (azurerm) for a made-up shop on Azure, checked against the Azure policies written in CostLens.

Some resources break common cost policies on purpose (gp2 disks, large function memory, an unused public address), so the check has
something to find. The names, sizes and Regions are examples. There are no credentials and no account numbers in this repository.
