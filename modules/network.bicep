// A private network with two subnets:
//   apps:  the Container Apps environment (the app itself)
//   model: the GPU model server, reachable only from the apps subnet on the model port

param location string

var addressSpace = '10.40.0.0/16'
var appsPrefix = '10.40.0.0/23'
var modelPrefix = '10.40.2.0/28'
// Azure keeps the first four addresses of a subnet, so .4 is the first usable one
var modelPrivateIp = '10.40.2.4'
var modelPort = 11434

resource modelNsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-model'
  location: location
  properties: {
    securityRules: [
      {
        name: 'allow-app-to-model'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: appsPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: modelPrefix
          destinationPortRange: string(modelPort)
        }
      }
      {
        name: 'deny-everything-else-in'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
      {
        // Outbound only for downloading the model software and weights over HTTPS
        name: 'allow-https-out'
        properties: {
          priority: 100
          direction: 'Outbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: modelPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: 'Internet'
          destinationPortRange: '443'
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-family-office'
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [addressSpace]
    }
    subnets: [
      {
        name: 'apps'
        properties: {
          addressPrefix: appsPrefix
          delegations: [
            {
              name: 'container-apps'
              properties: {
                serviceName: 'Microsoft.App/environments'
              }
            }
          ]
        }
      }
      {
        name: 'model'
        properties: {
          addressPrefix: modelPrefix
          networkSecurityGroup: {
            id: modelNsg.id
          }
          // The model server has no public address. This keeps Azure's default outbound
          // route so it can download Ollama and the model weights without a NAT gateway.
          defaultOutboundAccess: true
        }
      }
    ]
  }
}

output appsSubnetId string = vnet.properties.subnets[0].id
output modelSubnetId string = vnet.properties.subnets[1].id
output modelPrivateIp string = modelPrivateIp
output modelPort int = modelPort
