<!--
  ======================================================================
   VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
   A self-update engine for KernelSU/APatch/Magisk modules: fetch only the
   files that changed, apply the live ones with no reboot, verified by ed25519.

   Copyright (C) 2026  VD171
   SPDX-License-Identifier: Apache-2.0

   Licensed under the Apache License, Version 2.0; you may obtain a copy at
   http://www.apache.org/licenses/LICENSE-2.0

   Site           : https://vd171.ru
   Site           : https://vd.priv8.ru
   Site           : https://vd171.github.io/VD-Modules/
   Source         : https://github.com/VD171/VDLiveUpdate
   GitHub         : @VD171 https://github.com/VD171
   XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
   Telegram       : @VD_Priv8 https://t.me/VD_Priv8
   Channel        : @Priv8_VD https://t.me/Priv8_VD
   Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
   E-mail         : vd.priv8@pm.me
  ======================================================================
-->

# Third-Party Notices

VDLiveUpdate's own code is licensed under Apache-2.0 (see [LICENSE](LICENSE)). It builds on and bundles
the following third-party components, each under its own license.

## TweetNaCl (public domain)

The `verify/ed25519-mini` verifier is built from TweetNaCl (`tweetnacl.c` / `tweetnacl.h`) by
Daniel J. Bernstein, Bernard van Gassel, Wesley Janssen, et al., which its authors placed in the
public domain. See https://tweetnacl.cr.yp.to/. Only the thin `main.c` wrapper around it is
VDLiveUpdate's own code (Apache-2.0).

## curl 8.11.1 (curl license)

The static `tools/curl/<abi>/curl` TLS fetch helper is an unmodified build of curl 8.11.1
(https://curl.se/), used under the curl license (an MIT/X-derivative). See
https://curl.se/docs/copyright.html.

## Mbed TLS 3.6.7 (Apache-2.0)

The bundled curl is statically linked against Mbed TLS 3.6.7
(https://github.com/Mbed-TLS/mbedtls), used under the Apache License 2.0.

## `.github/scripts/gen-doc-nav.py` (AGPL-3.0-or-later)

One repository tooling file, `.github/scripts/gen-doc-nav.py` (the shared documentation
nav + footer generator), is licensed under **AGPL-3.0-or-later**, not Apache-2.0. It is a
build-time developer utility and is not shipped to any device or vendored into a module.
The rest of VDLiveUpdate's own code remains Apache-2.0. This entry discloses the split so
the licensing is transparent.

---

Build provenance (sources, versions, SHA-256 of the tarballs and binaries, and the toolchain) is
recorded in `tools/curl/PROVENANCE.json` and `verify/ed25519-mini/PROVENANCE.json`.
