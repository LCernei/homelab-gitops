resource "truenas_dataset" "docker_appdata" {
  name = "data/docker-appdata"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "docker_appdata" {
  path      = truenas_dataset.docker_appdata.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "770"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "docker_appdata" {
  path     = truenas_dataset.docker_appdata.mountpoint
  enabled  = true
  hosts    = []
  networks = []
  ro       = false

  lifecycle {
    prevent_destroy = true
  }
}
