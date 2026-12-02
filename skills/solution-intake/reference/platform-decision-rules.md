# Platform Decision Rules

Each rule maps an observable requirement to a component choice. Never select a component without naming the requirement that forces it.

## Rule format

> **If** [requirement signal] **then** [component] **because** [reason] **unless** [exception].

---

## MGP standard defaults

Apply these defaults without asking.

**Build environment:** always the Community Essentials tenant and its default Power Platform environment. This rule has no exceptions. SharePoint sites, lists, libraries, and flows are built there. Never ask the client for a tenant or environment, and never raise the environment as a question or blocker.

For the security baseline and records position below, raise a question only when the evidence shows the client requires something different.

**Security baseline:** Microsoft provides platform security: identity and sign-in, encryption, hosting, patching, and compliance certifications. MGP solutions add only this solution-level baseline:

- Public forms are submit-only. Applicants cannot see other submissions.
- SharePoint lists and libraries holding submissions use unique permissions, limited to the named staff group.
- No anonymous or "anyone with the link" sharing.
- Standard connectors only, unless premium licensing is approved at intake.
- Flow connections are owned by a named person with a named backup.

Independent QA verifies the baseline before release. A separate security review is required only when the solution departs from the baseline.

**Records position:** the solution never deletes, expires, or purges records, including the capture tool's transient copy. Everything stays in SharePoint, with versioning on. The client applies its own retention schedule, so the client's records owner confirms that schedule before release. It does not block architecture or build.

---

## Intake form selection

**If** the request requires a public-facing or external intake form
**then** select the form tool from this table
**because** attachment support and external authentication differ by product.

| Audience | Attachments required | Tool |
|---|---|---|
| External (public) | Yes | Survey123 |
| External (public) | No | Microsoft Forms |
| Internal | Yes or No | Microsoft Forms |

**Unless** the client already runs a web form platform that must remain the public entry point — in which case record the integration contract (webhook, email parse, or export) as a Phase-1 risk and prefer replacing it with the table above.

## Data layer

**SharePoint is always the data layer for every solution that uses Power Automate. This rule has no exceptions.**

**If** the solution includes Power Automate
**then** store the solution's data in SharePoint: lists for structured records and document libraries for files
**because** every MGP client already has SharePoint in Microsoft 365 at no added license cost, and it integrates with Power Automate through standard connectors.

Dataverse, SQL, Excel workbooks, capture-tool layers, and any other store are never the data layer for a Power Automate solution. An architecture decision record cannot override this rule.

When a requirement pushes against SharePoint limits, solve it inside SharePoint and record the design in the architecture decision record:

- **Volume:** indexed columns, filtered views under the 5,000-item list view threshold, and archive lists or libraries for closed records
- **Relationships:** separate lists joined by lookup columns or stored IDs, with integrity checks in the flow
- **Row-level access:** separate lists or libraries per audience, item-level permissions set by flow for small volumes, or audience-specific views
- **Transactions:** idempotent flows with status columns, retry, and failure routing

If a requirement still cannot be met in SharePoint, stop and return the request to intake for re-scope. Do not switch to another data store.

**If** a capture tool keeps its own copy of submissions (for example, Survey123 hosted feature layers or Microsoft Forms responses)
**then** a flow copies each submission and its files into SharePoint, and the SharePoint copy is the solution's working record
**because** staff, reporting, normalization, and export then use one governed store.

The capture tool's copy is transient intake only. Staff never work from it. Under the MGP records default, the solution does not delete it; the client's records owner decides when it is purged.

**If** Power Automate connects to Survey123
**then** use the standard **Survey123** connector, and prove during architecture that standard actions can move submission files into SharePoint. Survey123's **Create report** action, for example, can produce a PDF that a flow saves to the library.
**because** the ArcGIS Connectors for Power Automate and the HTTP action are premium, and attachment URLs on secured layers may require a token
**unless** premium licensing is approved at intake. Either way, files still land in the SharePoint library. If no standard path is proven, record the gap and the fallback (for example, staff download the files and upload them into the SharePoint item) in the architecture decision record.

**If** the solution tracks a business entity with a lifecycle and status
**then** a SharePoint list
**because** it provides versioning, permissions, views, and native Power Platform integration without additional licensing
**unless** the solution does not use Power Automate and the entity exceeds roughly 100,000 active items, requires complex relational integrity, requires row-level security at scale, or requires true transactional behavior. Only then escalate to Dataverse and record the licensing impact. A Power Automate solution stays in SharePoint and uses the in-SharePoint designs above.

**If** the solution stores photos or documents as evidence
**then** a document library with content types and metadata
**because** libraries handle large binaries, versioning, and retention natively
**unless** the media volume per record is trivial and never referenced independently — in which case list attachments are acceptable.

