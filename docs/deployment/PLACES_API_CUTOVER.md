# Places API release and retirement record

## Live retirement completed on 17 December 2026

Under explicit authorization the connected account's R2 listing was compared to the [seven original keys](../audit/PLACES_R2_INVENTORY.json). That inventory is the exact deletion receipt by key, ETag, size and SHA-256. The generation was f01da307-10c5-47f6-b21a-1ed80f4d51ab, revision 8699. Every body in the local archive matched the inventory, including gzip decompression, one header per pack, JSON records, MD5 and ZIP integrity. The archive at `backend/.places-data/national-pilot/compact/r2-revision-8699.zip` has SHA-256 `1a7b19b94c7a8634f12645b917e6e8018f9314c41b7f6053d53eb1fad48a7304`. Keep it restricted for offline audit only.

Each exact path was rechecked for matching size and ETag before deletion. Removed the current manifest, revision manifest, three regional gzip files, full gzip file and license bundle. No other versions or delta files were present. The public bucket returned zero objects afterwards. Anonymous GET returned 404 for each of the seven original URLs. A subsequent authenticated check again returned zero objects and zero catalogue keys in the private bucket. Local copies cached by previous clients may remain.

Deleted the **Yalla5roga Catalog Publisher** account token scoped solely to that bucket. Confirmed it absent and the shared backend token present. User-level token enumeration was denied by the connected OAuth scope. No other dedicated token was identified. No Worker scripts, Pages projects, KV namespaces, zones or custom bucket domains were listed. No Worker schedule or route was identified. No DNS changes.

`yalla5roga-public-catalog` remains the configured public **image** bucket for both deployment profiles. The curator image import, approved image URL resolver and readiness configuration reference it. Deleting it would break those features. Its managed endpoint, the private bucket and shared credentials remain. No live media writes were needed. Media operations retain the S3 SDK. No catalogue fallback is supported.

## Compatibility and release

The 255 GetObject and 21 HeadObject operations on 16 December UTC could include tests, probes and old clients. Version attribution is unavailable. Archive-only installations can lose cold-start discovery, refresh and recovery. Require the API-capable app, communicate the upgrade and monitor compatibility errors. Previously cached immutable content cannot be remotely erased from devices.

PostGIS remains authoritative. Release the protected compact API before distributing a compatible Flutter client. Keep null archive fields on version responses for wire compatibility. Verify history authorization, bounded reset after cursor loss, membership changes, Arabic and English search, map density flags and Smart Meetup. Follow the [staging and database gates](PLACES_COMPACT_RELEASE.md). Exclude isolated fixtures and research data from deployments. Confirm no older scheduler or image runs a retired publisher. Roll back to a compatible API and mobile version, suspend imports, expire affected caches and reconcile data from an isolated backup. Do not republish cloud objects or run a nationwide mobile bootstrap. No production database migration or application deployment occurred during retirement.
