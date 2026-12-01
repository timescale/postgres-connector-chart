# Changelog

## [0.2.0](https://github.com/timescale/postgres-connector-chart/compare/v0.1.2...v0.2.0) (2026-12-01)


### ⚠ BREAKING CHANGES

* run each connector with the live-sync CLI ([#10](https://github.com/timescale/postgres-connector-chart/issues/10))

### Features

* run each connector with the live-sync CLI ([#10](https://github.com/timescale/postgres-connector-chart/issues/10)) ([77a2676](https://github.com/timescale/postgres-connector-chart/commit/77a2676bc1e371ba130b573f5c3d8124343e77c6))

## [0.1.2](https://github.com/timescale/postgres-connector-chart/compare/v0.1.1...v0.1.2) (2026-05-14)


### Bug Fixes

* drop runAsUser/runAsGroup pin now that image ships numeric UID ([#7](https://github.com/timescale/postgres-connector-chart/issues/7)) ([f35d700](https://github.com/timescale/postgres-connector-chart/commit/f35d700fbbb3bdf2049756eb3c7bbffa178b7788))
* pin numeric UID for non-root verification; document credentials Secret ([#5](https://github.com/timescale/postgres-connector-chart/issues/5)) ([599b2b8](https://github.com/timescale/postgres-connector-chart/commit/599b2b89a582f2746d2bda8ed4abfc37405bd1ac))

## [0.1.1](https://github.com/timescale/postgres-connector-chart/compare/v0.1.0...v0.1.1) (2026-05-13)


### Features

* initial postgres-connector helm chart ([dac550b](https://github.com/timescale/postgres-connector-chart/commit/dac550b37facfc6599015267d3e61a3c4939fe06))
* initial postgres-connector helm chart (CON-1915) ([53a2546](https://github.com/timescale/postgres-connector-chart/commit/53a2546a4dd2c0ebd43bd75d33476dadb3ede896))


### Bug Fixes

* address Copilot review suggestions ([d334418](https://github.com/timescale/postgres-connector-chart/commit/d334418704cb7ece2ef1d970dc4d1c059dffc60a))
* address Copilot review suggestions ([fdb2df5](https://github.com/timescale/postgres-connector-chart/commit/fdb2df5aa7baf0516d0bf82231c50ccfc982a980))
* **ci:** unblock kubeconform and kind-install jobs ([a774f41](https://github.com/timescale/postgres-connector-chart/commit/a774f41b68c3a3b081aa9ff6691de3bf37364856))
