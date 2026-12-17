resource "azurerm_monitor_diagnostic_setting" "appgw" {
  name                       = "appgw-to-log-analytics"
  target_resource_id         = azurerm_application_gateway.appgw.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.logs.id

  enabled_log {
    category = "ApplicationGatewayAccessLog"
  }

  enabled_log {
    category = "ApplicationGatewayPerformanceLog"
  }

  enabled_log {
    category = "ApplicationGatewayFirewallLog"
  }

  metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_action_group" "email" {
  name                = "ag-lab-alerts"
  resource_group_name = azurerm_resource_group.rg.name
  short_name          = "labalerts"

  email_receiver {
    name                    = "student-email"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

resource "azurerm_monitor_metric_alert" "high_cpu" {
  name                = "alert-api-high-cpu"
  resource_group_name = azurerm_resource_group.rg.name
  scopes              = [azurerm_container_app.api.id]
  description         = "Alert when api-service CPU utilization exceeds 70%"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT1M"
  auto_mitigate       = true

  criteria {
    metric_namespace       = "Microsoft.App/containerApps"
    metric_name            = "CpuPercentage"
    aggregation            = "Average"
    operator               = "GreaterThan"
    threshold              = 70
    skip_metric_validation = true
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}

locals {
  chart_visualization = {
    axisVisualization = {
      x = {
        axisType  = 2
        isVisible = true
      }
      y = {
        axisType  = 1
        isVisible = true
      }
    }
    chartType = 2
    legendVisualization = {
      hideHoverCard  = false
      hideLabelNames = true
      isVisible      = true
      position       = 2
    }
  }

  chart_timespan = {
    grain = 1
    relative = {
      duration = 3600000
    }
    showUTCTime = false
  }

  metric_charts = {
    "0" = {
      x     = 0
      y     = 0
      title = "Replica Count (Avg & Max)"
      metrics = [
        {
          aggregationType = 3
          metricVisualization = {
            displayName = "Replica Count (Max)"
          }
          name      = "Replicas"
          namespace = "microsoft.app/containerapps"
          resourceMetadata = {
            id = azurerm_container_app.api.id
          }
        },
        {
          aggregationType = 4
          metricVisualization = {
            displayName = "Replica Count (Avg)"
          }
          name      = "Replicas"
          namespace = "microsoft.app/containerapps"
          resourceMetadata = {
            id = azurerm_container_app.api.id
          }
        }
      ]
    }
    "1" = {
      x     = 6
      y     = 0
      title = "CPU Utilization (%)"
      metrics = [
        {
          aggregationType = 4
          metricVisualization = {
            displayName = "CPU Avg (%)"
          }
          name      = "CpuPercentage"
          namespace = "microsoft.app/containerapps"
          resourceMetadata = {
            id = azurerm_container_app.api.id
          }
        },
        {
          aggregationType = 3
          metricVisualization = {
            displayName = "CPU Max (%)"
          }
          name      = "CpuPercentage"
          namespace = "microsoft.app/containerapps"
          resourceMetadata = {
            id = azurerm_container_app.api.id
          }
        }
      ]
    }
    "2" = {
      x     = 0
      y     = 4
      title = "Requests per Minute"
      metrics = [
        {
          aggregationType = 1
          metricVisualization = {
            displayName = "Requests / min"
          }
          name      = "Requests"
          namespace = "microsoft.app/containerapps"
          resourceMetadata = {
            id = azurerm_container_app.api.id
          }
        }
      ]
    }
  }

  log_charts = {
    "3" = {
      x        = 6
      y        = 4
      part_id  = "9bf2aa5b-1cf5-417f-9d81-7dbe9f1ebb1b"
      title    = "Latency p95 (ms)"
      query    = "AzureDiagnostics\n| where Category == \"ApplicationGatewayAccessLog\" and TimeGenerated >= ago(1h)\n| summarize p95_ms = percentile(timeTaken_d * 1000, 95) by bin(TimeGenerated, 1m)\n| render timechart\n"
      y_column = "p95_ms"
    }
    "4" = {
      x        = 0
      y        = 8
      part_id  = "9bf2aa5b-1cf5-417f-9d81-7dbe9f1ebb2c"
      title    = "5xx Responses"
      query    = "AzureDiagnostics\n| where Category == \"ApplicationGatewayAccessLog\" and TimeGenerated >= ago(1h)\n| summarize count_5xx = countif(httpStatus_d >= 500) by bin(TimeGenerated, 1m)\n| render timechart\n"
      y_column = "count_5xx"
    }
  }
}

resource "azurerm_portal_dashboard" "lab" {
  name                = "lab-monitoring-dashboard"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location

  dashboard_properties = jsonencode({
    lenses = {
      "0" = {
        order = 0
        parts = merge(
          {
            for k, c in local.metric_charts : k => {
              position = {
                x       = c.x
                y       = c.y
                colSpan = 6
                rowSpan = 4
              }
              metadata = {
                type = "Extension/HubsExtension/PartType/MonitorChartPart"
                inputs = [
                  {
                    isOptional = true
                    name       = "options"
                    value = {
                      chart = {
                        metrics       = c.metrics
                        timespan      = local.chart_timespan
                        title         = c.title
                        titleKind     = 1
                        visualization = local.chart_visualization
                      }
                    }
                  },
                  {
                    isOptional = true
                    name       = "sharedTimeRange"
                  }
                ]
              }
            }
          },
          {
            for k, c in local.log_charts : k => {
              position = {
                x       = c.x
                y       = c.y
                colSpan = 6
                rowSpan = 4
              }
              metadata = {
                type = "Extension/Microsoft_OperationsManagementSuite_Workspace/PartType/LogsDashboardPart"
                inputs = [
                  {
                    isOptional = true
                    name       = "resourceTypeMode"
                  },
                  {
                    isOptional = true
                    name       = "ComponentId"
                  },
                  {
                    isOptional = true
                    name       = "Scope"
                    value = {
                      resourceIds = [azurerm_log_analytics_workspace.logs.id]
                    }
                  },
                  {
                    isOptional = true
                    name       = "PartId"
                    value      = c.part_id
                  },
                  {
                    isOptional = true
                    name       = "Version"
                    value      = "2.0"
                  },
                  {
                    isOptional = true
                    name       = "TimeRange"
                    value      = "PT1H"
                  },
                  {
                    isOptional = true
                    name       = "DashboardId"
                  },
                  {
                    isOptional = true
                    name       = "DraftRequestParameters"
                  },
                  {
                    isOptional = true
                    name       = "Query"
                    value      = c.query
                  },
                  {
                    isOptional = true
                    name       = "ControlType"
                    value      = "FrameControlChart"
                  },
                  {
                    isOptional = true
                    name       = "SpecificChart"
                    value      = "Line"
                  },
                  {
                    isOptional = true
                    name       = "PartTitle"
                    value      = c.title
                  },
                  {
                    isOptional = true
                    name       = "PartSubTitle"
                    value      = azurerm_log_analytics_workspace.logs.name
                  },
                  {
                    isOptional = true
                    name       = "Dimensions"
                    value = {
                      aggregation = "Sum"
                      splitBy     = []
                      xAxis = {
                        name = "TimeGenerated"
                        type = "datetime"
                      }
                      yAxis = [
                        {
                          name = c.y_column
                          type = "real"
                        }
                      ]
                    }
                  },
                  {
                    isOptional = true
                    name       = "LegendOptions"
                    value = {
                      isEnabled = true
                      position  = "Bottom"
                    }
                  },
                  {
                    isOptional = true
                    name       = "IsQueryContainTimeRange"
                    value      = true
                  }
                ]
              }
            }
          }
        )
      }
    }
    metadata = {
      model = {}
    }
  })
}
