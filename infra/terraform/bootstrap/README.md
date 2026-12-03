# Terraform state bootstrap

**Purpose:** Create the encrypted, versioned S3 backend used to store and lock infrastructure state.

**Owns:** Definition of the remote state bucket.

**Talks to:** Amazon S3 and the production Terraform root that uses the backend.

**Tech:** Terraform 1.x and Amazon S3 (exact Terraform version TBD).

**Status:** Not started — planned for Week 1 data path smoke test.

**Requirements:** PLT-MH2-02.
