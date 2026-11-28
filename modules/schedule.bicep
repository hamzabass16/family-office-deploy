// Daily safety stop for the model server.
//
// The app starts the model server when documents are waiting and stops it when they are
// read (server/azure/setup.js). If the app were down at that moment, a GPU server would keep
// running at EUR 0.87 an hour as Spot, or EUR 4.29 on a regular fallback night. This Logic App (consumption plan, one action a day,
// cents a month) deallocates it every day at the end of the run window, whatever happened.
// Until the app has created the model server, the stop step fails harmlessly.

param location string
param suffix string
param vmName string
param stopHour int
param timeZone string

var virtualMachineContributor = '9980e02c-c2be-4d73-94e8-173b1dc7cf3c'
var vmUrl = '${environment().resourceManager}subscriptions/${subscription().subscriptionId}/resourceGroups/${resourceGroup().name}/providers/Microsoft.Compute/virtualMachines/${vmName}'

resource workflow 'Microsoft.Logic/workflows@2019-05-01' = {
  name: 'logic-model-stop-${suffix}'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    state: 'Enabled'
    definition: {
      '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
      contentVersion: '1.0.0.0'
      triggers: {
        Every_day: {
          type: 'Recurrence'
          recurrence: {
            frequency: 'Day'
            interval: 1
            timeZone: timeZone
            schedule: {
              hours: [stopHour]
              minutes: [0]
            }
          }
        }
      }
      actions: {
        Stop_model_server: {
          type: 'Http'
          inputs: {
            method: 'POST'
            uri: '${vmUrl}/deallocate?api-version=2024-07-01'
            authentication: {
              type: 'ManagedServiceIdentity'
              audience: environment().resourceManager
            }
          }
          runAfter: {}
        }
      }
    }
  }
}

resource stopRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, workflow.id, virtualMachineContributor)
  properties: {
    principalId: workflow.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', virtualMachineContributor)
  }
}
