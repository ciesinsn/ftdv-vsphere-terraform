# LAB-ONLY AUTHENTICATION: enter values in terraform.tfvars (gitignored).
variable "vcenter_server" {
  type = string
}
variable "vcenter_username" {
  type = string
}
variable "vcenter_password" {
  type      = string
  sensitive = true
}
variable "vcenter_allow_unverified_ssl" {
  type    = bool
  default = false
}

variable "scc_base_url" {
  type = string
}
variable "scc_api_token" {
  type      = string
  sensitive = true
}

# cdFMC/FMC provider for cluster membership management.
# For cdFMC, fmc_url should be the regional /firewall base URI.
variable "fmc_url" {
  type = string
}
variable "fmc_api_token" {
  type      = string
  sensitive = true
}
variable "fmc_insecure" {
  type    = bool
  default = false
}

variable "fmc_deployment_timeout_seconds" {
  description = "Maximum time to wait for cdFMC deployments to finish before a cluster membership change."
  type        = number
  default     = 1800
  validation {
    condition     = var.fmc_deployment_timeout_seconds > 0 && floor(var.fmc_deployment_timeout_seconds) == var.fmc_deployment_timeout_seconds
    error_message = "fmc_deployment_timeout_seconds must be a positive integer."
  }
}

variable "fmc_destroy_deployment_quiet_seconds" {
  description = "Continuous time without an active deployment before allowing VM deletion after cluster removal."
  type        = number
  default     = 120
  validation {
    condition     = var.fmc_destroy_deployment_quiet_seconds >= 1 && floor(var.fmc_destroy_deployment_quiet_seconds) == var.fmc_destroy_deployment_quiet_seconds && var.fmc_destroy_deployment_quiet_seconds < var.fmc_deployment_timeout_seconds
    error_message = "fmc_destroy_deployment_quiet_seconds must be a positive integer less than fmc_deployment_timeout_seconds."
  }
}

