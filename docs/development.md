# Work on this repo

Set up the tools, find your way around, and change the catalog, chart, or docs. [`AGENTS.md`](../AGENTS.md) has the
rules for specs and ADRs, which apply to people too.

## Prerequisites

- [mise](https://mise.jdx.dev), which installs every other tool at the version pinned in `mise.toml`.
- Docker, for the checks that run a Kubernetes API server or cluster.

Install the tools and the Git hooks:

```bash
scripts/bootstrap
```

## Layout

- `cluster/`: the Helm chart. `values.yaml` is the catalog, and `values.schema.json` checks its shape.
- `examples/`: cluster files to copy from. They're also the test fixtures, so they stay valid.
- `scripts/`: every command, for clusters and for CI. The top of each script says what it does.
- `policies/`: Rego for cluster files, rendered manifests, and risky changes, with tests.
- `tests/`: chart tests in `tests/chart/`, bats tests, and the e2e test's files.
- `root.yass.yaml` and `docs/spec/`: the specs.
- `docs/adr/`: the decisions.

## Change something

Change the spec first, then add a failing test, then change the code.

### Add a component

1. Check that it passes the three questions in the [README](../README.md#what-its-responsible-for).
2. Add it to the `Catalog` in `root.yass.yaml`, and any rules of its own to `docs/spec/`.
3. Add its entry to `cluster/values.yaml`, with `optIn: true` unless clusters fail without it. If a cluster has to set
   some of its chart values, name them in `requiredValues`.
4. List it in the complete example of each provider it supports, and add an ExternalSecret to `examples/config/` if it
   reads a Secret.
5. Add it to the expected Applications in `tests/chart/layers_test.yaml`.

The commit hook writes `docs/catalog.md` from the spec.

### Update a component

Renovate opens these pull requests once a version is 7 days old. It merges the minor and patch updates that shouldn't
change behavior, after every check passes. The rest wait for you as `fix(deps)`, which publishes a release when you
merge.
[ADR 88](adr/0088-renovate-merges-non-breaking-chart-updates.md) lists which ones wait.

If `Chart app versions` fails, the chart carries a breaking update of its app. Read the app's release notes, and change
the title to `fix(deps)` when you merge.

### Edit the diagrams

Both README diagrams are pages of `docs/diagrams/platform-overview.drawio`. Edit that file, then export each page:

```bash
drawio --export --embed-diagram --optimize-svg --format svg --border 10 --page-index 1 --output docs/diagrams/platform-overview.drawio.svg docs/diagrams/platform-overview.drawio
drawio --export --embed-diagram --optimize-svg --format svg --border 10 --page-index 2 --output docs/diagrams/platform-app-view.drawio.svg docs/diagrams/platform-overview.drawio
```

## Verify

Run the fast checks, which are the ones that run on commit:

```bash
mise exec -- prek run --all-files
```

Run the slow ones, which need Docker. They render every example, send it to a Kubernetes API server, and compare it with
`main`:

```bash
mise exec -- prek run --all-files --hook-stage manual
```

CI runs both, and the required check `Lint/Test` passes only when all of them do. On a commit, bats runs only the tests
that your change can reach, one per CPU. Set `BATS_JOBS` to use fewer CPUs.

If `risk-check` fails on something you mean to do, add the finding and your reason to `tests/accepted-risks.yaml` in the
same pull request. Name the Application and kind in full. A `*` in the rest matches within one part. The entry stops
counting once it's on `main`.

CI doesn't run the e2e test, so run it yourself when you change telemetry, backups, or VPA. It creates a kind cluster,
and deletes it at the end:

```bash
mise exec -- scripts/verify-e2e
```

## Release

You don't release by hand. After a merge to `main`, CI tags the next version from the
[Conventional Commits](https://www.conventionalcommits.org/) since the last one, and publishes a GitHub release. A `fix`
raises the patch version, and a `feat` the minor one. Before 1.0, a breaking change raises the minor version too. Other
types wait for the next release.

## Next steps

- [Design](design.md)
- [Specs and ADR rules](../AGENTS.md)
