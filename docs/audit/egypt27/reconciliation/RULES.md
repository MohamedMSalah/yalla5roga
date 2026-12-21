# Disposition rules

The [SQL collection](../../../../backend/scripts/egypt27/audit/) preserves source gate and final known link separately. Use 01-intake for selection, 02-ledger for the ordered CASE and 02b-lineage for corrected directory and pilot keys. For example, an observation with a published source link is counted once even if a later feed put it on hold. Geographic flags can overlap. Reports include real source keys, not user references.

| Primary families | Logic and disposition |
|---|---|
| repeat_release, multiple_claim, duplicate | Identical retained provider keys or explicit duplicate decision. Legitimate overlap, not necessarily duplicate physical branches. |
| created, linked, early_origin_unproven | A recorded creation wins over other links. Historical ownership that cannot be reconstructed remains uncertain. |
| suppressed | ID exists outside public discovery. See the suppression ledger and the active policy view. Investigate conflicts before lifting. |
| prohibited, permanently_closed, temporarily_closed | Prohibited gate or explicit lifecycle claim. No reopening inferred. Temporary closure requires fresh status. |
| infrastructure, residential, office, ineligible_type, non_outing, out_of_scope | Road evidence, housing tag, administrative activity, unsupported business or outside cohort. A separate supported venue is still eligible for review. |
| access, status_check, mixed_activity, conflicting_type | Check physical visitor access, operations or contradictory activity. Different from absent metadata. |
| missing_name, unknown_type, secondary_screen | Blank/invalid name, absent mapping or subsequent hold after initial pass. See mapping-review.csv for specific discrepancies. |
| low_confidence, address_gate, contact_gate | Reconstructed weak screen. [City classifier](../../../../backend/scripts/egypt27/cities/classify.sql) uses .77, or .90 plus host without phone, EG country, trimmed length at least 10 and maximum 350 characters. [All simultaneous weak conditions](weak-evidence.csv) supersede any inference from one label. These factors route review. Missing optional fields alone are not proof of ineligibility. |
| identity_collision, identity_evidence, branch_conflict | [Resolution](../../../../backend/scripts/egypt27/cities/resolve.sql) compares candidate labels and phonetics, same-brand peers within 125 m or matching addresses, 20 m co-location and 240 m search. [Publication](../../../../backend/scripts/egypt27/cities/publish.sql) extends some searches to .011 degrees. These are holds, not merge proofs. Detail names retain the specific missing check. |
| missing_coordinates, invalid_coordinates, unknown_governorate, multiple_areas, unknown_area, edge, boundary_conflict | Geometry validity, coordinate range, verified area cover count, parent and border checks. The new institution screen excludes points within .0002 degrees of a boundary and requires an independent governorate layer. Do not substitute address text. |

No separate source-backed count exists for unrecorded constraint exceptions, import crashes, lost pre-ingestion rows or rejected descriptions. The raw tables cannot recover exceptions that occurred before persistence. Missing description was not an eligibility gate. Exact historical causes remain unknown where only a coarse source status was recorded. Additional fields in private raw-observation-audit.csv distinguish omissions from disagreements. A category disagreement or suspected duplicate alone does not authorize publication. Inspect the actual underlying observation and primary evidence.
