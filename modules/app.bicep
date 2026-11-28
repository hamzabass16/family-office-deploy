// The app itself: one small Container Apps replica, its identity, and what it may touch.

param location string
param suffix string
param appImage string
param intakeMailbox string
param appsSubnetId string
param modelSubnetId string
param modelPrivateIp string
param storageAccountName string
param fileShareName string
param documentsContainerName string
param modelStartHour int
param modelMaxHours int
param timeZone string

var modelVmName = 'vm-model'
// The bake-off winner (eval/extraction, 27 Nov 2026), 8-bit weights, served by Ollama.
// Keep in step with MODEL_TAG in server/azure/model-server.js.
var modelTag = 'qwen3.8:27b-q8_0'

// Built-in role ids (the same in every tenant)
var roles = {
  virtualMachineContributor: '9980e02c-c2be-4d73-94e8-173b1dc7cf3c'
  storageBlobDataContributor: 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
}

resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageAccountName
}

// The app's own identity. It reads documents, files the GPU quota request and creates
// the model server. No passwords or keys for it exist anywhere.
resource identity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-family-office-app'
  location: location
}

resource logs 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-family-office-${suffix}'
  location: location
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

resource environment 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: 'cae-family-office'
  location: location
  properties: {
    vnetConfiguration: {
      infrastructureSubnetId: appsSubnetId
      internal: false
    }
    workloadProfiles: [
      {
        name: 'Consumption'
        workloadProfileType: 'Consumption'
      }
    ]
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logs.properties.customerId
        sharedKey: logs.listKeys().primarySharedKey
      }
    }
  }
}

resource appData 'Microsoft.App/managedEnvironments/storages@2024-03-01' = {
  parent: environment
  name: 'appdata'
  properties: {
    azureFile: {
      accountName: storageAccount.name
      accountKey: storageAccount.listKeys().keys[0].value
      shareName: fileShareName
      accessMode: 'ReadWrite'
    }
  }
}

resource app 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'family-office-app'
  location: location
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${identity.id}': {}
    }
  }
  properties: {
    environmentId: environment.id
    workloadProfileName: 'Consumption'
    configuration: {
      ingress: {
        external: true
        targetPort: 4310
        transport: 'auto'
        allowInsecure: false
      }
    }
    template: {
      containers: [
        {
          name: 'app'
          image: appImage
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            { name: 'HOST', value: '0.0.0.0' }
            { name: 'PORT', value: '4310' }
            { name: 'DB_FILE', value: '/data/family-office.db' }
            // A real office starts empty, with no demo data and no demo reset
            { name: 'DEMO_DATA', value: 'off' }
            // What the setup worker needs to find and create its resources
            { name: 'AZURE_CLIENT_ID', value: identity.properties.clientId }
            { name: 'AZURE_PRINCIPAL_ID', value: identity.properties.principalId }
            { name: 'AZURE_SUBSCRIPTION_ID', value: subscription().subscriptionId }
            { name: 'AZURE_RESOURCE_GROUP', value: resourceGroup().name }
            { name: 'AZURE_LOCATION', value: location }
            { name: 'MODEL_VM_NAME', value: modelVmName }
            { name: 'MODEL_SUBNET_ID', value: modelSubnetId }
            { name: 'MODEL_PRIVATE_IP', value: modelPrivateIp }
            { name: 'MODEL_START_HOUR', value: string(modelStartHour) }
            { name: 'MODEL_MAX_HOURS', value: string(modelMaxHours) }
            { name: 'MODEL_TIME_ZONE', value: timeZone }
            // Read by the extraction pipeline: the model server's OpenAI-compatible endpoint (Ollama)
            { name: 'EXTRACTION_BASE_URL', value: 'http://${modelPrivateIp}:11434/v1' }
            { name: 'EXTRACTION_MODEL', value: modelTag }
            // Email intake reads this one mailbox; empty turns it off
            { name: 'INTAKE_MAILBOX', value: intakeMailbox }
            { name: 'DOCUMENTS_URL', value: '${storageAccount.properties.primaryEndpoints.blob}${documentsContainerName}' }
          ]
          volumeMounts: [
            {
              volumeName: 'appdata'
              mountPath: '/data'
            }
          ]
        }
      ]
      volumes: [
        {
          name: 'appdata'
          storageType: 'AzureFile'
          storageName: appData.name
          // SQLite needs this on an Azure Files share. Until the move to Postgres, one replica only.
          mountOptions: 'nobrl'
        }
      ]
      scale: {
        // Always one replica: the setup worker runs inside it, and SQLite allows one writer
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
}

// The app may create, start and stop the model server in this resource group, and nothing else
resource vmRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, identity.id, roles.virtualMachineContributor)
  properties: {
    principalId: identity.properties.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.virtualMachineContributor)
  }
}

// The app may read and write documents in this storage account
resource blobRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, identity.id, roles.storageBlobDataContributor)
  scope: storageAccount
  properties: {
    principalId: identity.properties.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.storageBlobDataContributor)
  }
}

output appName string = app.name
output appFqdn string = app.properties.configuration.ingress.fqdn
output identityClientId string = identity.properties.clientId
output identityPrincipalId string = identity.properties.principalId
output modelVmName string = modelVmName
