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

# Reboot Handling

VDLU의 핵심 목적은 모듈을 다시 플래시하지 않고, 그리고 가능한 곳에서는 전혀 재부팅하지 않고 업데이트하는 것입니다. 모듈의 대부분 파일은 기기가 실행되는 동안 교체할 수 있습니다. 소수는 정말로 교체할 수 없는데, 커널이나 zygote 프로세스가 이미 그것들을 매핑했고 다음 부팅까지 변경을 알아차리지 못하기 때문입니다.

VDLU의 역할은 그 두 그룹을 자동으로 구분하고, 안전하게 할 수 있는 모든 것을 **라이브로** 적용하며, 정말로 부팅에 묶인 파일만 명확히 플래그한 재부팅으로 미루는 것입니다. 이 페이지는 그 방법을 설명합니다.

그 아래의 엔진 메커니즘은 [[Engine]]을 참조하세요. 큰 그림은 [[Architecture]]를 참조하세요.

## 왜 매번 그냥 재부팅하지 않는가

재부팅은 업데이트가 누군가에게 요구할 수 있는 가장 비싼 것입니다. 그들이 하고 있던 무엇이든 중단시키고, 1분 이상 걸리며, 사람들이 업데이트를 두려워하도록 길들입니다. 좋은 증분 업데이터는 보이지 않게 느껴져야 합니다: update를 탭하면, 실행 중인 시스템 아래에서 몇 파일이 바뀌고, 이미 새 버전에 올라 있습니다.

그래서 VDLU는 통상의 가정을 뒤집습니다. 기본값은 라이브입니다. 파일은 그것이 증명 가능하게 커널 또는 zygote에 묶인 종류 중 하나일 때만 재부팅으로 미뤄지고, 그래도 그 파일만 기다립니다. 그 주변의 모든 것은 여전히 즉시 업데이트됩니다.

## 세 가지 클래스

피드의 모든 파일에는 클래스가 할당됩니다. producer가 매니페스트에서 명시적으로 설정할 수 있지만, 실제로는 클래스가 경로에서 도출되며, 엔진은 파일을 `reboot` 쪽으로만 올릴 뿐 절대 `live` 쪽으로 내리지 않습니다. 클래스는 다음과 같습니다:

**LIVE**는 흔한 경우입니다: 웹 UI 자산, 바이너리, 요청 시 읽히는 스크립트, config 파일, `module.prop`, 그리고 아래 규칙에 걸리지 않는 그 밖의 모든 것. 라이브 파일은 시스템이 실행되는 동안 백업된 다음 대상 위로 원자적으로 rename됩니다. 재부팅 없음, 변경은 rename이 안착하는 순간 효력이 발생합니다.

**SOFT**는 모듈 자신의 라이프사이클 스크립트입니다: `service.sh`, `post-fs-data.sh`, `boot-completed.sh`. 이것들은 LIVE 파일과 똑같이 라이브로 적용되므로, 새 사본은 이미 디스크에 있습니다. 이것들이 자신만의 클래스를 갖는 이유는, 실행 중인 시스템이 이번 부팅에 옛 사본을 이미 실행했기 때문입니다. 새 것은 그저 다음 부팅에 실행되며, 스테이징도 배너도 없습니다. 미룰 것이 없고, 자연스러운 인계만 있습니다.

**REBOOT-hard**는 실행 중인 시스템 아래에서 바뀔 수 없는 소수 집합입니다:

- 네이티브 라이브러리 `*.so`(`zygisk/` 경로 아래의 모든 것), zygote가 시작 시 그것들을 모든 앱에 매핑하기 때문입니다.
- `/system` 오버레이 파일, 오버레이가 부팅 시 마운트되기 때문입니다.
- `sepolicy.rule` 파일, SELinux 정책이 일찍 로드되기 때문입니다.

REBOOT-hard 파일은 시스템이 올라와 있는 동안 그 라이브 inode 위로 절대 쓰이지 않습니다. zygote가 이미 매핑한 `.so`를 덮어쓰는 것은 크래시와 일관성 없는 상태를 얻는 방법입니다. 대신 새 콘텐츠는 상태 디렉터리 옆에 **스테이징**되고, 무엇이 그것을 매핑할 수 있기 전에, 다음 부팅에서 교체됩니다.

## 경로에서 클래스로, 한눈에

엔진은 경로에서 클래스를 다음과 같이 도출합니다:

| 경로 패턴 | 클래스 | 적용 방식 |
|---|---|---|
| `zygisk/**`, `**/zygisk/**`(`.so` 파일) | REBOOT-hard | 스테이징, 부팅 시 pre-zygote 교체 |
| `system/**`(오버레이) | REBOOT-hard | 스테이징, 부팅 시 교체 |
| `*.rule`(sepolicy) | REBOOT-hard | 스테이징, 부팅 시 교체 |
| `service.sh`, `post-fs-data.sh`, `boot-completed.sh` | SOFT | 라이브로 기록, 다음 부팅에 실행 |
| `webroot/**`, `bin/**`, `lib/**`, config, `module.prop`, 그 밖의 모든 것 | LIVE | 라이브로 기록, 즉시 효력 |

매니페스트는 파일별 명시적 `class`를 실을 수 있지만, 도출된 클래스가 바닥(floor)으로 작용합니다: 파일이 경로상 REBOOT-hard로 보이면, 매니페스트가 다르게 말해도 REBOOT-hard로 취급됩니다. 이것이 잘못 라벨링된 피드가 `.so`를 핫스왑하려 시도하는 일을 절대 막습니다.

## 실행이 두 그룹을 한 번에 다루는 방법

