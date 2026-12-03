# Booking export

**Purpose:** Deliver the same incremental booking batch to raw S3 storage and a private Unity Catalog Volume.

**Owns:** Export watermark, batch manifest, and raw booking files.

**Talks to:** Reads the booking database and hands the batch to the node upload timer for S3 and the Databricks Files API.

**Tech:** PostgreSQL 16, Amazon S3, and the Databricks Files API. Implementation language and version TBD.

**Status:** Not started — planned for Week 1 data path smoke test through Week 4 acceptance.

**Requirements:** DR-DATA-01, PLT-MH8-01 through PLT-MH8-03, PLT-MH7-07.
