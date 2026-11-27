// Lets the app request GPU quota and read quota usage on this subscription.
// "Quota Request Operator" covers quota reads and requests and nothing else on the subscription.

targetScope = 'subscription'

param principalId string

var quotaRequestOperator = '0e5f05e5-9ab9-446b-b98d-1e2157c94125'

resource quotaRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subscription().id, principalId, quotaRequestOperator)
  properties: {
    principalId: principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', quotaRequestOperator)
  }
}
