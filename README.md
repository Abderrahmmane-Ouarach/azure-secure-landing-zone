# Secure Azure Landing Zone

A small Azure environment where **security rules are code**. Insecure changes are blocked in the pipeline, refused by Azure at deployment time, and, if someone removes a guardrail, detected and restored from code.

Built with Terraform, Azure Policy, Checkov, GitHub Actions (OIDC), Key Vault and Container Apps.


---

## The idea: layers of control

No single control is enough, so the project stacks four of them.

| Layer | Question it answers | Implementation | Status |
|---|---|---|---|
| **Preventive, before deployment** | Can insecure code reach Azure? | Checkov scans Terraform on every pull request | Built |
| **Preventive, at deployment** | Can an insecure resource be created, even bypassing the pipeline? | Azure Policy assignments with `Deny` | Built |
| **Identity and secrets** | Are there credentials to leak? | Managed identity, Key Vault with RBAC, GitHub-to-Azure OIDC | Built |
| **Detective** | Is a guardrail removed? | Activity Log alert sends an email | Built |
| **Corrective, automatic** | Does the platform fix itself? | Not built. Restore is manual (`terraform apply`) | Roadmap |

## Architecture

```mermaid
flowchart LR
  A["Developer pull request"] --> B["GitHub Actions<br/>Checkov scan"]
  B -->|"pass"| C["main branch"]
  C -->|"OIDC, no stored secret"| D
  subgraph D["Azure resource group rg-secure-lz"]
    P["Azure Policy (Deny)"]
    N["VNet + NSGs"]
    S["Storage account"]
    K["Key Vault (RBAC)"]
    CA["Container App<br/>user-assigned identity"]
    CA -->|"Secrets User role"| K
    P -. "guards" .-> S
  end
  D --> L["Activity Log"]
  L -->|"policy assignment deleted"| AL["Alert rule + email"]
  AL -.-> M["Manual restore:<br/>terraform apply"]
```

## Repository layout

| File | Purpose |
|---|---|
| `main.tf` | Provider, variables, resource group, the 4 Azure Policy assignments |
| `storage.tf` | Hardened storage account |
| `network.tf` | VNet, two subnets, two NSGs |
| `keyvault_app.tf` | Key Vault (RBAC), demo secret |
| `container_app.tf` | Managed identity, role assignment, Container Apps environment and app |
| `oidc.tf` | Identity for GitHub Actions with a federated credential (read-only) |
| `detection.tf` | Action group and Activity Log alert |
| `.github/workflows/security.yml` | Checkov scan on pull requests and on `main` |
| `.github/workflows/azure-oidc-check.yml` | Passwordless login to Azure with OIDC |
| `docs/screenshots/` | Evidence used in this README |

---

## 1. Preventive control before deployment: Checkov in CI

Checkov reads the Terraform files **without deploying anything** and checks them against security rules. It runs in GitHub Actions with `soft_fail: false`, so a finding fails the job.

**Hardening result:** the first scan reported **16 failed checks**. After hardening, the scan reports **0 failed checks and 9 skipped checks**, each skip justified in a comment next to the resource.

Fixed rather than skipped (examples): NSG on the app subnet, Key Vault purge protection, secret expiration date and content type, blob soft delete, SAS expiration policy.

### The pipeline blocks an insecure change

A pull request that sets `min_tls_version = "TLS1_0"` on the storage account fails the Checkov job:

![Pull request blocked by Checkov](docs/screenshots/10-pr-blocked-checkov.png)

After correcting it to `TLS1_2`, the same check passes:

![Checkov passes after the fix](docs/screenshots/11-pr-fixed-checkov-green.png)

### Skipped checks and why

Each skip is declared in the resource with `# checkov:skip=<ID>: <reason>`.

| Check | Resource | Justification |
|---|---|---|
| `CKV_AZURE_109` | Key Vault | No firewall rules in the MVP; access controlled by RBAC and an Entra ID token |
| `CKV_AZURE_189` | Key Vault | Public access kept to manage the vault from a workstation; private endpoint on the roadmap |
| `CKV2_AZURE_32` | Key Vault | Private endpoint out of MVP scope (needs private DNS and VNet integration) |
| `CKV_AZURE_59` | Storage | No private network in the MVP; anonymous blob access is already denied |
| `CKV2_AZURE_33` | Storage | Private endpoint out of MVP scope |
| `CKV2_AZURE_40` | Storage | Shared key left enabled because the Terraform provider depends on it by default; Entra ID auth on the roadmap |
| `CKV2_AZURE_1` | Storage | Microsoft-managed key is enough for demo data; customer-managed key on the roadmap |
| `CKV_AZURE_33` | Storage | No Queue service used |
| `CKV_AZURE_206` | Storage | Demo data is not critical; LRS is enough |

---

## 2. Preventive control at deployment: Azure Policy

Four built-in policies are assigned to the resource group through Terraform. If someone bypasses the pipeline and tries to create a non-compliant resource, Azure refuses it.

| Assignment | Built-in definition | Effect |
|---|---|---|
| `deny-public-blob` | Storage account public access should be disallowed | Deny |
| `deny-http-storage` | Secure transfer to storage accounts should be enabled | Deny |
| `allowed-locations` | Allowed locations (`francecentral`, `germanywestcentral`) | Deny |
| `require-env-tag` | Require a tag on resources (`environment`) | Deny |

![Policy assignments on the resource group](docs/screenshots/04-policy-assignments.png)

Each test below creates a non-compliant storage account with the Azure CLI. Azure returns `RequestDisallowedByPolicy` and names the policy responsible.

| Test | Result |
|---|---|
| Public blob access enabled | ![Denied: public blob](docs/screenshots/01-deny-public-blob.png) |
| Region outside the allowed list | ![Denied: wrong region](docs/screenshots/02-deny-wrong-region.png) |
| HTTP traffic allowed | ![Denied: HTTP](docs/screenshots/03-deny-http.png) |
| Missing `environment` tag | ![Denied: missing tag](docs/screenshots/05-deny-missing-tag.png) |

The compliant storage account defined in `storage.tf` is created normally. It is deployed after the policies (`depends_on`) to show it is built under the rules.

---

## 3. Network, identity and secrets

### Network

A VNet with two subnets. The data subnet only accepts HTTPS from the app subnet and denies inbound traffic from the Internet. The app subnet also denies inbound Internet traffic.

![NSG rules](docs/screenshots/06-nsg-rules.png)

### Secrets without passwords

- The Key Vault uses **Azure RBAC**, not access policies.
- The Container App runs with a **user-assigned managed identity** that has the `Key Vault Secrets User` role (read only).
- The app reads the secret through a **Key Vault reference**: the value is never written in the code or the configuration.
- Calling the vault URL without a token returns `AKV10000: Request is missing a Bearer ... token`, so an anonymous caller is refused.

![Key Vault secret referenced by the Container App](docs/screenshots/07-container-app-keyvault-secret.png)

![Key Vault role assignments](docs/screenshots/08-keyvault-iam.png)

### GitHub to Azure without a stored secret (OIDC)

GitHub Actions authenticates to Azure with a short-lived token instead of a client secret.

- A user-assigned identity `id-github-ci` has a **federated credential** that only trusts the workflow of this repository on the `main` branch.
- The identity has the `Reader` role on the resource group only (least privilege).
- The repository stores three non-secret variables (client, tenant and subscription IDs) and no secret.

![Passwordless Azure login from GitHub Actions](docs/screenshots/09-oidc-login-green.png)

---

## 4. Detection: a removed guardrail raises an alert

Preventive controls cannot stop an administrator from deleting a policy assignment. So an **Activity Log alert** watches for `Microsoft.Authorization/policyAssignments/delete` on the resource group and notifies an **action group** by email.

**Demonstration**

1. Delete a guardrail manually: `az policy assignment delete --name deny-http-storage --resource-group rg-secure-lz`
2. The alert email arrives a few minutes later.
3. `terraform plan` shows the missing assignment, and `terraform apply` restores it.

![Alert email](docs/screenshots/12-alert-email.png)

![Policy deletion in the Activity Log](docs/screenshots/13-activity-log-policy-deleted.png)

The restore is **manual**. Automating it is on the roadmap.

---

## Difficulties encountered

| Problem | Cause | Solution |
|---|---|---|
| `locationineligible` error on `westeurope` | The subscription does not accept new resources in that region | The region is now a variable, default `francecentral` |
| App Service plan refused (HTTP 401) | App Service quota was 0 on the subscription and could not be raised | Switched to Azure Container Apps (consumption). The security design is unchanged |
| Container Apps environment refused (409) | Limit of one environment per region; a test environment still existed | Deleted the test environment, then applied |
| Terraform blocked by my own policies | `deny-public-blob` requires `allowBlobPublicAccess` to be explicitly `false` | Set `allow_nested_items_to_be_public = false` explicitly |
| `CKV2_AZURE_41` kept failing | The rule requires `shared_access_key_enabled` to be written in the code, not left to its default | Read the rule definition in the Checkov package and added the attribute |
| `CKV_AZURE_3` did not flag `https_traffic_only_enabled = false` | Not investigated further; the rule passed on that value in my Checkov version | Used a TLS version change for the demo. Azure Policy still denies HTTP at deployment, which shows why two layers matter |
| `AADSTS700213` on OIDC login | The GitHub subject claim includes numeric owner and repo IDs | Copied the exact subject from the job log into the federated credential |
| Activity Log alert refused | The provider defaulted the alert location to `westeurope` | Set `location = "global"` explicitly |

---

## Limitations and roadmap

Known limitations, stated plainly:

- **No private endpoints.** The Key Vault and the storage account still answer on the public network. They refuse anonymous access, but the network path is open.
- **Shared key access is enabled** on the storage account.
- **The demo secret value is stored in the Terraform state**, and the state is local. A real project creates secrets outside Terraform and uses a protected remote backend.
- **The Container App is not integrated in the VNet**, so the NSG on the app subnet does not protect it yet.
- **The sample image does not use `DB_PASSWORD`.** The project proves the Key Vault reference works, not that an application consumes it.
- **The OIDC identity is read-only and limited to `main`.** The pipeline does not deploy infrastructure yet.
- **Key Vault purge protection is irreversible.** A deleted vault stays in a soft-deleted state for 7 days.
- **Restoring a removed guardrail is manual.** There is no automatic remediation.

Roadmap:

1. Automatic remediation: alert triggers a Function or Logic App that re-applies the guardrail.
2. Private endpoints, private DNS and VNet integration for the Container App.
3. Remote Terraform backend, then `terraform plan` on pull requests through OIDC.
4. Map controls to a benchmark such as the CIS Azure Foundations Benchmark.
5. Microsoft Defender for Cloud and Sentinel for broader detection.

---

## Run it yourself

**Prerequisites:** an Azure subscription, Azure CLI, Terraform, and (optional) Python for Checkov. Region availability and quotas differ per subscription; see the difficulties above.

```bash
git clone https://github.com/Abderrahmmane-Ouarach/azure-secure-landing-zone.git
cd azure-secure-landing-zone
az login
```

Create `terraform.tfvars` (it is git-ignored):

```hcl
subscription_id       = "<your-subscription-id>"
alert_email           = "<you@example.com>"
key_vault_secret_demo = "demo-value-not-a-real-secret"
# location defaults to francecentral
```

Deploy:

```bash
terraform init
terraform plan
terraform apply
```

Scan locally:

```bash
pip install checkov
checkov -d . --framework terraform --compact --quiet
```

Clean up (the Key Vault stays soft-deleted for 7 days because of purge protection):

```bash
terraform destroy
```

## Tech

Terraform (`azurerm` ~> 4.0, `random`), Azure Policy, Azure Key Vault, Azure Container Apps, Azure Monitor (Activity Log alerts), Microsoft Entra ID (managed identities, federated credentials), GitHub Actions, Checkov.

## Author

Abderrahmane Ouarach: Cloud and DevOps engineering student, INPT Rabat. Holds AZ-104.
