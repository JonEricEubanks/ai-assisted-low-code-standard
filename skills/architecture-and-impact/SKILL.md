---
name: architecture-and-impact
description: Produce an approved architecture and change-impact map for a low-code solution.
---

# Architecture and Impact

## Inputs

Approved intake, requirements, current inventory, environment constraints, and organization policies.

## Procedure

1. Identify the system of record and ownership for every entity. When the solution uses Power Automate, store its data in SharePoint lists and libraries, and copy submissions from capture tools into SharePoint. There is no exception: solve volume, relationship, access, and transaction needs inside SharePoint as described in `skills/solution-intake/reference/platform-decision-rules.md` (Data layer), or return the request to intake for re-scope.
2. Map apps, flows, SharePoint assets, identities, connectors, and external systems.
3. Define schemas and integration contracts. When data feeds a legacy or line-of-business system, complete `templates/data-mapping-contract.md`. It covers raw and normalized columns, format rules, code maps, review handling, export status, and the export format.
4. Decide environments, solutions, connection references, variables, and deployment order.
5. Assess security, DLP, licensing, accessibility, records, retention, telemetry, support, and recovery.
6. Map upstream/downstream impact and required regression.
7. Record significant decisions using `templates/architecture-decision.md`.
8. Obtain required approvals before build.

## Output

Architecture diagram, component inventory, decision records, data-mapping contracts for any legacy export, impact map, risks, and regression scope.
