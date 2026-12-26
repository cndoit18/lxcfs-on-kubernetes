# lxcfs-on-kubernetes

[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)
[![CodeQL](https://github.com/cndoit18/lxcfs-on-kubernetes/actions/workflows/codeql-analysis.yml/badge.svg)](https://github.com/cndoit18/lxcfs-on-kubernetes/actions/workflows/codeql-analysis.yml)
[![FOSSA Status](https://app.fossa.com/api/projects/git%2Bgithub.com%2Fcndoit18%2Flxcfs-on-kubernetes.svg?type=shield)](https://app.fossa.com/projects/git%2Bgithub.com%2Fcndoit18%2Flxcfs-on-kubernetes?ref=badge_shield)


This project will automatically deploy [LXCFS](https://github.com/lxc/lxcfs) while mounted to the container

## Introduction

[LXCFS](https://github.com/lxc/lxcfs) is a small FUSE filesystem written with the intention of making Linux
containers feel more like a virtual machine. It started as a side-project of
`LXC` but is useable by any runtime.

[LXCFS](https://github.com/lxc/lxcfs) will take care that the information provided by crucial files in `procfs`
such as:

```
/proc/cpuinfo
/proc/diskstats
/proc/meminfo
/proc/stat
/proc/swaps

/proc/uptime
/proc/slabinfo
/sys/devices/system/cpu
/sys/devices/system/cpu/online
```

are container aware such that the values displayed (e.g. in `/proc/uptime`)
really reflect how long the container is running and not how long the host is
running.

## Prerequisites

1. `Kubernetes` cluster (v1.19+) is running. For local development purpose, check [Kind installation](https://kind.sigs.k8s.io/docs/user/quick-start/#installation).
2. Nodes may use either cgroup layout (`stat -f -c %T /sys/fs/cgroup`: `tmpfs` = v1/hybrid, `cgroup2fs` = v2). The default agent image builds lxcfs 5.0.x (LTS), which supports all three layouts. lxcfs >= 6.0 only supports the cgroup v2 unified hierarchy and fails at startup on v1/hybrid nodes with `cgroup_init: Failed to initialize cgroup driver` (followed by a daemon crash on the first `/proc` read). To run lxcfs 7.x on cgroup-v2-only clusters, point `image.agent` at the `-cgroupv2` image variant (e.g. `--set image.agent=ghcr.io/cndoit18/lxcfs-agent:v0.2.10-cgroupv2`); build your own with `make docker-build LXCFS=7.0.0` or `docker build -f Dockerfile.agent --build-arg LXCFS=7.0.0 .`. There is no runtime flag for this: the lxcfs version is baked into the image.

Injection is scoped by label selectors: set `lxcfs.namespaceMatchLabels` (namespaceSelector) and/or `lxcfs.podMatchLabels` (objectSelector) when installing the chart. Both are empty by default, and at least one of them must be set — otherwise the chart refuses to render. A pod must satisfy every selector that is set. For example, to inject only pods in labeled namespaces, install the chart with `--set lxcfs.namespaceMatchLabels.mount-lxcfs=enabled` and label the namespace:

```
kubectl label namespace default mount-lxcfs=enabled
```

To inject only pods that carry a label, install the chart with `--set lxcfs.podMatchLabels.mount-lxcfs=enabled` and add `mount-lxcfs=enabled` to the Pod template labels.

See [values](charts/lxcfs-on-kubernetes/README.md#values) for details.

## Release

Releases are produced exclusively by the [`Release`](.github/workflows/release.yaml)
workflow. It builds the Helm chart package, pushes the `lxcfs-manager` / `lxcfs-agent`
images, creates the GitHub release with the chart `.tgz` attached, and updates the
Helm repository index (`gh-pages`).

Two equivalent ways to release:

1. **Recommended:** run the `Release` workflow (Actions → Release → Run workflow) with
   a `v`-prefixed semver version, e.g. `v0.2.9`.
2. Push an annotated tag (`git tag --annotate v0.2.9 && git push origin v0.2.9`). The
   same workflow triggers on `v*` tag pushes.

Never create a GitHub release by hand: doing so skips attaching the chart asset and
updating the Helm repository index (this broke the `v0.2.8` release). If a release
is incomplete, re-run the `Release` workflow for the same version — existing release
assets are replaced. Note that re-running also re-publishes the images, so
re-releasing an older version re-points the `latest` image tags back to it.

## License
[![FOSSA Status](https://app.fossa.com/api/projects/git%2Bgithub.com%2Fcndoit18%2Flxcfs-on-kubernetes.svg?type=large)](https://app.fossa.com/projects/git%2Bgithub.com%2Fcndoit18%2Flxcfs-on-kubernetes?ref=badge_large)
