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

# VDLiveUpdate (VDLU)

**VDLU는 KernelSU / APatch / Magisk 모듈을 위한 플래시 없는 증분 자가 업데이트 엔진입니다. 설치된 모듈이 서명된 피드를 통해 자신의 파일을 직접 업데이트하며, 변경된 것만 가져오고 대부분을 재부팅 없이 적용합니다.**

일반적인 모듈 업데이트는 전체 `.zip`을 다시 배포하므로, 몇 줄만 바뀌어도 전체를 다시 다운로드하는 비용이 들고, 정적 업데이트 매니페스트는 단일 `zipUrl` 하나만 가리킬 수 있습니다(모든 기기에 동일한 flavor 하나). VDLU는 다른 길을 택합니다. 실제로 설치되어 있는 트리를 서명된 콘텐츠 주소화 피드와 비교하여 차이(delta)만 다운로드하고, 그 자리에 바로 기록합니다. arm64 full 설치는 arm64 full로 유지되고, lite 설치는 lite로 유지되며, 모듈은 절대 다시 플래시되지 않습니다.

VDLU는 모듈에 **vendor(내장)**되도록 만들어졌으며, `<module>/vdlu/`에 넣어 사용합니다. 그 자체로 하나의 모듈은 아닙니다.

## 목표

- **플래시 없는 자가 업데이트.** 설치된 모듈을 그 자리에서, 무선으로, 루트 관리자 없이, `.zip` 재플래시 없이, 설치된 flavor를 잃지 않고 업데이트합니다.
- **콘텐츠 기반 증분.** 내용이 바뀐 블롭만 전송합니다. 콘텐츠 주소화 피드(`manifest.json` + `blobs/<sha256>`)는 변경되지 않았거나 되돌려진 파일을 절대 다시 가져오지 않음을 뜻합니다.
- **안전한 경우 재부팅 없음.** 일반 파일은 라이브로 즉시 적용합니다. 스테이징 후 재부팅은 정말로 필요한 소수의 파일(`.so`, `/system` 오버레이, `sepolicy.rule`)에만 남겨 둡니다.
- **기기에서 가볍게.** 순수 POSIX `sh`로, 기기에 `jq`도 `bash`도 `openssl`도 필요 없습니다. 검증은 내장된 `ed25519-mini`에 실려 있으며, 가져오는 유일한 바이너리는 정적 `curl`로 `https` 피드에만 사용됩니다.
- **fail-closed(실패 시 차단)이면서 정직하게.** 모든 매니페스트 필드는 적대적 입력으로 취급되어 무엇이든 다운로드되기 전에 검증됩니다. 재해시로 입증되지 않는 한 어떤 것도 "완료"로 보고되지 않으며, 먼저 백업하지 않고는 어떤 것도 덮어쓰지 않습니다.

## 특이점

VDLU를 전형적인 OTA 클라이언트와 다르게 만드는 요소:

- **플래시 없는 증분 방식.** 중복 제거가 적용된 콘텐츠 주소화 diff / fetch / apply: 기기가 서명된 피드에 대한 차이를 계산하고 누락된 블롭만 가져옵니다.
- **가능한 곳에서는 재부팅 없음.** 일반 파일은 라이브로 적용되고, `.so`, `/system` 오버레이, `sepolicy.rule` 파일만 스테이징되어 단 한 번의 재부팅에서 교체됩니다. [[Reboot Handling]] 참조.
- **기기에서 POSIX `sh`.** toybox / busybox / mksh에서 실행됩니다. `jq` 없음(`gron` 스타일 `awk` 평탄화기가 JSON을 파싱), `bash` 전용 기능 없음, 무거운 런타임 없음.
- **가벼운 검증.** 내장된 `ed25519-mini`가 서명을 검증합니다. **기기에 `openssl`이 없으며**, 개인 키는 기기나 CI에 절대 닿지 않습니다.
- **fail-closed 보안.** `validate_plan()`은 잘못된 필드(절대 경로나 `..` 경로, 64자 16진수가 아닌 `sha256`, 유효하지 않은 모드 / 클래스 / 인코딩)가 하나라도 있으면 매니페스트 **전체**를 거부합니다. `trusted`와 `hardened` 두 프로필이 있으며, `hardened`는 반전(inversion)에 의해 fail-closed입니다. [[Security and Trust Model]] 참조.
- **재개 가능하고 원자적.** 저널이 모든 트랜잭션을 크래시에 안전하게 만듭니다. 쓰기는 `rename` / `mv`를 사용하고, 덮어쓰기 전에 백업을 떠 두므로 적용이 실패하면 모듈을 손상시키는 대신 롤백합니다.

## 여기서 시작하세요

| 하고 싶은 일 | 이동할 곳 |
|---|---|
| VDLU를 모듈에 단계별로 도입하기 | [[Quick Start]] |
| 전체 시스템을 한눈에 이해하기 | [[Architecture]] |
| 기기 측 엔진(`update.sh`) 배우기 | [[Engine]] |
| PC에서 피드를 빌드하고 서명하기 | [[Producer]] |
| Updates 패널 넣기 | [[WebUI]] |
| 신뢰 모델과 위협 자세 읽기 | [[Security and Trust Model]] |
| 매니페스트와 블롭 레이아웃 보기 | [[Feed Format]] |
| 무엇이 왜 재부팅되는지 알기 | [[Reboot Handling]] |
| 자주 묻는 질문하기 | [[FAQ]] |
| 기여하기 | [[Contributing]] |

## 프로젝트 링크

- **소스:** https://github.com/VD171/VDLiveUpdate
- **채널(업데이트):** @Priv8_VD https://t.me/Priv8_VD

VDLiveUpdate는 독립적인 비공식 프로젝트입니다. "Android"는 Google LLC의 상표이며, "KernelSU", "Magisk", "APatch"는 각 저작자의 상표입니다. VDLU는 전적으로 여러분의 기기와 여러분 자신의 릴리스 호스트에서 실행됩니다.
