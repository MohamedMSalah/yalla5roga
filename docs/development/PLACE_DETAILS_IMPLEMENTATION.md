# Place Details implementation

## Scope

The Flutter Place Details route now uses one physical place ID for Overview, conditional Branches, and Reviews tabs. It loads the local catalog record first, refreshes asynchronously, keeps tab state, and opens the existing outing creator with the same physical place snapshot. Gallery media uses the existing image cache and a zoomable full-screen viewer. Directions uses the exact coordinates and lets the user choose an available navigation app. Save uses the existing bookmark provider and backend. Discover can reveal the current pin or filter to a brand for branch pins.

The backend catalog detail response adds brand logo, verified-brand evidence, category and governorate labels. The paginated existing catalog query supplies branches. Reviews now support public paginated reads, sort and rating/photo filters, reviewer avatars, and up to four attached R2 photos. The new `place_review_images` table and `media_assets_purpose.review` enum value are required before the updated review endpoints can run on a database.

## Data rules and limits

The screen hides absent seating, service and contact information. It does not infer verification, images or rating distributions. Brand-filtered catalog pages expose each branch's effective local-day opening intervals, including dated exceptions, when recorded. The current catalog does not provide structured seating/service flags or a reliable real-time opening-status field; those cards remain hidden pending verified source data. Review helpful votes are not in the current review model, so no helpful action is shown. Review writes and photo uploads require a signed-in user and a network connection. Cached place data and images remain available offline; reviews and branches are loaded on demand.

## Release verification

Check the migration target and existing `_prisma_migrations` ledger, rehearse on a Neon branch, take a pre-migration snapshot, then run the repository's Prisma migration deployment command. Verify the new enum, image table and ledger row afterward. Flutter analysis, tests, backend type checking, and device screenshots are recorded in the final implementation report. The Android Galaxy A56 is the intended physical-device target; iOS runtime behavior requires a separate iOS device.
