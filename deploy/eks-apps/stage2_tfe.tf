variable "tfe_image_tag" {
  type = string
}

variable "tfe_lb_public_subnet_ids" {
  type    = list(string)
  default = ["subnet-03ec7bbcd68f0bb18", "subnet-0d900bf55d5c4c4d9"]
}

variable "create_dns_record" {
  type    = bool
  default = true
}

variable "dns_zone_name" {
  type    = string
  default = "kranthi-katepalli.sbx.hashidemos.io"
}

resource "helm_release" "tfe" {
  name       = "terraform-enterprise"
  repository = "https://helm.releases.hashicorp.com"
  chart      = "terraform-enterprise"
  version    = "2.1.1"
  namespace  = kubernetes_namespace.tfe.metadata[0].name
  timeout    = 1200
  wait       = false

  values = [
    local.infra.helm_overrides_values,
    yamlencode({
      replicaCount = var.lab_tfe_replicas
      image = {
        tag = var.tfe_image_tag
      }
      tls = {
        certificateSecret = kubernetes_secret.tfe_certs.metadata[0].name
        caCertData        = base64encode(tls_self_signed_cert.ca.cert_pem)
      }
      tfe = {
        metrics = {
          enable    = true
          httpPort  = 9090
          httpsPort = 9091
        }
      }
      env = {
        secretRefs = [{ name = kubernetes_secret.tfe_secrets.metadata[0].name }]
        variables = merge(
          {
            TFE_IACT_SUBNETS    = "10.0.0.0/16,99.184.59.36/32"
            TFE_IACT_TIME_LIMIT = "120"
          },
          local.lab_capacity_env,
        )
      }
      pod = {
        annotations = {
          "config-rev" = local.lab_config_rev
        }
      }
      service = {
        annotations = {
          "service.beta.kubernetes.io/aws-load-balancer-scheme"  = "internet-facing"
          "service.beta.kubernetes.io/aws-load-balancer-subnets" = join(",", var.tfe_lb_public_subnet_ids)
        }
      }
    })
  ]

  depends_on = [
    helm_release.aws_lb_controller,
    kubernetes_secret.tfe_image_pull,
  ]
}

data "kubernetes_service" "tfe" {
  metadata {
    name      = "terraform-enterprise"
    namespace = kubernetes_namespace.tfe.metadata[0].name
  }
  depends_on = [helm_release.tfe]
}

locals {
  tfe_nlb_hostname = try(data.kubernetes_service.tfe.status[0].load_balancer[0].ingress[0].hostname, "")
}

data "aws_route53_zone" "this" {
  count = var.create_dns_record ? 1 : 0
  name  = var.dns_zone_name
}

resource "aws_route53_record" "tfe" {
  count   = var.create_dns_record ? 1 : 0
  zone_id = data.aws_route53_zone.this[0].zone_id
  name    = var.tfe_fqdn
  type    = "CNAME"
  ttl     = 60
  records = [local.tfe_nlb_hostname]
}

output "tfe_nlb_hostname" {
  value = local.tfe_nlb_hostname
}

output "tfe_url" {
  value = "https://${var.tfe_fqdn}"
}

############################################
# LAB: Section 3 capacity tests. Defaults = current behaviour.
############################################
variable "lab_tfe_replicas" {
  type    = number
  default = 1
}

variable "lab_capacity_concurrency" {
  type    = string
  default = ""
}

variable "lab_capacity_cpu" {
  type    = string
  default = ""
}

variable "lab_capacity_memory" {
  type    = string
  default = ""
}

locals {
  lab_capacity_env = { for k, v in {
    TFE_CAPACITY_CONCURRENCY = var.lab_capacity_concurrency
    TFE_CAPACITY_CPU         = var.lab_capacity_cpu
    TFE_CAPACITY_MEMORY      = var.lab_capacity_memory
  } : k => v if v != "" }

  # "3" keeps today's pods untouched; any capacity setting restarts them.
  lab_config_rev = length(local.lab_capacity_env) == 0 ? "3" : "3-${var.lab_capacity_concurrency}-${var.lab_capacity_cpu}-${var.lab_capacity_memory}"
}
