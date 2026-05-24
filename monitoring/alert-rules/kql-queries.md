# KQL Queries – Azure Monitor / Log Analytics

All queries target the Log Analytics workspace linked to the AKS cluster
(Container Insights). Run them in the **Logs** blade of your workspace or
embed them in Azure Monitor Workbooks.

---

## 1. Pod Restart Counts (last 1 hour)

Identifies containers in a crash-loop pattern. Alert threshold: > 5 restarts.

```kusto
KubePodInventory
| where TimeGenerated > ago(1h)
| where Namespace in ("demo-dev", "demo-prod")
| summarize Restarts = sum(PodRestartCount) by ContainerName, Namespace, PodStatus
| where Restarts > 0
| order by Restarts desc
```

---

## 2. Node CPU Utilisation (15-minute average)

Used by the Terraform-provisioned metric alert as a basis for threshold tuning.

```kusto
Perf
| where TimeGenerated > ago(15m)
| where ObjectName == "K8SNode" and CounterName == "cpuUsageNanoCores"
| summarize AvgCPU = avg(CounterValue) / 1e9 * 100 by Computer, bin(TimeGenerated, 1m)
| render timechart
```

---

## 3. Node Memory Utilisation

```kusto
Perf
| where TimeGenerated > ago(1h)
| where ObjectName == "K8SNode" and CounterName == "memoryRssBytes"
| summarize AvgMemMB = avg(CounterValue) / 1024 / 1024 by Computer, bin(TimeGenerated, 5m)
| render timechart
```

---

## 4. Container CPU Requests vs Limits

Identifies over-provisioned or under-provisioned containers.

```kusto
KubePodInventory
| where TimeGenerated > ago(5m)
| where Namespace in ("demo-dev", "demo-prod")
| project ContainerName, Namespace, ContainerCpuRequest = ContainerRequestedCpu, ContainerCpuLimit = ContainerLimitCpu
| where isnotnull(ContainerCpuRequest)
| extend UtilisationRatio = ContainerCpuRequest / ContainerCpuLimit
| order by UtilisationRatio desc
```

---

## 5. Deployment Rollout Events (correlate with pipeline runs)

```kusto
KubeEvents
| where TimeGenerated > ago(2h)
| where Namespace in ("demo-dev", "demo-prod")
| where Reason in ("ScalingReplicaSet", "Pulled", "Started", "Created", "BackOff", "Unhealthy")
| project TimeGenerated, Namespace, Name, Reason, Message, SourceComponent
| order by TimeGenerated desc
```

---

## 6. HTTP 5xx Errors from Ingress Controller

Requires nginx ingress controller with log forwarding enabled.

```kusto
ContainerLog
| where TimeGenerated > ago(1h)
| where LogEntry contains "nginx"
| where LogEntry matches regex @'" [5][0-9]{2} '
| extend StatusCode = extract(@'" ([0-9]{3}) ', 1, LogEntry)
| summarize ErrorCount = count() by StatusCode, bin(TimeGenerated, 1m)
| render timechart
```

---

## 7. Post-Migration Performance Baseline

Compare key metrics between two time windows (before vs after migration).

```kusto
let before = Perf
| where TimeGenerated between (ago(14d) .. ago(7d))
| where ObjectName == "K8SNode" and CounterName == "cpuUsageNanoCores"
| summarize AvgCPU_Before = avg(CounterValue) / 1e9 * 100;

let after = Perf
| where TimeGenerated > ago(7d)
| where ObjectName == "K8SNode" and CounterName == "cpuUsageNanoCores"
| summarize AvgCPU_After = avg(CounterValue) / 1e9 * 100;

before | join kind=fullouter after on $left.$table == $right.$table
| project AvgCPU_Before, AvgCPU_After,
          DeltaPct = round((AvgCPU_After - AvgCPU_Before) / AvgCPU_Before * 100, 2)
```

---

## 8. Alert Noise Analysis

Helps identify which alert rules fire most frequently (for threshold tuning).

```kusto
AzureActivity
| where TimeGenerated > ago(7d)
| where OperationNameValue == "microsoft.insights/alertrules/activated/action"
| summarize AlertCount = count() by Resource, bin(TimeGenerated, 1d)
| order by AlertCount desc
| render barchart
```
