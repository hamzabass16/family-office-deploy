// Microsoft Entra sign-in for the app, using the office's existing Microsoft 365 accounts.
//
// Creates an app registration, requires an assignment to sign in, and assigns the person
// deploying plus everyone in accessEmails. Anyone else is turned away by Entra before the
// app sees the request. No client secret is created: Container Apps signs people in with
// ID tokens only.
//
// The person deploying needs permission to register applications in Entra. That is the
// default for Microsoft 365 tenants; if it is switched off, a Global Administrator deploys.

extension microsoftGraphV1

param suffix string
param appName string
param appFqdn string
param accessEmails array

// "Default access": the role every assigned user gets when an app defines no roles of its own
var defaultAccessRoleId = '00000000-0000-0000-0000-000000000000'

resource registration 'Microsoft.Graph/applications@v1.0' = {
  uniqueName: 'family-office-app-${suffix}'
  displayName: 'Family office app'
  signInAudience: 'AzureADMyOrg'
  web: {
    redirectUris: [
      'https://${appFqdn}/.auth/login/aad/callback'
    ]
    implicitGrantSettings: {
      enableIdTokenIssuance: true
    }
  }
}

resource servicePrincipal 'Microsoft.Graph/servicePrincipals@v1.0' = {
  appId: registration.appId
  appRoleAssignmentRequired: true
}

resource deployerAccess 'Microsoft.Graph/appRoleAssignedTo@v1.0' = {
  appRoleId: defaultAccessRoleId
  principalId: deployer().objectId
  resourceId: servicePrincipal.id
}

resource people 'Microsoft.Graph/users@v1.0' existing = [for email in accessEmails: {
  userPrincipalName: email
}]

resource peopleAccess 'Microsoft.Graph/appRoleAssignedTo@v1.0' = [for (email, i) in accessEmails: {
  appRoleId: defaultAccessRoleId
  principalId: people[i].id
  resourceId: servicePrincipal.id
}]

resource containerApp 'Microsoft.App/containerApps@2024-03-01' existing = {
  name: appName
}

resource auth 'Microsoft.App/containerApps/authConfigs@2024-03-01' = {
  parent: containerApp
  name: 'current'
  properties: {
    platform: {
      enabled: true
    }
    globalValidation: {
      unauthenticatedClientAction: 'RedirectToLoginPage'
      redirectToProvider: 'azureactivedirectory'
    }
    identityProviders: {
      azureActiveDirectory: {
        enabled: true
        registration: {
          clientId: registration.appId
          openIdIssuer: '${environment().authentication.loginEndpoint}${tenant().tenantId}/v2.0'
        }
        validation: {
          allowedAudiences: [
            'api://${registration.appId}'
            registration.appId
          ]
        }
      }
    }
  }
}