# Existing vSphere inventory and OVF networking
variable "datacenter" {
  type = string
}
variable "cluster" {
  type = string
}
variable "datastore" {
  type = string
}
variable "host" {
  type = string
}
variable "resource_pool" {
  description = "Optional resource pool name. If null, use the cluster's Resources root pool."
  type        = string
  default     = null
}
variable "ftdv_ovf_path" {
  description = "Absolute path to Cisco's licensed vCenter-compatible FTDv OVF. Keep all associated VMDKs alongside it."
  type        = string
}
variable "ovf_network_mapping" {
  description = "Cisco OVF network label => role (management, diagnostic, inside, outside, ccl). Inspect OVF and set exact labels."
  type        = map(string)
}
variable "network_roles_order" {
  description = "VM NIC order matching Cisco's OVF for YOUR release; confirm via OVF descriptor."
  type        = list(string)
}
variable "portgroups" {
  description = "Network role => existing vSphere port group name."
  type        = map(string)
}
# Node count, management addressing, and first-boot registration
variable "desired_nodes" {
  type    = number
  default = 2
  validation {
    condition     = var.desired_nodes >= 1 && var.desired_nodes <= 16 && floor(var.desired_nodes) == var.desired_nodes
    error_message = "desired_nodes must be an integer from 1 to 16; confirm your FTDv version and tier's cluster limits."
  }
}
variable "name_prefix" {
  description = "Prefix for FTD node names; the deployment number and node ordinal follow it."
  type        = string
  default     = "ftdv"
}
variable "deployment_number" {
  description = "Non-negative integer that distinguishes the FTD nodes and cluster for this deployment."
  type        = number
  validation {
    condition     = var.deployment_number >= 0 && floor(var.deployment_number) == var.deployment_number
    error_message = "deployment_number must be a non-negative integer."
  }
}
variable "management_cidr" {
  type    = string
  default = "192.168.10.0/24"
}
variable "management_first_host" {
  type    = number
  default = 11
}
variable "management_gateway" {
  type = string
}
variable "dns1" {
  type = string
}
variable "dns2" {
  type    = string
  default = ""
}
variable "fmc_address" {
  type = string
}
variable "registration_key" {
  description = "Used in static/manual FMC mode. In SCC mode registration keys are generated per device."
  type        = string
  sensitive   = true
  default     = null
}
variable "registration_nat_id_prefix" {
  type    = string
  default = "ftdv-lab"
}
variable "admin_password" {
  type      = string
  sensitive = true
}
# SCC onboarding and readiness timeouts
variable "enable_scc_onboarding" {
  description = "When true, reuse the previous CLUS26 SCC device registration pattern. Requires SCCFM credentials."
  type        = bool
  default     = false
}
variable "ftd_readiness_timeout_seconds" {
  description = "Maximum time to wait for FTD SSH and SCC manager configuration."
  type        = number
  default     = 1800
  validation {
    condition     = var.ftd_readiness_timeout_seconds >= 1 && floor(var.ftd_readiness_timeout_seconds) == var.ftd_readiness_timeout_seconds
    error_message = "ftd_readiness_timeout_seconds must be a positive integer."
  }
}
variable "scc_online_timeout_seconds" {
  description = "Maximum time to wait for SCC to report the onboarded device online."
  type        = number
  default     = 1800
  validation {
    condition     = var.scc_online_timeout_seconds >= 1 && floor(var.scc_online_timeout_seconds) == var.scc_online_timeout_seconds
    error_message = "scc_online_timeout_seconds must be a positive integer."
  }
}
variable "scc_access_policy_name" {
  description = "Existing SCC/FMC access policy for the onboarded devices."
  type        = string
  default     = null
}
variable "scc_performance_tier" {
  type    = string
  default = "FTDv30"
}
# cdFMC cluster settings and member count
variable "enable_ftd_cluster" {
  description = "Create and manage a private-cloud FTDv cluster in cdFMC."
  type        = bool
  default     = false
}
variable "ftd_cluster_key" {
  description = "Secret authentication key for cluster control traffic."
  type        = string
  sensitive   = true
  default     = null
  validation {
    condition     = var.ftd_cluster_key == null || try(length(var.ftd_cluster_key) >= 1 && length(var.ftd_cluster_key) <= 63, false)
    error_message = "ftd_cluster_key must contain 1 to 63 characters when set."
  }
}
variable "ftd_cluster_ccl_interface" {
  description = "FTD interface name attached to the dedicated CCL port group, for example Ethernet0/2; verify on your FTD."
  type        = string
  default     = "Ethernet0/2"
}
variable "ftd_cluster_vtep_cidr" {
  description = "Dedicated VTEP/CCL IPv4 subnet, separate from VNI and management networks."
  type        = string
  default     = "192.0.2.0/27"
  validation {
    condition     = can(cidrhost(var.ftd_cluster_vtep_cidr, 16)) && can(cidrnetmask(var.ftd_cluster_vtep_cidr))
    error_message = "ftd_cluster_vtep_cidr must be an IPv4 subnet with at least 16 usable host addresses."
  }
}
variable "ftd_cluster_vni_cidr" {
  description = "Dedicated VNI IPv4 subnet, separate from the VTEP subnet."
  type        = string
  default     = "198.51.100.0/27"
  validation {
    condition     = can(cidrnetmask(var.ftd_cluster_vni_cidr)) && try(tonumber(split("/", var.ftd_cluster_vni_cidr)[1]) >= 24 && tonumber(split("/", var.ftd_cluster_vni_cidr)[1]) <= 27, false)
    error_message = "ftd_cluster_vni_cidr must be an IPv4 /24 through /27 subnet."
  }
}
variable "ftd_cluster_members" {
  description = "Number of existing VMs to include in the cluster. For scale-in, reduce this first and apply before reducing desired_nodes."
  type        = number
  default     = 2
  validation {
    condition     = var.ftd_cluster_members >= 1 && var.ftd_cluster_members <= 16 && floor(var.ftd_cluster_members) == var.ftd_cluster_members
    error_message = "ftd_cluster_members must be an integer from 1 to 16."
  }
}
# VM sizing and datastore placement
variable "cpu" {
  type    = number
  default = 8
}
variable "memory_mb" {
  type    = number
  default = 16384
}
variable "vm_folder" {
  type    = string
  default = null
}
variable "iso_datastore_folder" {
  type    = string
  default = "ftdv-day0"
}
