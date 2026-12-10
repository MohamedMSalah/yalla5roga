---
name: yalla-verification-review
description: Debug, test, review code and security, and verify regression evidence for Yalla 5roga.
---

1. Trace the old and changed behavior through the normal entry point. Isolate the smallest reproduction using the [testing guide](../../../docs/development/TESTING.md).
2. Review contracts and access control, including denied paths and account transitions. [Security policy](../../../SECURITY.md) · [Authorization](../../../docs/AUTHENTICATION_AND_AUTHORIZATION.md)
3. Run relevant regression, format, static, contract and integration checks. Include retry, stale-state and negative cases when applicable.
4. Report actual results and open gaps. Record hosted, device and release evidence independently of host checks.
