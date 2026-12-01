############################################
# TEMP: why a node collector is Pending. Read-only. Delete after.
############################################

data "kubernetes_resources" "dbg_otel_pods" {
  api_version = "v1"
  kind        = "Pod"
  namespace   = local.otel_ns
}

data "kubernetes_resources" "dbg_all_pods" {
  api_version = "v1"
  kind        = "Pod"
}

data "kubernetes_resources" "dbg_nodes" {
  api_version = "v1"
  kind        = "Node"
}

data "kubernetes_resources" "dbg_old_ns" {
  api_version    = "v1"
  kind           = "Namespace"
  field_selector = "metadata.name=dynatrace"
}

output "debug_sched" {
  value = {
    pending = {
      for p in data.kubernetes_resources.dbg_otel_pods.objects : p.metadata.name => {
        node      = try(p.spec.nodeName, null)
        scheduled = try([for c in p.status.conditions : "${c.status} ${try(c.reason, "")}: ${try(c.message, "")}" if c.type == "PodScheduled"][0], null)
      } if try(p.status.phase, "") == "Pending"
    }
    nodes = {
      for n in data.kubernetes_resources.dbg_nodes.objects : n.metadata.name => {
        instance_type = try(n.metadata.labels["node.kubernetes.io/instance-type"], null)
        max_pods      = try(n.status.allocatable.pods, null)
        cpu           = try(n.status.allocatable.cpu, null)
        memory        = try(n.status.allocatable.memory, null)
        pods_on_node  = length([for p in data.kubernetes_resources.dbg_all_pods.objects : p if try(p.spec.nodeName, "") == n.metadata.name && !contains(["Succeeded", "Failed"], try(p.status.phase, ""))])
        taints        = try([for t in n.spec.taints : "${t.key}=${try(t.value, "")}:${t.effect}"], [])
      }
    }
    old_dynatrace_ns = [for ns in data.kubernetes_resources.dbg_old_ns.objects : try(ns.status.phase, "?")]
  }
}