**If** two entities relate as parent and child
**then** separate lists with a lookup, not a single flattened list
**because** flattening destroys reporting and history
**unless** the child has no independent lifecycle.

**If** the same reference values appear across multiple lists
**then** a single reference list
**because** choice columns drift and cannot be audited.

## Legacy-system export and data normalization

**If** solution data must be entered into, imported to, or sent to a legacy or line-of-business system (for example, BS&A)
**then** normalize the data in SharePoint and export it according to a versioned field-mapping contract (`templates/data-mapping-contract.md`)
**because** captured values are inconsistent, and each target system expects its own fields, formats, codes, and entry order
**unless** the target system validates and transforms every field itself. If so, record that in the contract.

Normalization requirements:

- Keep the submitted raw values unchanged and store normalized values in separate columns. The raw values are what the submitter attested to.
- Apply each format rule from the mapping contract:
  - dates and times
  - phone numbers
  - postal codes and states
  - names and addresses
  - numbers
  - yes/no values
  - choice values mapped to target-system codes through a reference list
- Record a normalization status (`Normalized`, `Needs review`), and send `Needs review` items to staff. Never guess a missing or invalid value.
- Record an export status and date on each item, so an item is never exported or entered twice.
- Produce the export in the form the target accepts:
  - a SharePoint view ordered to match manual entry
  - a CSV or Excel file stored in the document library
  - a wrapper flow when the target has an approved API

  If the export writes directly to the target system, the external-write rule below applies.

## Application layer

**If** work is performed on a tablet or phone in the field
**then** a canvas app
**because** it gives layout control, offline-capable patterns, camera access, and simplified task-focused screens
**unless** the work is purely record review — in which case a SharePoint view may be sufficient.

**If** work is primarily desk-based record management by trained staff
**then** evaluate SharePoint list views with formatting before building an app
**because** an app that duplicates a list view adds maintenance with no benefit
**unless** validation, multi-step logic, or cross-list orchestration is required.

**If** the solution has clearly separated personas with different tasks
**then** role-aware navigation within one app
**because** multiple apps multiply deployment, versioning, and handoff cost
**unless** the personas never overlap and have fundamentally different security postures.

**If** the audience is the general public or external parties
**then** stop and escalate
**because** external access changes licensing, security, and governance posture entirely.

## Automation layer

**If** something must happen when a record changes
**then** an automated cloud flow on the item trigger
**because** it is the native event model
**unless** the action must be user-initiated with confirmation — in which case an instant flow invoked from the app.

**If** something must happen on a date or cycle
**then** a scheduled cloud flow that queries for due conditions
**because** per-item delays are fragile across long durations and are lost on flow revision
**unless** the wait is under a few days and the volume is low.

**If** a person must approve, reject, or reassign
**then** an approval pattern with explicit reassignment, timeout, and escalation handling
**because** approvals that model only the happy path fail in production within weeks.

**If** a document must be produced for signature, mailing, or filing
**then** a document-generation step producing a stored, versioned artifact
**because** regenerating on demand loses the evidentiary snapshot.

**If** the flow writes to an external system
**then** isolate the call behind a single wrapper flow with retry, idempotency, and failure routing
**because** the integration contract must be independently testable and replaceable.

## Cross-cutting rules

**If** the request names two or more departments
**then** define the permission model before building anything
**because** cross-department visibility is the requirement most often assumed and least often specified.

**If** the output supports enforcement, adjudication, finance, or personnel action
**then** treat it as records-bearing and apply the MGP records default (above), with the client confirming its retention schedule before release
**because** the retention obligation attaches to the content regardless of where it is stored.

**If** the solution replaces institutional knowledge held by individuals
**then** a documented handoff package is a deliverable, not an afterthought
**because** continuity is the stated business outcome in these requests.

**If** any required capability needs a premium connector
**then** surface the license cost at intake
**because** discovering it at release converts a technical choice into a budget escalation.

## Default shape by complexity tier

| Tier | Typical shape |
|---|---|
| S | One list, one automated flow, SharePoint views |
| M | 2-4 lists, one canvas app, 2-4 flows, one library |
| L | Multi-entity model, role-aware canvas app, scheduled + event flows, document library with content types, reporting views |
| XL | Phase it. Deliver the data model and one persona journey first. |

The default shape is a starting hypothesis, not a design. It is replaced by the architecture decision record.

## Prohibited at intake

- Naming a component without naming the requirement
- Choosing Dataverse without recording the licensing impact
- Keeping Power Automate solution data anywhere other than SharePoint, including through an architecture decision record
- Letting staff work from a capture tool's copy instead of the SharePoint record
- Exporting to a legacy system without a field-mapping contract
- Promising offline capability without confirming device management and data volume
- Assuming an existing identity group exists without verification
- Designing the screens — intake defines what, architecture defines how
