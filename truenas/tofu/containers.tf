resource "truenas_dataset" "containers" {
  name = "data/containers"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "containers" {
  path      = truenas_dataset.containers.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "770"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "containers" {
  path     = truenas_dataset.containers.mountpoint
  enabled  = true
  hosts    = []
  networks = []
  ro       = false

  lifecycle {
    prevent_destroy = true
  }
}
