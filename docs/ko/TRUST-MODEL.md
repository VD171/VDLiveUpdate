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

> **Languages:** [English](../TRUST-MODEL.md) · [العربية](../ar/TRUST-MODEL.md) · [Čeština](../cs/TRUST-MODEL.md) · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · [فارسی](../fa/TRUST-MODEL.md) · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · [Italiano](../it/TRUST-MODEL.md) · [日本語](../ja/TRUST-MODEL.md) · 한국어 · [Nederlands](../nl/TRUST-MODEL.md) · [Polski](../pl/TRUST-MODEL.md) · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · [Українська](../uk/TRUST-MODEL.md) · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# 보안 정책 및 신뢰 모델

VDLiveUpdate (VDLU)는 라이브 모듈에 **flashless root 업데이트**를 적용한다: `/data/adb/modules/<mod>`에
기록하고 boot에서 Zygisk `.so`를 교체한다. 가져온 manifest의 모든 필드 (`path`, `sha256`, `delete[]`,
`mode`, ...)는 **적대적 입력**이다. 오염된 피드나 MITM이 그것을 전달한다. 이 페이지는 신뢰 모델이자
책임 있는 공개 정책이다. 전체 seam 계약은 [`INTERFACES.md`](INTERFACES.md)를, 엔진/프로듀서 내부는
[`ENGINE.md`](ENGINE.md)와 [`PRODUCER.md`](PRODUCER.md)를 참조하라. 위키 페이지
**Security-and-Trust-Model**은 저장소 밖의 독자를 위해 같은 모델을 담고 있다.

## 지원 버전

보안 수정은 최신 `ENGINE_VERSION`에 안착한다. 서명된 manifest는 `engine_min`으로 자신이 필요로 하는
최소 엔진을 선언하며, 기기 상의 엔진은 자신이 구현한 것보다 더 많은 것을 요구하는 manifest를 거부한다.
오래된 벤더링 엔진은 제자리에서 백패치되는 것이 아니라, 수정을 가져오기 위해 **재벤더링**할 것으로
기대된다.

| ENGINE_VERSION | 상태 |
|---|---|
| 16 (현재) | 지원됨: `curl`이 없는 기기는 busybox의 `wget`으로 내려받고, 네트워크가 없으면 그렇게 알립니다 |
| 15 | 대체됨: 백업 사본을 둘 공간이 없으면 아무것도 교체하지 않고, 롤백은 업데이트가 직접 만든 것만 제거하며, 아직 압축을 푸는 중인 `.zip`은 건드리지 않습니다 |
| 14 | 대체됨: 새 버전이 추가한 파일은 이전 `.zip`으로 되돌린 뒤 다시 설치되고, 재부팅을 기다리는 `.zip`은 존중되며 이미 라이브 상태인 `.zip`은 업데이트를 되돌릴 수 없습니다. 디스크가 가득 차거나 전원이 끊겨도 보류 중인 업데이트를 잃거나 파일이 잘린 채 남지 않습니다. `delete[]`는 디렉터리를 결코 제거하지 않으며, lite 설치는 lite로 유지됩니다(`vdlu/omit`) |
| 13 | 대체됨: 모든 `run`/`resume`은 저널의 최종 상태(이유가 담긴 `ERROR`, `DONE` 또는 `DEFERRED`)로 끝나고, 취소 요청은 해당 트랜잭션과 함께 만료되며, 동일 버전 및 다운그레이드 방지는 `current.json`이 없어도 유지됩니다 |
| 12 | 대체됨: 적용할 것이 없는 `run`이나 `boot`가 더 이상 저널을 `DIFFING` 상태로 남기지 않으며, 다른 프로세스가 막 획득하는 중인 잠금을 오래된 잠금으로 오인하지 않습니다 |
| 11 | 대체됨: 설치된 `versionCode`와 `version`이 같은 피드는 라이브 트리에 결코 다시 적용되지 않으며 (`validate_meta`가 trusted와 hardened 두 profiles 모두에서 최신 상태를 반환함), 따라서 같은 버전의 피드는 재해시하여 기기 상의 변경을 덮어쓸 수 없고, 릴리스는 불변이며 항상 versionCode를 올리므로, 같은 버전의 피드는 결코 정당한 전진 업데이트가 아니다 |
| 10 | 대체됨: `clear_stale_journal`이 이제 부팅뿐 아니라 run/resume 시작에도 실행되어, 더 높은 `versionCode`로 reflash된 모듈이 재부팅 전에 오래된 downgrade plan을 재개하지 않음 (재부팅 전 피드보다 앞선 되돌림 창을 닫음) |
| 9 | 대체됨: `check` 동사는 항상 파싱 가능한 JSON을 반환하고 (`busy`/`offline`/`check_failed`, 빈 응답은 절대 아님) manifest fetch 시간을 제한하므로, 동시 check 중에도 WebUI가 응답성을 유지함 |
| 8 | 대체됨: ABI 인식 plan 축소 (다른 ABI의 paths를 버려서 ABI별로 정리된 install이 universal-full 트리를 다시 받지 않게 함, `validate_plan` 이후의 순수한 축소, 기기 ABI를 감지할 수 없을 때 fail-safe) |
| 7 | 대체됨: 피드보다 앞선 모듈을 절대 되돌리지 않음 (라이브로 설치된 `versionCode`가 "from" 버전의 하한이 됨), 오래된 downgrade plan의 부팅 시 자가 복구 |
| 6 | 대체됨: 부팅 시 자가 복구, 오래된 `target <= 0` journal (제거된 stub이 남긴 baseline 0은 더 이상 UI나 부팅 동작을 유발하지 않음) |
| 5 | 대체됨: 엔진 측 신뢰 앵커 제외 (피드가 담고 있어도 `vdlu/` 디렉터리는 무시됨), 파일당 128 MiB / manifest 2 MiB 상한 |
| 4 | 대체됨: `key_id` allowlist, dot-segment/trailing-slash 경로 거부, 크기 상한, check 시점 락 |
| <= 3 | 미지원: 현재 엔진으로 재벤더링할 것 |

