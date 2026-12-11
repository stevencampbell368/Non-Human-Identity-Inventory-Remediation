# Microsoft Entra ID – Non-Human Identity Inventory & Remediation

**IAM Portfolio Project | Microsoft Entra ID | PowerShell 7 | Microsoft Graph**

## Project Overview

A practical Identity and Access Management (IAM) project focused on discovering non-human identity objects in Microsoft Entra ID and reviewing their client-secret and certificate metadata.

The project uses PowerShell and the Microsoft Graph PowerShell SDK to inventory application registrations and service principals, classify credential-expiry indicators, record auditor attribution and export a timestamped CSV report.

The current implementation is **read-only**. It provides an inventory and review baseline; it does not automatically rotate or remove credentials, disable identities, or change permissions.

### Objectives

- Retrieve Microsoft Entra ID application registrations and service principals.
- Collect client-secret and certificate metadata from both object types.
- Identify credentials that are expired or approaching expiry.
- Flag objects where no client secret or certificate is detected for further review.
- Capture application-registration owner information where available.
- Record audit date and authenticated auditor attribution.
- Export the inventory and risk indicators into a structured CSV report.

## Architecture

The following diagram illustrates the inventory workflow, from Microsoft Entra ID data retrieval through to risk classification and CSV reporting.

![Non-Human Identity Inventory Architecture](Diagrams/architecture.png)

- [View the architecture diagram (PNG)](Diagrams/architecture.png)
- [Open the editable architecture source (Draw.io)](Diagrams/entra-nhi-inventory-architecture.drawio)

### Architecture workflow

1. Microsoft Entra ID stores application registrations and tenant-local service principals.
2. Microsoft Graph provides read access to the directory objects and credential metadata.
3. PowerShell retrieves application registrations, service principals and application-registration owners.
4. The script evaluates password and key credential expiry dates and assigns a review indicator.
5. The combined records are displayed in the terminal and exported to a timestamped CSV report.

**Object distinction:** An application registration and its corresponding service principal are separate Entra ID directory objects. They can represent the same underlying application and may share an AppId. The total record count is therefore a count of inventoried directory objects/records, not necessarily unique workloads.

## Technologies Used

| Technology | Purpose |
|---|---|
| Microsoft Entra ID | Identity directory and application management |
| PowerShell 7 | Inventory scripting and automation |
| Microsoft Graph API | Directory data retrieval |
| Microsoft Graph PowerShell SDK | Graph authentication and directory queries |
| Visual Studio Code | Script development |
| Microsoft Excel | CSV report review |
| GitHub | Source control, evidence and documentation |

## Lab Environment

The project was developed in a dedicated Microsoft Entra ID test tenant. An Entra ID P2 trial was used for the lab environment. The inventory script reads directory metadata and does not provision Azure compute resources.

### Test application registrations

| Test application | Configured scenario | Expected inventory result |
|---|---|---|
| `NHI-LAB-Healthy-App` | Client secret with a healthy expiry window | Low |
| `NHI-LAB-Expiring-App` | Client secret approaching expiry | Medium |
| `NHI-LAB-Expired-App` | No live client secret or certificate configured | Review |
| `NHI-LAB-Certificate-App` | Self-signed certificate uploaded to the app registration | Low |

Application owners were assigned to the lab app registrations. The script retrieves owner information for application registrations only; it does not currently query service-principal owners.

The expired-risk branch was tested separately using synthetic expiry dates. The lab did not create a live credential with an expiry date in the past. The no-credential test application is classified as `Review`, not as an expired credential.

## Project Implementation

### 1. NHI Inventory Script

**Script:** [`Scripts/NHI-Inventory-v1.2.ps1`](Scripts/NHI-Inventory-v1.2.ps1)

The script uses Microsoft Graph PowerShell to retrieve application registrations and service principals, then inspects their password and key credential metadata.

The script performs the following tasks:

- Connects to Microsoft Graph when no Graph session is already active.
- Identifies the signed-in auditor using the Graph context and retrieves the auditor display name.
- Retrieves application registrations and their client-secret and certificate metadata.
- Retrieves service principals and their client-secret and certificate metadata.
- Retrieves owners for application registrations.
- Adds a `Review` record when no client secret or certificate is detected in the inspected metadata.
- Calculates days until credential expiry and assigns a risk indicator.
- Combines application-registration and service-principal records into one report.
- Displays an inventory and risk summary in the terminal.
- Exports a timestamped CSV file to the `Reports` directory.

