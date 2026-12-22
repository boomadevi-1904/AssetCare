# Continuous integration and debug artifacts

WHAT: three GitHub Actions workflows verify backend logic/SQL, Flutter logic/web,
and ARM64 Android debug compilation. They never deploy or publish a release.

WHY: reproducible verification and downloadable debug artifacts complement local
checks; CI does not replace phone/MinIO/FCM acceptance.

HOW: push main, pull requests to main and workflow_dispatch trigger the workflows.
Trusted actions are pinned to resolved commits; permissions are contents:read.
Jobs have explicit timeouts, concurrency cancellation and artifact retention.
Node is 26.6.0 and Flutter is 3.50.2, matching this repository's SDK conventions.
Android compilation uses SDK 37 (installed local plugin requirement), Java 21,
and the existing Gradle/AGP versions. No Firebase file is fabricated.

Backend CI provisions pinned PostgreSQL 17.12 in the disposable runner, generates
random CI auth secrets without displaying them, installs locked dependencies,
validates/generates/deploys Prisma, seeds, checks syntax, and runs unit/API,
rollback integration, marker-scoped concurrency and database verification. Its
static service password is explicitly an isolated CI fixture, never an actual
local/production credential. MinIO behavior uses injected storage in ordinary CI;
real archived MinIO acceptance remains a separate local check.

The audit artifact records known findings. A narrow gate accepts only current
MinIO-path package/severity/advisory exceptions; new findings fail the job. It is
not a clean production audit. Flutter CI enforces lockfile, formatting, analysis,
serial tests and a web development build. Android workflow creates only a debug
standalone APP_MODE=demo APK for com.assetcare.assetcare.demo, verifies actual
identity/version/SDK/debug certificate, embeds version/source commit in
build-info.json, and generates SHA256SUMS.txt. Packaging requires an ARM64 Flutter
engine and advertised arm64-v8a ABI; additional native plugin ABIs are accepted.
Metadata separately reports nativeAbis and flutterEngineAbis. Ten stdlib Python
packaging regressions run before the build, preserving existing Flutter checks. The APK artifact expires after 14 days; audit after
7 days. APK/AAB/build outputs are ignored by Git.

```mermaid
flowchart LR
  G[Push main or PR or manual dispatch] --> B[Backend checks with isolated PostgreSQL]
  G --> F[Flutter format, analyze, tests and web]
  G --> A[ARM64 debug APK]
  B --> R[Audit artifact and explicit exceptions]
  A --> M[Version, commit and SHA-256 metadata]
  M --> U[Actions artifact retained 14 days]
```

Check [GitHub Actions](https://github.com/boomadevi-1904/AssetCare/actions) or use
`gh run list`, `gh run view <id>` and `gh run view <id> --log-failed`. Workflows are
configuration until an actual remote run provides evidence. Do not claim CI passed
or an artifact exists merely because YAML is committed. Branch protection must
be respected; use a PR if main rejects direct pushes. No forced push.


CI creates an ephemeral debug signing certificate. Its artifact may not update
an app installed using this Mac's original debug key. Do not uninstall/clear the
installed app to bypass a signature mismatch. For a data-preserving phone update,
free sufficient local disk and build with the original local debug keystore, then
verify actual update behavior. CI signing metadata is included with the artifact.


Web output is also uploaded as an Actions artifact (7 days). Android Gradle
dependencies use the setup-java cache. Documentation-only pushes to main do not
repeat application compilation; source, dependency, workflow and configuration
changes still trigger the full checks. Pull-request checks remain enabled.

## Current CI continuation and access boundary

The user reports pre-existing commits are pushed and latest observed Backend CI
and Flutter CI passed; Android APK CI failed. Live run logs and current results
are not available to this session, so the failed remote step/root cause is not
claimed as observed. Local source inspection confirmed the strict ABI defect:
requiring the entire aapt native-code list to equal arm64-v8a rejects the accepted
APK, whose Flutter engine is ARM64 but plugin libraries include other ABIs.
That defect is fixed, ten regression tests passed, and the real accepted APK was
packaged with verified signature/metadata/checksum. No Gradle/tool version changes
were justified by available evidence; no app source or architecture changed.

Terminal access fails `Could not resolve host: api.github.com`; public web run/PR
lookups are inaccessible. The GitHub connection is installed but this session has
no callable repository or Actions tools. The osxkeychain helper must not be
invoked under the user's restriction. Current remote status, protection rules,
PRs/issues/conflicts and post-merge workflows cannot be safely acted on yet.

The user's current authorization permits normal pushes, verified PR merges into
main, resolving genuinely completed issues and deleting safely merged branches.
It supersedes earlier no-main-merge instructions for this continuation only.
Proceed only once actual remote checks and branch state can be inspected; never
force push, bypass checks, close unresolved work or delete an unmerged branch.
After publication, verify checks for the exact candidate SHA, merge verified work,
verify main's actual SHA and post-merge checks, and link its real artifact URL.
No successful remote artifact or completed merge is claimed at this checkpoint.
