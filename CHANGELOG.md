# Changelog

Record meaningful user-facing changes under Unreleased. On an owner-approved
release, move its entries to the chosen version/date and link its exact source
and release notes. Use observed release metadata for published versions.

## Unreleased

- Correct official MIT copyright to Hoang Nguyen; preserve installed Harness
  notices and distinguish third-party licenses from the January grant.
- Reconcile current release instructions with the existing public repository,
  root and protected main; retain historical SPEC-048 records unchanged.
- Enable and verify GitHub Private Vulnerability Reporting with owner approval.
- Enforce the raw-content cutoff for stalled messages, outbound actions and
  command arguments; fence expired leases, preserve uncertain delivery and
  prevent late edits from restoring redacted content. No schema change.
- Prepare OSS-001 source-only acceptance and provenance/security evidence;
  retain the documented security limitations for source-only distribution.

## v0.1.0 — SOURCE-ONLY PRE-RELEASE

Published as a [v0.1.0 source-only pre-release](https://github.com/hzjanuary/open-companion/releases/tag/v0.1.0) (GitHub source ZIP and tar.gz only).
The tagged source is `991fdbbe00ce9bdcd5f65c01fb501890632e5fee`. No prebuilt container image,
binary or hosted service is included.

### Added

- Local-first Docker Compose self-hosting for the Telegram companion, with
  polling, optional webhook/single-VPS operation, offline doctor, authenticated
  setup and backup/upgrade guidance.
- Conversation and personality controls; explicit memory/privacy, optional
  semantic retrieval, knowledge/RAG, summaries and scheduling; bounded media,
  presence, reactions, regeneration, voice playback and explicit feedback.
- Tenant-scoped authority, provider routing/budgets and synthetic Quality
  checks for the existing operational and privacy boundaries.
- MIT license, contribution and safe-reporting guidance, source-release
  checklist and release-notes convention. Historical product contracts remain in the SPEC records; private execution
  receipts are excluded from the public snapshot.

### Changed

- Consolidate current public product identity as January, simplify the README
  around self-hosted onboarding and implemented capabilities, and correct
  localized product-owned check-in copy. Historical naming records and
  configurable assistant identities remain unchanged.
- Public support and distribution documentation distinguishes a source
  candidate from remote-CI-verified, tagged and published releases. The owner approved v0.1.0;
  publication and exact-source remote verification remain pending.
- Prepare the approved v0.1.0 source snapshot, a read-only reachable-history
  review tool and explicit independent-audit/owner publication gates. No
  publication date, tag or public release is created here.

### Security

- Preserve the upstream MIT notice for installed Repository Harness material.
  No security certification, exhaustive secret-absence guarantee or managed
  response service is claimed.