### 2. Microsoft Graph Permissions

The script requests the following delegated Microsoft Graph scopes:

- `Application.Read.All`
- `Directory.Read.All`

The signed-in account must be able to consent to or obtain the required permissions under the tenant's consent policy. If a Graph session is already active but lacks the required scopes, disconnect and reconnect with the required scopes before running the script.

### 3. Running the Script

Install the Microsoft Graph PowerShell SDK if it is not already available:

```powershell
Install-Module Microsoft.Graph -Scope CurrentUser
```

Connect to Microsoft Graph with the required scopes:

```powershell
Connect-MgGraph -Scopes @(
    "Application.Read.All",
    "Directory.Read.All"
)
```

Check the active Graph context:

```powershell
Get-MgContext | Select-Object TenantId, Account, Scopes
```

Run the script from the `Scripts` directory:

```powershell
./NHI-Inventory-v1.2.ps1
```

The script creates a `Reports` directory alongside the script if one does not already exist. Each run exports a file using the format `NHI_Inventory_YYYYMMDD_HHMMSS.csv`.

### 4. Credential Expiry Risk Indicators

| Risk | Rule in the script | Meaning |
|---|---|---|
| High | Credential expiry date is in the past | Expired credential metadata; investigate and follow the approved remediation process |
| Medium | Credential expires within 30 days | Review ownership and plan rotation |
| Low | Credential expires after 30 days | No near-term expiry under this rule; continue monitoring |
| Review | No client secret or certificate detected, or no expiry date available | Review the identity's authentication method and context |

These are **credential-expiry indicators**, not a complete security rating. A `Low` result does not establish that an identity is secure. Ownership, business purpose, permissions, sign-in activity, dependencies and lifecycle must be assessed separately.

A `None detected` result means the script did not find a client secret or certificate in the password/key credential properties it queried. It does not prove that the identity has no authentication method. For example, federated credentials and managed identity authentication are outside this script's current inspection scope.

## Audit Results

The latest captured v1.2 execution on **11 December 2026** reported the following results from the test tenant:

| Measure | Result |
|---|---:|
| Application registrations retrieved and assessed | 4 |
| Service principals retrieved and assessed | 97 |
| Combined inventory records | 101 |
| High | 0 |
| Medium | 1 |
| Low | 2 |
| Review | 98 |

The 98 `Review` records comprise the objects for which the script did not detect a client secret or certificate in the inspected metadata. They should be treated as review candidates, not confirmed vulnerabilities or proof of credential absence.

The three credential-bearing application-registration records in the captured run comprised one certificate and two client secrets. One secret was classified as `Medium`; the other secret and certificate were classified as `Low` under the 30-day expiry rule. The test app with no live credential was classified as `Review`.

The committed sanitised sample report is available here:

**[View the sanitised sample inventory CSV](Reports/NHI_Inventory_20261210_200017.csv)**

The sample report is timestamped **10 December 2026**. The 11 December figures above refer to the later v1.2 terminal execution evidence. Do not treat the sample CSV as the export from that later run.

### Report fields

The CSV report includes:

- **AuditDate:** Date and time the inventory was executed.
- **AuditorName / AuditorUPN:** Authenticated auditor attribution.
- **IdentityType:** `Application` or `Service Principal`.
- **Application / AppId:** Display name and application ID associated with the directory object.
- **ApplicationOwner / ApplicationOwnerUPN:** Owner details retrieved for app registrations; `N/A` for service-principal records in this version.
- **CredentialType / CredentialName / CredentialKeyId:** Credential metadata, where detected.
- **StartDate / ExpiryDate / DaysUntilExpiry:** Credential validity metadata and calculated remaining days.
- **Risk / AuditFinding:** Expiry indicator and explanation for review.

## Screenshots and Implementation Evidence

The screenshots below document the lab configuration, Graph connection, application credential scenarios and successful v1.2 execution.

### 1. Microsoft Graph Connection

Graph PowerShell context and permissions used for the inventory.

![Microsoft Graph Connection](Screenshots/NHI-Microsoft-Graph-Connection.png)

### 2. Application Registrations

The four test application registrations configured for the lab.

![Application Registrations Inventory](Screenshots/NHI-App-Registrations-Inventory.webp)

### 3. Healthy Application Overview

Example application registration overview. Directory-specific identifiers have been redacted for the public portfolio.

![Healthy Application Overview](Screenshots/NHI-Healthy-App-Overview.png)

