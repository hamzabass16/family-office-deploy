// Private storage:
//   documents: a Blob container for the original PDFs (no public access)
//   appdata:   a file share mounted into the app for its data file

param location string
param suffix string

var documentsContainerName = 'documents'
var fileShareName = 'appdata'

resource account 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: 'stfamoffice${suffix}'
  location: location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
    // The file share mount in Container Apps still needs the account key
    allowSharedKeyAccess: true
    encryption: {
      services: {
        blob: { enabled: true }
        file: { enabled: true }
      }
      keySource: 'Microsoft.Storage'
    }
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  parent: account
  name: 'default'
  properties: {
    deleteRetentionPolicy: {
      enabled: true
      days: 30
    }
  }
}

resource documents 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blobService
  name: documentsContainerName
  properties: {
    publicAccess: 'None'
  }
}

resource fileService 'Microsoft.Storage/storageAccounts/fileServices@2023-05-01' = {
  parent: account
  name: 'default'
}

resource share 'Microsoft.Storage/storageAccounts/fileServices/shares@2023-05-01' = {
  parent: fileService
  name: fileShareName
  properties: {
    shareQuota: 10
  }
}

output accountName string = account.name
output documentsContainerName string = documentsContainerName
output fileShareName string = fileShareName
