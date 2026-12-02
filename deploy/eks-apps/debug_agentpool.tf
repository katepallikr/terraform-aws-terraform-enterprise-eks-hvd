############################################
# TEMP: why the operator isn't starting agents. Read-only. Delete after.
############################################

data "kubernetes_resources" "dbg_agentpools" {
  for_each    = var.deploy_agentpools ? local.pool_ns : {}
  api_version = "app.terraform.io/v1alpha2"
  kind        = "AgentPool"
  namespace   = each.value
}

data "kubernetes_resources" "dbg_pool_deploys" {
  for_each    = local.pool_ns
  api_version = "apps/v1"
  kind        = "Deployment"
  namespace   = each.value
}

data "kubernetes_resources" "dbg_operator_pods" {
  api_version = "v1"
  kind        = "Pod"
  namespace   = "tfc-operator"
}

output "debug_agentpool_status" {
  value = {
    agentpools = {
      for org, d in data.kubernetes_resources.dbg_agentpools : org => [
        for a in d.objects : {
          name        = a.metadata.name
          pool_id     = try(a.status.agentPoolID, null)
          conditions  = try([for c in a.status.conditions : "${c.type}=${c.status} ${try(c.reason, "")}: ${try(c.message, "")}"], [])
          observed_gen = try(a.status.observedGeneration, null)
        }
      ]
    }
    deployments = {
      for org, d in data.kubernetes_resources.dbg_pool_deploys : org => [
        for dep in d.objects : "${dep.metadata.name} ready=${coalesce(try(dep.status.readyReplicas, null), 0)}/${coalesce(try(dep.spec.replicas, null), 0)}"
      ]
    }
    operator_pods = {
      for p in data.kubernetes_resources.dbg_operator_pods.objects : p.metadata.name => {
        phase    = try(p.status.phase, null)
        ready    = try(alltrue([for c in p.status.containerStatuses : c.ready]), false)
        restarts = try(sum([for c in p.status.containerStatuses : c.restartCount]), 0)
        waiting  = try([for c in p.status.containerStatuses : "${c.state.waiting.reason}: ${try(c.state.waiting.message, "")}"][0], null)
      }
    }
  }
}
