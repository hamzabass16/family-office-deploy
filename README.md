# Family office app: Deploy to Azure

Puts the family office app in your own Azure subscription. Everything, including the AI model that reads statements, runs inside that subscription. No office data leaves it.

[![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fhamzabass16%2Ffamily-office-deploy%2Fmain%2Fazuredeploy.json/createUIDefinitionUri/https%3A%2F%2Fraw.githubusercontent.com%2Fhamzabass16%2Ffamily-office-deploy%2Fmain%2FcreateUiDefinition.json)

## Before you press the button

- Sign in to Azure as someone with **Owner** rights on the subscription. To check: Azure portal, Subscriptions, your subscription, Access control (IAM), View my access.
- Use a paid subscription (pay-as-you-go or an agreement). Free and trial subscriptions cannot get the GPU the model needs.

## What you are asked

1. Subscription, a new resource group (for example `family-office`), and the region. West Europe is recommended.
2. Who gets access: the Microsoft 365 email addresses of the people who may open the app. You always get access.
3. Optional: the mailbox statements arrive in. The app only reads it, and only takes mail from senders listed in the app. An Exchange admin then runs one short step, shown on the Setup screen, so the app can read this mailbox and no other.

Then press **Create** and wait about 15 minutes. The last screen shows the app's link.

## After it is deployed

Open the app and sign in with your Microsoft 365 account. Open **Setup**, linked at the foot of every page. It shows the app finishing its own setup:

- **GPU quota.** The app asks Microsoft for the GPU it needs: Spot for the nightly runs and regular for the fallback. Most requests are answered within minutes. If Microsoft wants a person to approve it, the Setup screen shows the one step to take.
- **Model server.** Built as soon as the quota is there. It downloads the model once, which usually takes under an hour.

You can use everything else in the meantime. New documents wait until the model server is ready.

## What it costs

About EUR 35 to 50 a month in West Europe (estimate), billed to the chosen subscription. The GPU server runs as a lower-priced Spot machine, only on nights when documents are waiting and only until they are read. If Azure has no Spot machine free, the documents wait one night and the next run uses a regular machine.

## What this repository holds

Only the Azure template (`main.bicep`, `modules/`), the portal form (`createUiDefinition.json`) and `azuredeploy.json`, which a workflow builds from the Bicep. The app itself is the container image `ghcr.io/hamzabass16/family-office-app`. Its source is kept in a private repository, and the template here is copied from its `infra/` folder.
