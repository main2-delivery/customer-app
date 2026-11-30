# Flutter 개발 환경 맞추기

> customer-app 기준. Flutter를 쓰는 팀원은 이 버전에 맞춰 주세요.
> 버전이 다르면 서로의 코드를 열 때 패키지 충돌이나 import 에러가 날 수 있어요.

## 1. 버전

| 항목 | 값 |
| --- | --- |
| 채널 | **stable** |
| Flutter | **3.47.0 이상** (패키지들이 요구하는 최소 버전) |
| Dart | **3.14.0 이상** (`pubspec.yaml`의 `sdk: ^3.14.0`) |

```powershell
flutter --version          # 첫 줄: Flutter 3.xx.x • channel stable
```

버전이 낮으면:

```powershell
flutter channel stable
flutter upgrade
```

### 주요 패키지 (`pubspec.lock`에 고정되어 있음)

| 패키지 | 버전 | 용도 |
| --- | --- | --- |
| `material_ui` | 1.11.1 | Material 위젯 (새 Flutter에서 SDK와 분리됨) |
| `http` | 1.6.0 | 서버 API 호출 |
| `fetch_client` | 1.2.1 | 웹(크롬)에서 SSE(응답 스트리밍) 받기 |
| `flutter_lints` | 6.0.0 | 코드 규칙 검사 |

`pubspec.lock`이 커밋되어 있어서 `flutter pub get`만 하면 모두 같은 버전으로 받아져요.

## 2. 처음 설치

1. VS Code에 **Flutter** 확장 설치
2. 명령 팔레트(`Ctrl+Shift+P`) → `Flutter: New Project` → SDK가 없으면 설치 안내가 나옴 → 안내대로 설치하고 PATH 추가
3. 터미널을 새로 열고 확인

```powershell
flutter doctor             # Flutter, Chrome 항목이 ✓ 이면 웹 실행 가능
```

## 3. 실행

```powershell
cd customer-app
flutter pub get
flutter run -d chrome      # 크롬에서 휴대폰 폭으로 보임
```

| 상황 | 명령 |
| --- | --- |
| 실제 서버로 (기본) | `flutter run -d chrome` |
| 서버 없이 화면만 | `flutter run -d chrome --dart-define=USE_MOCK=true` |
| 안드로이드 에뮬레이터 | `flutter run` (서버 주소는 자동으로 `10.0.2.2:8081`) |
| 실제 폰에서 PC 서버로 | `flutter run --dart-define=API_BASE_URL=http://{PC IP}:8081` |

실행 중 터미널에서 `r` = 화면만 다시 그리기(핫 리로드), `R` = 앱 다시 시작(핫 리스타트).

### 실제 서버로 띄울 때

- backend에서 `docker compose up -d` → `./gradlew :customer-server:bootRun` (8081)
- 보안(#32) 적용 이후 고객 API는 **로그인이 필요**함. 앱 로그인 연결 전까지 로컬에서는 `backend/.env`에 `DEV_HEADER_ENABLED=true`를 넣고 서버를 다시 켜면 예전처럼 동작 (**배포 서버에서는 절대 켜지 않기**)

## 4. 확인

```powershell
flutter analyze            # 코드 규칙 검사 (No issues found 가 목표)
flutter test               # 테스트
```

## 5. 주의

- **Material import가 다름.** 새 Flutter에서 Material이 SDK와 분리되었음

  ```dart
  // ❌ 인터넷 예제에 많은 옛 방식 → 에러
  import 'package:flutter/material.dart';

  // ✅ 이 프로젝트
  import 'package:material_ui/material_ui.dart';
  ```

- 새 Flutter 프로젝트를 따로 만들 때도 **같은 버전의 Flutter로** 만들기 (`pubspec.yaml`의 `sdk:` 줄이 맞아야 함)
- 패키지를 추가하면 `pubspec.yaml`과 `pubspec.lock`을 **같이 커밋**
- 상태 관리는 외부 패키지 없이 `ChangeNotifier` + `InheritedWidget`(`lib/state/app_scope.dart`) 사용
- 서버 주소·실행 모드 설정은 `lib/data/api_config.dart`
