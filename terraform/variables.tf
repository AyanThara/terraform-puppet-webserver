variable "image_name" {
  description = "Name and tag of the custom Debian 12 + Puppet + Nginx Docker image"
  type        = string
  default     = "terraform-puppet-webserver:debian12"
}

variable "container_name" {
  description = "Name of the managed Docker container"
  type        = string
  default     = "terraform-puppet-nginx"
}

variable "host_port" {
  description = "Host port mapped to container port 80"
  type        = number
  default     = 8082
}

variable "container_port" {
  description = "Internal container port where Nginx listens"
  type        = number
  default     = 80
}
