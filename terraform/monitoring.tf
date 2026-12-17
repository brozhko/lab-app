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

resource "azurerm_portal_dashboard" "lab" {
  name                = "lab-monitoring-dashboard"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location

  dashboard_properties = jsonencode({
    lenses = {
      "0" = {
        order = 0
        parts = {
          "0" = {
            position = {
              x       = 0
              y       = 0
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
              inputs = [
                {
                  name       = "queryInputs"
                  isOptional = true
                },
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = {
                            id = azurerm_container_app.api.id
                          }
                          name            = "Replicas"
                          aggregationType = 3
                          namespace       = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Replica Count (Max)"
                          }
                        },
                        {
                          resourceMetadata = {
                            id = azurerm_container_app.api.id
                          }
                          name            = "Replicas"
                          aggregationType = 1
                          namespace       = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Replica Count (Avg)"
                          }
                        }
                      ]
                      title     = "Replica Count (Desired / Actual)"
                      titleKind = 1
                      visualization = {
                        chartType = 2
                      }
                      timespan = {
                        relative = {
                          duration = 3600000
                        }
                      }
                      timeGrain = 1
                    }
                  }
                }
              ]
            }
          }
          "1" = {
            position = {
              x       = 6
              y       = 0
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
              inputs = [
                {
                  name       = "queryInputs"
                  isOptional = true
                },
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = {
                            id = azurerm_container_app.api.id
                          }
                          name            = "CpuPercentage"
                          aggregationType = 1
                          namespace       = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "CPU Utilization Avg (%)"
                          }
                        },
                        {
                          resourceMetadata = {
                            id = azurerm_container_app.api.id
                          }
                          name            = "CpuPercentage"
                          aggregationType = 3
                          namespace       = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "CPU Utilization Max (%)"
                          }
                        }
                      ]
                      title     = "CPU Utilization (%)"
                      titleKind = 1
                      visualization = {
                        chartType = 2
                      }
                      timespan = {
                        relative = {
                          duration = 3600000
                        }
                      }
                      timeGrain = 1
                    }
                  }
                }
              ]
            }
          }
          "2" = {
            position = {
              x       = 0
              y       = 4
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
              inputs = [
                {
                  name       = "queryInputs"
                  isOptional = true
                },
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = {
                            id = azurerm_container_app.api.id
                          }
                          name            = "Requests"
                          aggregationType = 4
                          namespace       = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Requests / min"
                          }
                        }
                      ]
                      title     = "Requests per Minute"
                      titleKind = 1
                      visualization = {
                        chartType = 2
                      }
                      timespan = {
                        relative = {
                          duration = 3600000
                        }
                      }
                      timeGrain = 1
                    }
                  }
                }
              ]
            }
          }
          "3" = {
            position = {
              x       = 6
              y       = 4
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/Microsoft_Azure_Logs/PartType/AnalyticsPart"
              inputs = [
                {
                  name  = "Query"
                  value = "AzureDiagnostics\n| where Category == \"ApplicationGatewayAccessLog\"\n| summarize p95_ms = percentile(timeTaken_d * 1000, 95) by bin(TimeGenerated, 1m)\n| render timechart"
                },
                {
                  name = "Scope"
                  value = {
                    resourceIds = [azurerm_log_analytics_workspace.logs.id]
                  }
                },
                {
                  name  = "TimeRange"
                  value = "PT1H"
                },
                {
                  name  = "PartTitle"
                  value = "Latency p95 (ms)"
                },
                {
                  name  = "SubTitle"
                  value = "ApplicationGatewayAccessLog"
                },
                {
                  name  = "ControlType"
                  value = "FrameControlChart"
                }
              ]
            }
          }
          "4" = {
            position = {
              x       = 0
              y       = 8
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
              inputs = [
                {
                  name       = "queryInputs"
                  isOptional = true
                },
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = {
                            id = azurerm_container_app.api.id
                          }
                          name            = "Requests"
                          aggregationType = 4
                          namespace       = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "HTTP 5xx Responses"
                          }
                        }
                      ]
                      filterCollection = {
                        filters = [
                          {
                            key      = "statusCodeCategory"
                            operator = 0
                            values   = ["5xx"]
                          }
                        ]
                      }
                      title     = "5xx Responses"
                      titleKind = 1
                      visualization = {
                        chartType = 3
                      }
                      timespan = {
                        relative = {
                          duration = 3600000
                        }
                      }
                      timeGrain = 1
                    }
                  }
                }
              ]
            }
          }
        }
      }
    }
    metadata = {
      model = {
        timeRange = {
          value = {
            relative = {
              duration = 3600000
            }
          }
          type = "MsPortalFx.Composition.Configuration.ValueTypes.TimeRange"
        }
      }
    }
  })
}
