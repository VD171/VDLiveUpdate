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

# FAQ

가장 자주 나오는 질문에 대한 짧은 답변입니다. 각각은 전체 이야기가 담긴
페이지로 연결됩니다.

## "flashless"는 무슨 뜻인가요? 처음에는 여전히 플래시하나요?

네, 한 번은 플래시합니다. 모듈은 일반적인 방식으로 설치됩니다(루트 관리자에서
zip을 플래시). "Flashless"는 그 이후의 모든 업데이트를 가리킵니다: VDLU는
바뀐 파일만 가져와 그 자리에 적용하므로, 몇 줄 바뀐 것을 배포하려고 전체
zip을 다시 플래시하는 일이 절대 없습니다. [[Architecture]]를 참조하세요.

## 업데이트에 재부팅이 필요한가요?

보통은 아닙니다. 대부분의 파일(여러분의 WebUI, 바이너리, 라이브러리, config, `module.prop`)은
**live** 클래스이며 재부팅 없이 원자적으로 적용됩니다. reboot 클래스 파일
(`zygisk/` 아래의 `.so`, `/system/**` 오버레이, `*.rule` sepolicy 파일)만
**스테이징**되어 다음 부팅에 교체되는데, 실행 중인 프로세스가 라이브 inode를 이미
매핑했기 때문입니다. 그런 일이 일어나면 WebUI가 지속적인 "reboot to
activate" 배너를 보여 줍니다. [[Reboot Handling]]을 참조하세요.

## 피드가 MITM되거나 오염되어도 안전한가요?

네, `hardened` 피드에서는. 모든 매니페스트 필드는 적대적 입력으로 취급됩니다.
매니페스트는 그 정규 형식에 대한 유효한 ed25519 서명을 실어야 하며,
`validate_plan()`은 **어떤 다운로드보다 먼저** fail-closed로 실행됩니다: 절대 또는 `..`
경로, 64자 16진수가 아닌 `sha256`, 또는 유효하지 않은 모드, 클래스, 인코딩이 있으면
매니페스트 전체를 거부합니다. 매니페스트는 또한 여러분의 모듈 id에 바인딩되므로,
다른 모듈을 위한 유효하게 서명된 피드가 그 자리에 제공될 수 없습니다.
모든 블롭의 sha256은 프로필과 무관하게 다운로드 후 검증됩니다.
[[Security and Trust Model]]을 참조하세요.

## 기기에 무엇이 필요한가요(의존성)?

아주 적습니다. 순수 POSIX sh(mksh / busybox / toybox)에 더해 toybox의 `sha256sum`,
`gzip`, `base64`, `date`; 내장된 `ed25519-mini` 검증기; 그리고 `https` 소스에만
한 번 가져와 Tier-2에 캐시되는 정적 `curl`.
`file://` 소스는 curl이 전혀 필요 없습니다. **`jq`에 대한 의존성은 없습니다**:
엔진은 `awk`로 작성된 gron 스타일 평탄화기로 JSON을 파싱합니다. [[Engine]]을 참조하세요.

## 기기에 openssl이 필요한가요?

아니요. `openssl`은 PC/릴리스 측(`vdlu-keygen`, `vdlu-sign`)에서만 사용됩니다.
기기에서는 서명 검증이 가벼운 내장 `ed25519-mini`
바이너리를 사용하며, 그것은 원시 32바이트 공개 키를 읽습니다. [[Producer]]와
[[Security and Trust Model]]을 참조하세요.

## 서명 키를 어떻게 회전하나요?

`vdlu-keygen`으로 새 키쌍을 생성하고, 새 원시 32바이트 공개 키를
이전 것과 나란히 기기 keyring에 추가한 다음, 새
`key_id`로 서명하기 시작합니다. 기기는 매니페스트의 `key_id`로 `<keyring>/<key_id>.pub`를
고르므로, 엔진 변경이 필요 없습니다. 현재와 이전 공개 키를 모두 배포하는 것은
회전된 키가 오래된 설치를 절대 벽돌로 만들지 않음을 뜻합니다. 회전은 keyring에 둘 이상의 키를 남기므로, 어느 키가 모듈 업데이트에 서명할 수 있는지도 고정해야 합니다: `key_id` config를 설정하세요(회전 기간 동안 쉼표로 구분). 단일 키 keyring은 자동 고정되어 config가 필요 없습니다. [[Security and Trust Model]]을 참조하세요.

## hardened와 trusted: 어느 것을 쓰나요?

어떤 공개 피드든(`https`로 제공, 예: GitHub Pages) `hardened`를 쓰세요.
그것은 서명을 필수로 만들고 다운그레이드를 차단합니다. `trusted`는 여러분이 이미 제어하는
비공개 `file://` 또는 SSH로 스테이징된 소스에만 쓰세요. 거기서는 서명이
best-effort입니다(모든 블롭 해시는 여전히 확인됨). 의심스러우면 `hardened`를 쓰세요:
그것이 fail-closed 기본값이고, `trusted`가 아닌 어떤 값이든
`hardened`로 취급됩니다. [[Security and Trust Model]]을 참조하세요.

## 블롭이 변조되거나 매니페스트가 잘못되면 어떻게 되나요?

업데이트가 중단되고 아무것도 적용되지 않습니다. 잘못된 매니페스트는 어떤 fetch보다 먼저
`validate_plan()`에 의해 통째로 거부됩니다. sha256이 매니페스트와 일치하지 않는
블롭은 거부됩니다. 같은 블롭에 세 번 실패하면 아무것도 적용하지 않고 fetch 단계를
중단합니다. 어떤 치명적 실패에서든 저널은 `ERROR`를 기록하고 모듈은
온전하게 남습니다. [[Engine]]을 참조하세요.

## 업데이트가 제 파일을 삭제하거나 기기를 벽돌로 만들 수 있나요?

위험은 설계상 억제됩니다. 덮어쓰이고 삭제되는 파일은 먼저
`rollback/<version>/`에 백업되고, `apply`는 성공적인 백업 없이 덮어쓰는 대신
중단합니다. 삭제는 트랜잭션이 `DONE`에 도달할 때만 실행되며, 재부팅이 아직
보류 중인 동안에는 절대 실행되지 않습니다. 실패한 적용은 이미 쓴 라이브 파일을
되돌립니다. 경로는 사용 전에 모듈 디렉터리 내 containment를 검증받으므로,
매니페스트가 트리 밖에 쓰거나 삭제할 수 없습니다. [[Engine]]과
[[Security and Trust Model]]을 참조하세요.

## KernelSU와 Magisk와 APatch에서 모두 작동하나요?

네. VDLU는 모듈에 vendor된 평범한 POSIX sh에 WebUI를 더한 것이므로,
KernelSU, APatch, Magisk에서 똑같이 실행됩니다. 루트 관리자의 WebUI 브리지
(`ksu.exec`)를 사용해 엔진을 구동하고 진행 상황을 폴링합니다. [[Architecture]]와
[[WebUI]]를 참조하세요.

## 기기 내 공간 차지는 얼마나 되나요?

작습니다. 엔진은 스크립트입니다. 유일한 바이너리는 ABI별 `ed25519-mini`
검증기(아주 작음)와, `https` 소스의 경우 한 번 가져와 캐시되는 정적 `curl`(~1MB)입니다.
자체 `curl`을 이미 번들하는 모듈은 그것을 재사용하고 다운로드를 전혀 추가하지
않습니다. Tier-2 블롭 캐시는 검증된 콘텐츠에 더해
마지막 3개 rollback 버전을 보관합니다. [[Engine]]과 [[Architecture]]를 참조하세요.
