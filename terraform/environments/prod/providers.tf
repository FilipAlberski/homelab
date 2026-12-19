# Credentials come from the environment, never from files in this repository:
#   PROXMOX_VE_ENDPOINT   e.g. https://pve.example.internal:8006/
#   PROXMOX_VE_API_TOKEN  user@realm!tokenid=secret (least-privilege token)
#   PROXMOX_VE_INSECURE   true only while the API uses a self-signed certificate
provider "proxmox" {}
