// Deploy to Azure: everything the family office app needs, in the office's own subscription.
//
// The person deploying signs in once with Owner rights and answers three questions in the
// portal: subscription, region and who gets access. This template then creates:
//   - the app (Azure Container Apps, one small replica) with Microsoft Entra sign-in
//   - private Blob storage for documents, and a file share for the app's data
//   - a private network the model server will join
//   - a daily safety stop for the model server (the app itself starts it when documents
//     are waiting and stops it when they are read)
//   - the permissions the app needs to request GPU quota and create the model server itself
//
// The GPU model server is not created here. A new subscription usually has no quota for
// A100 GPUs, and a VM without quota would fail the whole deployment. Instead the app checks
// the quota after it starts, files the request, and creates the model server once Azure
// grants it (server/azure/setup.js). The app opens and works while that is pending.
//
// No office data leaves the subscription: the model runs on a VM in this network, and the
// only outbound traffic from that VM is downloading the model software and weights.

@description('Region for everything. West Europe unless the office prefers another.')
param location string = resourceGroup().location

@description('Email addresses (Microsoft 365 sign-in names) of the people who may open the app. The person deploying always gets access.')
param accessEmails array = []

@description('Mailbox statements arrive in, for example the principal\'s business address. The app reads it, taking only mail from senders listed in the app. Leave empty to turn email intake off.')
param intakeMailbox string = ''

@description('Hour of the day, office time, when the model server starts to read the day\'s documents.')
@minValue(0)
@maxValue(23)
param modelStartHour int = 2

@description('The longest the model server may run in one day, in hours.')
@minValue(1)
@maxValue(12)
param modelMaxHours int = 3

@description('Office time zone, IANA name, used by the app.')
param timeZone string = 'Europe/Amsterdam'

@description('The same time zone, Windows name, used by the Logic App safety stop.')
param timeZoneWindows string = 'W. Europe Standard Time'

@description('Container image of the app.')
param appImage string = 'ghcr.io/hamzabass16/family-office-app:latest'

// Short suffix so names are unique per subscription and resource group, and stable on redeploy
var suffix = take(uniqueString(subscription().id, resourceGroup().id), 6)

// The deploying person, plus everyone listed. Empty entries from the form are dropped.
var cleanEmails = filter(map(accessEmails, email => trim(toLower(string(email)))), email => !empty(email))

module network 'modules/network.bicep' = {
  name: 'network'
  params: {
    location: location
  }
}

module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    location: location
    suffix: suffix
  }
}

module app 'modules/app.bicep' = {
  name: 'app'
  params: {
    location: location
    suffix: suffix
    appImage: appImage
    intakeMailbox: intakeMailbox
    appsSubnetId: network.outputs.appsSubnetId
    modelSubnetId: network.outputs.modelSubnetId
    modelPrivateIp: network.outputs.modelPrivateIp
    storageAccountName: storage.outputs.accountName
    fileShareName: storage.outputs.fileShareName
    documentsContainerName: storage.outputs.documentsContainerName
    modelStartHour: modelStartHour
    modelMaxHours: modelMaxHours
    timeZone: timeZone
  }
}

module signIn 'modules/sign-in.bicep' = {
  name: 'sign-in'
  params: {
    suffix: suffix
    appName: app.outputs.appName
    appFqdn: app.outputs.appFqdn
    accessEmails: cleanEmails
  }
}

module schedule 'modules/schedule.bicep' = {
  name: 'schedule'
  params: {
    location: location
    suffix: suffix
    vmName: app.outputs.modelVmName
    stopHour: (modelStartHour + modelMaxHours) % 24
    timeZone: timeZoneWindows
  }
}

// The app files the GPU quota request itself. That needs one narrow role on the subscription.
module quotaRole 'modules/quota-role.bicep' = {
  name: 'quota-role'
  scope: subscription()
  params: {
    principalId: app.outputs.identityPrincipalId
  }
}

output appUrl string = 'https://${app.outputs.appFqdn}'
// For the one-time Exchange Online step that limits the app to the intake mailbox
output appIdentityApplicationId string = app.outputs.identityClientId
output appIdentityObjectId string = app.outputs.identityPrincipalId
output nextStep string = 'Open the app link and sign in. The Setup screen shows the GPU quota request and the model server as they progress.'
