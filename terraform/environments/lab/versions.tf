terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.111.1"
    }
  }

  # Local state for now; it is git-ignored and backed up with the operator's
  # files. Moving to a remote backend is tracked in docs/roadmap.md.
}