일반 `run`([[Engine]]에 설명된 DIFF에서 FETCH에서 APPLY에서 COMMIT 사이클) 동안, 두 그룹은 같은 트랜잭션에서 다뤄집니다:

```
run:
  LIVE + SOFT  --> backup -> write .vdlu-tmp -> verify -> atomic rename   (effective now)
  REBOOT-hard  --> materialize into staged/<path>.vdlu-new                (live inode untouched)

  re-hash every LIVE + SOFT file
       |
       +-- nothing staged  --> DONE
       +-- something staged --> PENDING_REBOOT  (reboot banner in the WebUI)
```

그래서 `.so`를 건드린 실행 뒤에는, 여러분은 모든 라이브 파일에 대해 이미 새 버전에 올라 있고, 스테이징된 조각들만 기다리고 있습니다. 저널은 `reboot_pending`을 보고하고, WebUI는 스테이징된 파일을 활성화하기 위해 재부팅을 권하는 지속적인 배너를 보여 줍니다. 가짜 "done"은 없습니다: 스테이징된 파일이 있는 실행은 `DONE`이 아니라 `PENDING_REBOOT`로 끝납니다.

## 부팅 시 교체

스테이징된 파일은 `boot` 명령으로 적용되며, 호스트 모듈은 그것을 `post-fs-data.sh`에 연결하여 어떤 프로세스가 새 `.so`를 매핑할 수 있기 전에 **pre-zygote**로 교체가 끝나게 합니다. 스테이징된 파일이 있으면 훅이 최대 6초까지 기다리고, 없으면 백그라운드에서 실행됩니다.

`boot`은 `resume`을(중단된 단계를 마치기 위해) 수행한 다음 교체를 합니다. 스테이징된 각 REBOOT-hard 파일에 대해:

1. 스테이징 경로가 모듈 디렉터리 안에 머무는지 확인(containment 검사);
2. `staged/<path>.vdlu-new`를 매니페스트 해시와 재해시;
3. 현재 라이브 파일을 백업;
4. 스테이징된 파일을 라이브 것 위로 `mv -f`하고 `chmod`;
5. 이제 제자리에 있는 파일을 재해시하여 교체가 올바르게 안착했는지 확인;
6. 적용됨으로 표시.

모든 스테이징된 파일이 교체되고 재검증되어야만 비로소 트랜잭션은 `PENDING_REBOOT`에서 `DONE`으로 닫힙니다. 어느 단계든 실패하면 저널이 오류를 기록하고 모듈은 이전 파일을 유지합니다. 어떤 것도 절반만 교체된 채로 남지 않습니다.

교체는 재해시와 원자적 rename의 연속이므로, 지난번에 중단되었더라도 `boot`을 실행하는 것은 안전합니다. 그저 스테이징된 파일을 다시 집어 듭니다.

## auto_on_reboot

스테이징은 재부팅 없는 느낌의 절반일 뿐입니다. 나머지 절반은 사용자가 교체 실행을 기억할 필요가 절대 없어야 한다는 것입니다. config에 `auto_on_reboot=1`이 있으면, 호스트 모듈의 `post-fs-data.sh`가 매 부팅마다 `update.sh boot`을 호출합니다. 그것은 다음을 뜻합니다:

- 트랜잭션이 재부팅 대기 중이면, 스테이징된 파일이 zygote가 시작하기 전에 자동으로 교체되고, 사용자는 그저 자신이 완전히 새 버전에 올라 있음을 발견합니다;
- 보류 중인 것이 없으면, `boot`은 이미 pre-zygote로 실행 중이므로 새 사이클을 실행하여 `.so`를 포함한 모든 것을 그 단일 부팅에서 적용할 수 있습니다.

다시 말해, 스테이징된 `.so`는 어차피 하려던 재부팅 외에는 사용자에게 아무 비용도 들지 않습니다. 두 번째로 무언가를 탭할 필요가 없습니다.

`auto_on_reboot=0`이면 모듈은 부팅 시 업데이트를 찾지 않지만, 이미 스테이징된 교체는 그대로 완료됩니다. 사용자가 요청한 업데이트이며, 그렇지 않으면 파일이 영원히 대기하게 되기 때문입니다.

## 부팅 시 오프라인, 배터리를 소모하지 않고

때때로 `boot`은 피드를 확인하고 싶지만 기기에 아직 네트워크가 없습니다. VDLU는 `boot_retry_minutes`(0은 끔)로 제어되어, 인내심 있게 그리고 저렴하게 그것을 기다릴 수 있습니다. 대기는 의도적으로 배터리에 안전합니다:

- 시도 사이에 그저 `sleep`하는데, 이는 깊은 잠에서 얼어붙으므로, 기기는 정상적으로 잠들고 재시도는 기기가 이미 깨어 있을 때만 재개됩니다;
- wakelock을 쥐지 않고 대기 중에 엔진 잠금도 쥐지 않으므로, 수동 실행이 절대 막히지 않습니다;
- 각 시도 전에, 패킷을 보내지 않고 라디오를 깨우지 않는 커널 라우트 조회로 네트워크가 허용되는지 확인합니다;
- 나쁜 서명이나 차단된 다운그레이드 같은 결정적 실패는 절대 재시도하지 않고, 진정한 네트워크 부재 조건만 재시도합니다.

매니페스트 확인 자체는 네트워크 정책의 제한을 받지 않으므로, 여러분은 항상 업데이트가 있음을 알게 됩니다. 다운로드만 네트워크 정책이 충족되기를 기다리며, 오류를 내는 대신 깨끗하게 미룹니다.

## 함께 보기

- [[Engine]]: 트랜잭션, 클래스별 적용 로직, 그리고 `boot` 명령 전부.
- [[Architecture]]: 엔진이 producer와 WebUI 사이에서 어디에 자리하는지.
