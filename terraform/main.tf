locals {
  docker_dir  = abspath("${path.module}/../docker")
  puppet_dir  = abspath("${path.module}/../puppet")
  website_dir = abspath("${path.module}/../website")
}

resource "docker_image" "webserver" {
  name = var.image_name

  build {
    context    = local.docker_dir
    dockerfile = "Dockerfile"
    tag        = [var.image_name]
  }

  triggers = {
    dockerfile_sha256 = filesha256("${local.docker_dir}/Dockerfile")
  }
}

resource "docker_container" "webserver" {
  name    = var.container_name
  image   = docker_image.webserver.image_id
  init    = true
  restart = "unless-stopped"

  ports {
    internal = var.container_port
    external = var.host_port
  }

  volumes {
    host_path      = local.puppet_dir
    container_path = "/opt/puppet"
  }

  volumes {
    host_path      = local.website_dir
    container_path = "/opt/website"
  }
}

resource "terraform_data" "puppet_apply" {
  depends_on = [docker_container.webserver]

  triggers_replace = [
    docker_container.webserver.id,
    filesha256("${local.puppet_dir}/manifests/site.pp"),
    filesha256("${local.puppet_dir}/files/nginx.conf"),
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]
    command     = <<-EOT
      docker exec ${docker_container.webserver.name} puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp
      rc=$?
      if [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]; then
        exit 0
      else
        exit "$rc"
      fi
    EOT
  }
}
