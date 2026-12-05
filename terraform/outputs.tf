output "image_id" {
  description = "Docker image ID built by Terraform"
  value       = docker_image.webserver.image_id
}

output "image_name" {
  description = "Docker image name and tag"
  value       = docker_image.webserver.name
}

output "container_id" {
  description = "ID of the running Docker container"
  value       = docker_container.webserver.id
}

output "container_name" {
  description = "Name of the running Docker container"
  value       = docker_container.webserver.name
}

output "website_url" {
  description = "Local URL to access the deployed web dashboard"
  value       = "http://localhost:${var.host_port}"
}

output "health_check_url" {
  description = "Local URL for the Nginx health-check endpoint"
  value       = "http://localhost:${var.host_port}/health"
}
