############################################
# TEMP: read-only checks before the KP monitoring package goes in.
# Data sources are read at plan time, so the answers show under
# "Changes to Outputs" in the plan. Delete this file after the swap.
############################################

# TFE pods: labels and declared container ports (the node collector keeps port 9090)
data "kubernetes_resources" "pf_tfe_pods" {
  api_version    = "v1"
  kind           = "Pod"
  namespace      = "tfe"
  label_selector = "app=terraform-enterprise"
}

# Kubelet version per node (1.33+ authorizes /pods against nodes/pods)
data "kubernetes_resources" "pf_nodes" {
  api_version = "v1"
  kind        = "Node"
}

# Leftovers in the old namespace that could hang its deletion
data "kubernetes_resources" "pf_old_ns_pods" {
  api_version = "v1"
  kind        = "Pod"
  namespace   = "dynatrace"
}

data "kubernetes_resources" "pf_crds" {
  api_version = "apiextensions.k8s.io/v1"
  kind        = "CustomResourceDefinition"
}

output "debug_preflight" {
  value = {
    tfe_pods = {
      for p in data.kubernetes_resources.pf_tfe_pods.objects : p.metadata.name => {
        app_label = try(p.metadata.labels.app, null)
        ports     = flatten([for c in p.spec.containers : [for port in try(c.ports, []) : port.containerPort]])
      }
    }
    kubelet_versions   = distinct([for n in data.kubernetes_resources.pf_nodes.objects : n.status.nodeInfo.kubeletVersion])
    old_namespace_pods = [for p in data.kubernetes_resources.pf_old_ns_pods.objects : p.metadata.name]
    dynatrace_crds     = [for c in data.kubernetes_resources.pf_crds.objects : c.metadata.name if strcontains(c.metadata.name, "dynatrace")]
  }
}
