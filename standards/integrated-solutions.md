# Integrated Solution Standard

Use this standard whenever a solution spans more than one app, flow, list, library, page, form, custom connector, or external service.

## Required contracts

- Identify the system of record for every business entity. If the solution uses Power Automate, its data always lives in SharePoint lists and libraries. No decision record can move it elsewhere. If SharePoint cannot meet a requirement, re-scope through intake.
- When a capture tool such as Survey123 or Microsoft Forms keeps its own copy, record:
  - how each submission and its files reach SharePoint
  - the retention decision for the capture tool's copy
- Define data ownership, identifiers, schemas, inputs, outputs, and error semantics.
- Define a versioned data-mapping contract (`templates/data-mapping-contract.md`) for every export to a legacy or line-of-business system. Keep the raw values, store normalized values separately, and track export status so a record is never exported twice.
- Map app-to-flow, flow-to-SharePoint, connector, approval, document, and notification boundaries.
- Record identities, connections, permissions, environment variables, solution dependencies, and licenses.
- Define failure boundaries, replay/idempotency, recovery, rollback, monitoring, and support.

## Change-impact map

Every change must list:

- Components changed
- Upstream and downstream dependencies
- Data/schema effects
- Security and records effects
- Regression tests
- Deployment order
- Rollback order
- Owners and approvers

## Release rule

An integrated solution cannot release when a critical dependency is unknown, an integration failure has no observable signal, or a successor cannot identify the responsible owner and recovery procedure.
