# --- Imports: existing objects to adopt when absent from state ---
# Retained for state recovery; review the complete plan before any apply.

import {
  to = truenas_dataset.media
  id = "data/media"
}
import {
  to = truenas_dataset.books
  id = "data/media/books"
}
import {
  to = truenas_dataset.movies
  id = "data/media/movies"
}
import {
  to = truenas_dataset.documents
  id = "data/media/documents"
}
import {
  to = truenas_filesystem_permissions.media
  id = "/mnt/data/media"
}
import {
  to = truenas_filesystem_permissions.books
  id = "/mnt/data/media/books"
}
import {
  to = truenas_filesystem_permissions.movies
  id = "/mnt/data/media/movies"
}
import {
  to = truenas_filesystem_permissions.documents
  id = "/mnt/data/media/documents"
}
import {
  to = truenas_nfs_share.movies
  id = "5"
}
import {
  to = truenas_nfs_share.books
  id = "6"
}
import {
  to = truenas_nfs_share.documents
  id = "7"
}

# --- Desired state ---

resource "truenas_dataset" "media" {
  name       = "${truenas_dataset.root.name}/media"
  recordsize = "1M"
  snapdir    = "HIDDEN"
  copies     = 1

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "books" {
  name   = "${truenas_dataset.media.name}/books"
  copies = 1

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "movies" {
  name   = "${truenas_dataset.media.name}/movies"
  copies = 1

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "documents" {
  name   = "${truenas_dataset.media.name}/documents"
  copies = 1

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "media" {
  path      = truenas_dataset.media.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "775"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "books" {
  path      = truenas_dataset.books.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "775"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "movies" {
  path      = truenas_dataset.movies.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "775"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "documents" {
  path      = truenas_dataset.documents.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "775"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "movies" {
  path         = truenas_dataset.movies.mountpoint
  enabled      = true
  hosts        = []
  networks     = []
  ro           = false
  mapall_user  = truenas_user.local["homelab"].username
  mapall_group = truenas_group.local["homelab"].name

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "books" {
  path         = truenas_dataset.books.mountpoint
  enabled      = true
  hosts        = []
  networks     = []
  ro           = false
  mapall_user  = truenas_user.local["homelab"].username
  mapall_group = truenas_group.local["homelab"].name

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "documents" {
  path         = truenas_dataset.documents.mountpoint
  enabled      = true
  hosts        = []
  networks     = []
  ro           = false
  mapall_user  = truenas_user.local["homelab"].username
  mapall_group = truenas_group.local["homelab"].name

  lifecycle {
    prevent_destroy = true
  }
}
