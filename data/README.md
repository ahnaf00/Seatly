# Business data

**Purpose:** Turn synthetic booking activity into a checked daily event-sales report.

**Owns:** Generator controls, export batches, and reporting tables.

**Talks to:** Public application APIs, the booking database, S3, and Databricks.

**Tech:** PostgreSQL 16, Amazon S3, and Databricks Free Edition.

**Status:** Week 1 smoke path.

**Requirements:** FR-GEN-01 through FR-GEN-03, PLT-MH8-01 through PLT-MH8-08.

- [generator/](generator/) Generate known synthetic bookings.
- [export/](export/) Extract changed bookings and hand off raw files.
- [databricks/](databricks/) Validate data and publish the daily report.

Add a folder for a distinct stage of the booking data pipeline.

Follow the [smoke run](export/#run-the-approved-cloud-smoke-test) to trace a booking batch from PostgreSQL to S3 and the private Unity Catalog Volume, then compare the Databricks result with source controls.
