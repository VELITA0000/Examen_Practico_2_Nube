variable "region" {
  type        = string
  description = "Región AWS (debe coincidir con AWS_REGION del .env del examen)."
  default     = "us-east-1"
}

variable "availability_zone" {
  type        = string
  description = "AZ de la subnet default donde caen las instancias (VPC default)."
  default     = "us-east-1b"
}

variable "allowed_ssh_cidr" {
  type    = string
  default = "0.0.0.0/0"
}

variable "cluster_token" {
  type        = string
  description = "Token compartido entre controller y worker k3s."
  default     = "super-secret-cluster-token"
  sensitive   = true
}

variable "name_prefix" {
  type        = string
  description = "Prefijo para nombres de recursos (evita choques en cuentas compartidas)."
  default     = "examen2-k3s"
}

variable "instance_type" {
  type        = string
  description = "Tipo EC2 para controller y worker. En voclabs suele haber DENY a medium+; por defecto t3.small."
  default     = "t3.small"
}
