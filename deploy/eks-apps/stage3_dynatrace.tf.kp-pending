############################################
# Stage 3 - Observability: the KP monitoring package, unchanged
#   monitoring/values-gateway.yaml -> release "dynatrace-collector" (Deployment x2)
#   monitoring/values-node.yaml    -> release "tfe-node-metrics"   (DaemonSet)
# Names match KP (namespace, releases, secret), so the test runs exactly
# what KP gets. The previous sandbox build is in stage3_dynatrace.tf.bak.
############################################

variable "dynatrace_env_url" {
  type        = string
  description = "e.g. https://abc12345.live.dynatrace.com (no trailing slash)"
}

variable "dynatrace_data_ingest_token" {
  type      = string
  sensitive = true
}

# Not used any more. Declared so the existing workspace variable doesn't warn.
variable "cluster_collector_replicas" {
  type    = number
  default = 1
}

locals {
  otel_ns            = "kp-cis-aks-terraform-enterprise-ot-dev"
  otel_chart_version = "0.183.2"

  # Sandbox token is a platform token (dt0s16.*) -> Bearer.
  # KP's DT_API_TOKEN is the package default, Api-Token.
  dt_auth_scheme = "Bearer"

  otel_overrides = yamlencode({
    global = {
      clusterName  = local.cluster_name
      dtAuthScheme = local.dt_auth_scheme
    }
  })
}

resource "kubernetes_namespace" "otel" {
  metadata {
    name = local.otel_ns
  }
}

# Same secret name and keys as KP
resource "kubernetes_secret" "dt" {
  metadata {
    name      = "dynatrace-otelcol-dt-api-credentials"
    namespace = kubernetes_namespace.otel.metadata[0].name
  }
  data = {
    DT_API_TOKEN = var.dynatrace_data_ingest_token
    DT_ENDPOINT  = "${var.dynatrace_env_url}/api/v2/otlp"
  }
}

# monitoring/rbac-lease.yaml, as Terraform
resource "kubernetes_role_v1" "otel_lease" {
  metadata {
    name      = "tfe-otel-leader-election"
    namespace = kubernetes_namespace.otel.metadata[0].name
  }
  rule {
    api_groups = ["coordination.k8s.io"]
    resources  = ["leases"]
    verbs      = ["get", "list", "watch", "create", "update", "patch"]
  }
}

resource "kubernetes_role_binding_v1" "otel_lease" {
  metadata {
    name      = "tfe-otel-leader-election"
    namespace = kubernetes_namespace.otel.metadata[0].name
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.otel_lease.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = "dynatrace-collector-opentelemetry-collector"
    namespace = kubernetes_namespace.otel.metadata[0].name
  }
}

resource "helm_release" "kp_gateway" {
  name            = "dynatrace-collector"
  repository      = "https://open-telemetry.github.io/opentelemetry-helm-charts"
  chart           = "opentelemetry-collector"
  version         = local.otel_chart_version
  namespace       = kubernetes_namespace.otel.metadata[0].name
  wait            = true
  timeout         = 600
  atomic          = true
  cleanup_on_fail = true

  values = [
    file("${path.module}/monitoring/values-gateway.yaml"),
    local.otel_overrides,
  ]

  depends_on = [
    kubernetes_secret.dt,
    kubernetes_role_binding_v1.otel_lease,
  ]
}

resource "helm_release" "kp_node" {
  name            = "tfe-node-metrics"
  repository      = "https://open-telemetry.github.io/opentelemetry-helm-charts"
  chart           = "opentelemetry-collector"
  version         = local.otel_chart_version
  namespace       = kubernetes_namespace.otel.metadata[0].name
  wait            = true
  timeout         = 600
  atomic          = true
  cleanup_on_fail = true

  values = [
    file("${path.module}/monitoring/values-node.yaml"),
    local.otel_overrides,
  ]

  # Node collectors send to the gateway Service
  depends_on = [helm_release.kp_gateway]
}

# --- TEMP: pod status in the OTel namespace ---
data "kubernetes_resources" "obs_pods" {
  api_version = "v1"
  kind        = "Pod"
  namespace   = local.otel_ns
  depends_on  = [helm_release.kp_node]
}

output "debug_obs_pods" {
  value = {
    for p in data.kubernetes_resources.obs_pods.objects :
    p.metadata.name => {
      phase     = try(p.status.phase, null)
      ready     = try(alltrue([for c in p.status.containerStatuses : c.ready]), false)
      restarts  = try(sum([for c in p.status.containerStatuses : c.restartCount]), 0)
      waiting   = try([for c in p.status.containerStatuses : "${c.state.waiting.reason}: ${try(c.state.waiting.message, "")}"][0], null)
      last_term = try([for c in p.status.containerStatuses : "${c.lastState.terminated.reason} exit=${c.lastState.terminated.exitCode} ${try(c.lastState.terminated.message, "")}"][0], null)
    }
  }
}

output "dynatrace_otel_endpoint" {
  value = "${var.dynatrace_env_url}/api/v2/otlp"
}
