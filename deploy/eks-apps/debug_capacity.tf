############################################
# TEMP: Section 3 capacity tests. Read-only. Delete after.
############################################

output "debug_capacity" {
  value = [for p in data.kubernetes_resources.dbg_all_pods.objects : {
    ns        = p.metadata.namespace
    pod       = p.metadata.name
    phase     = try(p.status.phase, null)
    node      = try(p.spec.nodeName, null)
    resources = try(p.spec.containers[0].resources, null)
    grace     = try(p.spec.terminationGracePeriodSeconds, null)
    deleting  = try(p.metadata.deletionTimestamp, null)
    scheduled = try([for c in p.status.conditions : "${c.status} ${try(c.reason, "")}: ${try(c.message, "")}" if c.type == "PodScheduled"][0], null)
  } if can(regex("agents$|agentpool", p.metadata.namespace))]
}