엔진 검증 또는 적용 로직의 어떤 변경이든 `ENGINE_VERSION`을 올린다.

## 취약점 신고

비공개로 신고하라. 보안 버그에 대해 공개 이슈, PR, 포럼 게시물을 **열지 말 것**. 프로젝트 연락처를
사용하라 ([`CONTRIBUTING.md`](../CONTRIBUTING.md) 참조):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- 채널: **@Priv8_VD** (https://t.me/Priv8_VD)
- E-mail: **vd.priv8@pm.me**

엔진 버전, 사용 중인 `profile`, 그리고 문제를 재현하는 manifest 또는 피드를 포함해 주기 바란다. 수정은
`CHANGELOG.md` 항목과 함께 새 `ENGINE_VERSION`으로 출시된다. 공개 시점은 신고 스레드에서 조율하라.

## 신뢰 모델

- **분리된 ed25519 서명.** 프로듀서는 PC에서 정규 manifest에 서명하고 (openssl), 기기는 내장
  `ed25519-mini`로 검증한다. **기기에 openssl 없음**. 서명되는 메시지는 `sig` 필드를 뺀 manifest의
  sha256 16진수 (키 정렬, 컴팩트, UTF-8)이므로, 서명과 검증은 기기에 JSON 라이브러리 없이도 두 런타임에서
  같은 바이트를 도출한다.
- **keyring = RAW 32바이트 공개키**, 플래시 전용. 기기 keyring은 `<key_id>.pub`를 raw 32바이트 키로
  (결코 PEM이 아니라) 출시한다. `vdlu-pack`은 keyring과 `verify/` 바이너리를 피드에서 **제외**하므로,
  manifest가 기기 상의 신뢰 앵커를 네트워크를 통해 다시 쓰는 일은 결코 있을 수 없다.
- **엔진 측 신뢰 앵커 제외 (VDLU#2).** 위의 프로듀서 측 제외와는 독립적으로, 기기 상의 엔진은 가져온 plan
  안의 모든 `vdlu/` 경로 (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config)를 **무시한다**. 피드가
  그것들을 담고 있어도 결코 가져오거나, 적용하거나, 삭제하지 않는다. 퍼블리시된 피드는 `vdlu/`를 포함한 모듈
  트리 전체를 출시하므로, 엔진은 manifest를 거부하는 대신 그 경로들을 조용히 버린다: 모듈은 여전히
  업데이트되고, 신뢰 앵커는 완전한 서명된 재플래시를 통해서만 바뀐다. 유출된 단일 서명 키가 네트워크를 통해
  verifier나 서명 키를 교체하여 root를 지속시키는 일은 더 이상 불가능하다.
- **모듈 업데이트 `key_id` allowlist (fail-closed, pubkey 선택 전).** keyring은 정당하게 둘 이상의 키를
  담을 수 있다 (예를 들어 release 키 옆의 신뢰도가 낮은 fingerprint-feed 키). `<key_id>.pub`가 선택되기도
  전에, `verify_manifest`는 그 `key_id`가 구성된 allowlist에 없는 manifest를 **두 profiles 모두**에서
  거부하며, 해결된 집합을 `VDLU_KEYID_ALLOW`를 통해 `vdlu-verify`에 미러링한다. 이는 유출된 신뢰도 낮은
  키가 전체 flashless root 업데이트에 서명할 수도 있었던 우회를 막는다. `key_id`가 설정되지 않았을 때
  기본 안전: **단일 키** keyring은 그 하나의 키로 자동 고정되고, **다중 키** keyring은 `key_id`가 고정될
  때까지 거부된다 (로테이션을 위해 쉼표로 구분).
- **fingerprint-feed 신뢰 루트는 자체 키를 가진 별개의, 고정된 경로**이며, 위의 모듈 업데이트 경로를 통해서는
  결코 도달할 수 없다.
- **베이스라인은 로컬의 신뢰된 seed다.** `baseline.json`은 플래시된 zip 안에 도착한다 (설치 신뢰 경계).
  따라서 서명도 키도 없으며 `vdlu-verify`를 거치지 **않는다**. 피드에서 **가져온** manifest만이 검증된다.
  이로써 서명 키를 CI 밖에 둔다.

## Fail-closed 보장

- **`validate_plan`은 어떤 fetch나 apply보다 먼저 실행된다.** `do_diff`에서 fail-closed로, 어떤 `path`든
  절대 경로이거나, `..` 또는 `.` 세그먼트를 포함하거나, `/`로 끝나거나, 제어 문자를 담으면, 또는 어떤
  `sha256`이든 `^[0-9a-f]{64}$`가 아니면, 또는 어떤 `mode`/`class`/`enc`든 유효하지 않으면 **전체**
  manifest를 거부한다. 어떤 적대적 필드도 셸에 도달하지 않으며, `cmd_check`는 어떤 `system()` 보간도
  담지 않는다.
- **경로 봉쇄.** 모든 쓰기와 삭제는 `contained()`를 통해 `MODULE_DIR`에 갇힌다: apply, delete, 그리고
  reboot `stage_file` 모두 같은 가드를 통과한다. 트리 안의 심볼릭 링크는 프로듀서가 건너뛴다 (트리 밖의
  내용을 결코 유출하지 않음).
- **두 profiles, 반전에 의한 fail-closed.** `trusted` (사설, SSH로 스테이징된 소스)는 best-effort 검증으로의
  **유일한** opt-in이다. **그 밖의** 어떤 값이든 (오타, 끝의 공백/CR, 또는 다른 대소문자를 포함하여)
  `hardened`로 취급되며, 거기서는 유효한 서명이 **필수**이고 실패는 중단시킨다. 모든 blob의 `sha256`은
  두 profiles 모두에서 검사된다.
- **어떤 도구 실행보다 먼저 서명 + 해시.** 가져온 정적 `curl`은 root로 실행되므로, `install-tool`은 도구가
  설치되고 실행되기 **전에** tools-manifest 서명 (ed25519-mini, **어떤** profile에서도 필수)과 curl의
  해시를 검증한다. 실행 전 서명 + 해시가 RCE를 막는다.
- **재개 가능한, 고정 안전 트랜잭션.** 진행 중인 manifest는 `target.json`에 고정된다. 크래시, 네트워크
  손실, 또는 reboot는 plan을 다시 결정하지 않고 저널에서 재개한다. 다운그레이드는 차단되고 (단조
  `version`), 서명된 `module` 필드는 반드시 `MODID`와 같아야 하며, `delete[]`는 오직 `finalize_done`에서만
  실행된다 (`PENDING_REBOOT`는 아무것도 삭제하지 않음). 전체 재해시 없이는 그 무엇도 결코 "완료"가 아니며,
  먼저 `rollback/<v>/` 백업 없이는 그 무엇도 덮어써지지 않는다.

## 하드닝 (심층 방어)

- **크기 상한.** manifest, tools-manifest, 그리고 curl 없는 `wget`/`head -c` 다운로드 경로는 모두 읽히기
  전에 한계가 지어진다 (anti-OOM / anti-flood). blob은 3회 시도 후 자신의 단계에서 실패한다. 상한은 **파일당 128 MiB** (`MAX_FILE_BYTES`)와
  **manifest에 대해 2 MiB** (`MAX_MANIFEST_BYTES`)이며, `update.sh`에서 강제되고 `vdlu-verify`에 미러링된다.
- **Check 시점 락.** `check`는 자신의 작업 디렉터리를 재구축하기 전에 mkdir-lock을 획득하므로, 동시 실행이
  그것과 경합할 수 없다.
- **스테이징 봉쇄.** `stage_file`은 라이브 apply 원시 요소들과 같은 `contained()` 가드를 가지므로,
  스테이징된 reboot-hard 경로도 `MODULE_DIR`를 벗어날 수 없다.
- **TLS는 심층 방어이지 신뢰 루트가 아니다.** 정적 curl은 Android 신뢰 저장소 (`--capath`, `ca_path`
  오버라이드)와 함께 mbedTLS를 사용한다. 무결성 보장은 ed25519 서명이며, 인증서 검사는 두 번째 레이어다.

## 참고

- [`INTERFACES.md`](INTERFACES.md): 불변의 seam 계약 (§5 config, §6 서명, §11 toolchain).
- [`ENGINE.md`](ENGINE.md): 기기 측 엔진과 그 상태 기계.
- [`PRODUCER.md`](PRODUCER.md): 패킹, 서명, 정규화, 그리고 키 로테이션.
- 위키: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _이 문서는 Claude (Anthropic)로 생성되었으며 VD171이 유지 관리합니다. 수정 및 개선을 환영합니다. [CONTRIBUTING.md](CONTRIBUTING.md)를 참조하세요._
