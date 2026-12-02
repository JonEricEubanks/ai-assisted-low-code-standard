# Data-Mapping Contract

Use one contract per target system. Version it, and get it approved before any build that exports data. See `skills/solution-intake/reference/platform-decision-rules.md` (Legacy-system export and data normalization).

- Contract ID:
- Version:
- Status: Proposed
- Solution:
- Source SharePoint list/library:
- Target system and module:
- Export method: SharePoint view for manual entry | CSV/Excel file | wrapper flow to approved API
- Target owner:
- Related requirements and decisions:

## Field mapping

List fields in target entry or import order.

| # | Target field | Required in target | Raw source column | Normalized column | Format rule | Code map | Invalid or missing value handling |
|---|---|---|---|---|---|---|---|
| 1 | | | | | | | Needs review — never guess |

## Format rules

| Rule ID | Applies to | Rule | Example in | Example out |
|---|---|---|---|---|
| FR-01 | Dates | | | |
| FR-02 | Phone numbers | | | |
| FR-03 | Addresses and postal codes | | | |
| FR-04 | Names | | | |
| FR-05 | Yes/no values | | | |

## Code maps

Store code maps in a SharePoint reference list, not in flow expressions.

| Reference list | Source value | Target code | Owner |
|---|---|---|---|
| | | | |

## Status columns

| Column | Values | Set by |
|---|---|---|
| Normalization status | Not started, Normalized, Needs review | Normalization flow or staff |
| Export status | Not exported, Exported, Failed | Export step or staff |
| Exported on / by | Date, person | Export step or staff |
| Target record ID | Target system identifier | Staff or wrapper flow |

## Export output

- Format, file name pattern, and storage location:
- Selection rule: Normalized, and Export status = Not exported
- Duplicate protection:
- Failure routing and alert:

## Validation

- Test cases that prove each format rule and code map:
- Sample records reviewed by the target owner:
- Records, retention, and access impact of the export file:

## Approvals

- Target system owner:
- Accountable developer:
