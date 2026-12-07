---
schema_version: 1
script: test_init.sh
summary: "NAT VPS installation and update E2E test"
language: shell
platforms: ["Disposable Alpine OpenRC VM"]
entrypoint: "sh tests/test_init.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: "Alpine BusyBox and OpenRC", version: "unverified", required_for: "guest"}
  - {name: "expect", version: "unverified", required_for: "TTY automation"}
  - {name: "Python 3", version: "unverified", required_for: "local HTTP fixture"}
  - {name: "curl and jq", version: "unverified", required_for: "HTTP assertions and config"}
  - {name: "Xray-core", version: "v26.7.11 and v26.9.9 target versions", required_for: "install and update"}
privileges: "root in disposable VM only"
side_effects: ["Installs packages and Xray; creates accounts and files; starts services and local HTTP/SOCKS listeners"]
validation:
  status: e2e
  tested_versions:
    - "Alpine 3.22.6 amd64"
    - "Alpine 3.22.6 arm64"
    - "Alpine 3.23.6 amd64"
    - "Alpine 3.23.6 arm64"
  evidence:
    - "GitHub Actions Compatibility run 47733535033: all four Alpine QEMU rows passed (tested merge 5d356d3e99888e510f84e2856178a3c44573ff0f)"
---

# NAT VPS installation and update E2E test

Run only in a clean, disposable VM created by the GitHub Actions QEMU provider, as root. No arguments or silent mode. Do not provision this VM or its dependencies locally. Invokes actual interactive installer, verifies service/config/permissions, verifies the local HTTP fixture is ready, makes a real TLS-verified public HTTPS request through the SOCKS/VLESS/REALITY path and checks that the directly reachable loopback fixture is not exposed through the proxy, upgrades Xray, verifies credentials, public proxy and private-destination blocking, rejects reinstall. External TLS probes and release downloads require network. Does not test provider NAT, real public IPv6 ingress, SNI reconfiguration, self-update or fault-injection rollback; those are not verified. No secrets printed.

## Proxy test target

Xray v26.7.11 defaults to blocking private/reserved IP destinations for VLESS inbound traffic. The prior test incorrectly expected proxy access to 127.0.0.1. The public target is https://example.com/ (direct connectivity and expected content checked before the proxy test); the local HTTP fixture is retained for a negative test. No production security settings are changed. External HTTPS availability and certificate validation are dependencies. A direct-endpoint failure is reported as `SCRIPTSBOX_EXTERNAL_DEPENDENCY` and fails the test, not a skip; a proxy failure after a successful direct request is a product-path failure. A controlled endpoint inside CI is not reachable through the installed Freedom outbound while preserving private-IP blocking, and GitHub-hosted runners have no public ingress. Private-block behavior is checked between successful public probes; this does not establish the exact internal reason for every failed private request. Client diagnostics use fixed error categories only.

Source: https://github.com/XTLS/Xray-core/blob/v26.7.11/proxy/freedom/freedom.go and https://xtls.github.io/en/config/outbounds/freedom.html.