### 4. Healthy Client Secret

Client-secret configuration used for the healthy credential scenario. The secret value is not included.

![Healthy App Client Secret](Screenshots/NHI-Healthy-App-Client-Secret.png)

### 5. Expiring Client Secret

Test credential configured to demonstrate the near-expiry classification.

![Expiring Client Secret](Screenshots/NHI-Expiring-Secret.png)

### 6. Certificate Credential

Certificate-based credential configured for the certificate scenario. Only public certificate metadata is used by the inventory.

![Certificate Credential](Screenshots/NHI-Certificate-Credential.png)

### 7. Synthetic Expired Credential Test

Synthetic date testing used to validate the expired-risk branch. This is a logic test, not evidence of a live expired credential in the tenant.

![Synthetic Expired Credential Test](Screenshots/NHI-Synthetic-Expired-Credential-Test.png)

### 8. Application Owner Assignments

Owner assignments configured for the test application registrations. Owner information is collected for app registrations in this version, not service principals.

![Application Owner Assignments](Screenshots/NHI-App-Owner-Assignments.png)

### 9. Successful v1.2 Execution

The v1.2 script retrieving both object types, combining 101 inventory records and displaying the risk summary. The published image should have auditor email and local path information redacted.

![Successful NHI Inventory Execution](Screenshots/NHI-Successful-Execution.png)

### 10. Service Principal Inventory – Part 1

First section of the service-principal inventory output.

![Service Principal Inventory Part 1](Screenshots/NHI-Service-Principal-Inventory-Part-1.png)

### 11. Service Principal Inventory – Part 2

Continuation of the service-principal inventory output, including the end of the listing and risk summary.

![Service Principal Inventory Part 2](Screenshots/NHI-Service-Principal-Inventory-Part-2.png)

### 12. CSV Export Confirmation

Terminal confirmation that the timestamped CSV report was exported successfully.

![CSV Export Confirmation](Screenshots/NHI-CSV-Export-Confirmation.png)

## Security Considerations

- The script reads credential metadata only. It does not retrieve client-secret values or certificate private keys.
- No credentials, access tokens, private keys, `.pfx` files or other secrets should be committed to GitHub.
- Sanitise tenant IDs, application IDs, object IDs, credential key IDs, auditor UPNs and real user/customer information in public evidence and reports.
- Use a dedicated test tenant and synthetic identities for testing.
- Auditor attribution records the Graph account used during execution; it is not a tamper-proof audit log.
- Do not remove credentials or disable identities without owner validation, dependency checks, approval and a controlled change process.

## Limitations and Future Improvements

The current implementation focuses on **application registrations and service principals, and their client-secret/certificate metadata**.

It does not currently cover:

- Federated identity credentials or a full assessment of every possible authentication method.
- Managed identity discovery and Azure resource association.
- User-based service accounts or external API keys stored outside Entra ID.
- Service-principal owner retrieval and ownership governance.
- Graph application permissions, delegated permission grants, Entra directory roles or Azure RBAC assignments.
- Sign-in activity, last-used timestamps, dormant identity detection or business-purpose validation.
- Automated credential rotation, deletion, identity disabling or permission remediation.
- Before-and-after validation of a remediation change.

### Potential Future Improvements

- Add service-principal owner retrieval and ownerless identity reporting.
- Extend credential discovery to federated identity credentials and document authentication-method coverage.
- Add permission-plane reviews for Graph application permissions, delegated grants, directory roles and Azure RBAC.
- Incorporate sign-in activity and last-used data where available.
- Add managed identity discovery and Azure resource mapping.
- Produce an enriched risk register covering ownership, purpose, privilege, activity and credential lifecycle.
- Implement a controlled remediation workflow with approval, before-and-after evidence and workload validation.

## Key Learning Outcomes

This project provided practical experience with:

- Distinguishing application registrations from tenant-local service principals.
- Using Microsoft Graph PowerShell to retrieve Entra ID directory objects.
- Collecting client-secret and certificate metadata across two identity object types.
- Applying expiry-based risk indicators and synthetic test cases.
- Capturing auditor attribution and generating timestamped CSV reports.
- Reviewing application-registration ownership.
- Identifying coverage limitations and separating credential-expiry findings from broader identity risk.
- Documenting safe remediation considerations without making unvalidated production changes.

**Author:** Steven Campbell  
**Focus:** Identity and Access Management | Microsoft Entra ID | Non-Human Identity Governance | PowerShell | Microsoft Graph
