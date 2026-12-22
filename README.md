# 띱 (DDIP) — 고객 앱

위치 기반 **배달 주문·결제·배차 플랫폼** 띱의 고객용 모바일 앱입니다.
주소를 정하고, 가게를 고르고, 주문·결제한 뒤 배달 과정을 실시간으로 확인하는 흐름을 Flutter 하나로 웹·안드로이드에서 실행합니다.

- 기간: 2026.11.25 ~ 12.28
- 팀: 5명 · [main2-delivery](https://github.com/main2-delivery)
- 스택: Flutter (Dart) · Material · Kakao Maps · Toss Payments · Firebase Cloud Messaging · SSE

## 관련 저장소

| 저장소 | 내용 |
| --- | --- |
| [backend](https://github.com/main2-delivery/backend) | Spring Boot 멀티 모듈 서버 (이 앱은 `customer-server` 8081을 호출) |
| **customer-app** (여기) | 고객 앱 · Flutter |
| [owner-web](https://github.com/main2-delivery/owner-web) | 업주 웹 · React / TypeScript |
| [ml-python](https://github.com/main2-delivery/ml-python) | 배달·서비스 ML, AI 상담 챗봇 · FastAPI |

## 주요 기능

| 영역 | 기능 |
| --- | --- |
| 로그인 | 회원가입·로그인, **HttpOnly 쿠키** 로그인 유지, 토큰 만료 시 자동 재발급 |
| 배달 주소 | 주소 검색, 현재 위치로 찾기, **카카오맵**에서 핀을 움직여 위치 확인, 주소 목록 관리 |
| 가게 탐색 | 홈 카테고리, 배달 가능한 가게 목록·상세·메뉴판, 가게·메뉴 검색, 찜 |
| 주문·결제 | 장바구니(서버 저장), 주문서, **토스 결제**, 주문 내역·상세, 접수 전 취소·환불 상태 |
| 주문 추적 | 주문 상태를 **SSE로 실시간 갱신**, 배달 위치를 카카오맵에 표시 |
| 알림 | 알림센터, **FCM 푸시** (접수·조리 완료·배달 출발·도착 등) |
| 혜택 | 쿠폰 이벤트·쿠폰함, **타임딜** 선착순 반값 |
| 리뷰 | 리뷰 작성, 내가 쓴 리뷰 |
| 고객센터 | FAQ, **AI 상담 챗봇** (정책 문서 기반 답변 + 내 주문 안내) |
| 음성 주문 | 말로 메뉴를 고르는 음성 주문 |
| 마이 | 프로필·비밀번호 변경, 설정(알림 수신 동의 등) |

## 구조

```
화면(screens) ──▶ 상태(state) ──▶ DdipApi 인터페이스 ──┬─▶ HttpDdipApi ──▶ customer-server (8081)
                                                      └─▶ MockDdipApi  (서버 없이 화면 확인용)
```

- **화면은 `DdipApi` 인터페이스로만 데이터를 가져옵니다.** 실제 서버(`HttpDdipApi`)와 목(`MockDdipApi`)을 실행 옵션 하나로 바꿀 수 있어, 서버 없이도 화면을 확인할 수 있습니다.
- **금액·주문 가능 여부는 서버 계산값을 그대로 보여 줍니다.** 장바구니 합계, 최소 주문 금액, 배달팁을 앱에서 따로 계산하지 않아 서버와 숫자가 어긋나지 않습니다.
- **토큰을 앱이 직접 다루지 않습니다.** 로그인 쿠키는 HttpOnly라 앱 코드에서 읽을 수 없고, 웹은 브라우저가, 폰 앱은 쿠키 보관함이 자동으로 실어 보냅니다.
- **주문 추적은 SSE + 보조 조회.** 화면을 나가면 연결을 끊고, 끊기면 3초 뒤 다시 구독합니다.
- **상태 관리는 외부 패키지 없이** `ChangeNotifier` + `InheritedWidget`(`AppScope`)으로 합니다.

## 테스트

`flutter test`로 실행합니다 (`test/widget_test.dart`).

- 장바구니 규칙: 같은 메뉴 수량 증가, 다른 가게 메뉴 담기 확인, 품절·99개 제한, 최소 주문 금액, 앱을 다시 켜도 장바구니 유지
- 같은 주문 번호로 두 번 주문해도 1건
- 찜을 여러 번 눌러도 1건
- SSE 파싱: 하트비트 버리기, 한글이 바이트 중간에서 잘려 와도 깨지지 않음
- 서버 주문 상태 → 앱 화면 단계 변환

## 팀

담당 내용은 [backend 저장소의 팀 소개](https://github.com/main2-delivery/backend#팀)를 참고해 주세요.

<details>
<summary><b>실행 방법</b></summary>

Flutter 버전·설치는 [docs/flutter-setup.md](docs/flutter-setup.md) (stable, Flutter 3.47.0+, Dart 3.14+).

1. backend: `docker compose up -d` → `./gradlew :customer-server:bootRun` (8081)
2. `flutter pub get`
3. `flutter run -d chrome` → 크롬에서 앱 실행 (휴대폰 폭으로 보임)
4. 회원가입 → 로그인 (쿠키 로그인. 새로고침해도 로그인 유지)

서버 없이 화면만 볼 때: `flutter run -d chrome --dart-define=USE_MOCK=true` (아무 아이디로나 로그인됨)

| 명령 | 용도 |
| --- | --- |
| `flutter run -d chrome` | 크롬(웹)으로 실행 |
| `flutter run` | 연결된 에뮬레이터·기기로 실행 |
| `flutter analyze` | 정적 분석 (에러 0개 유지) |
| `flutter test` | 테스트 실행 |
| `flutter build apk` | 안드로이드 배포용 빌드 |

- 서버 주소는 `lib/data/api_config.dart` (웹 `localhost:8081`, 안드로이드 에뮬레이터 `10.0.2.2:8081`, `--dart-define=API_BASE_URL=`로 변경)
- 로컬에서 로그인 없이 헤더로 확인하려면: 서버 `.env`에 `DEV_HEADER_ENABLED=true` + `flutter run -d chrome --dart-define=DEV_HEADER=true --dart-define=TEST_USER_ID=1` (배포에서는 절대 켜지 않기)
- 로그인 규칙은 backend `docs/auth.md`

</details>

<details>
<summary><b>카카오맵 설정</b></summary>

지도 키는 저장소에 올리지 않습니다. 팀 톡방에서 키를 받아 아래대로 설정합니다.

1. `dart_defines.example.json`을 복사해 `dart_defines.json`으로 만들고 키를 채웁니다 (`dart_defines.json`은 gitignore 대상).
2. 웹은 포트를 5050으로 고정해서 실행합니다. 카카오 콘솔에 `http://localhost:5050`만 등록되어 있어 다른 포트에서는 지도가 뜨지 않습니다.

```bash
flutter run -d chrome --web-port 5050 --dart-define-from-file=dart_defines.json
```

- 키 파일 없이 실행하면 임시 지도 그림(`FakeMap`)으로 동작합니다.
- 같은 와이파이의 폰 브라우저로 볼 때는 `--web-hostname 0.0.0.0`, `--dart-define=API_BASE_URL=http://PC주소:8081`을 추가하고 카카오 콘솔 JS SDK 도메인에 `http://PC주소:5050`도 등록합니다.

</details>

<details>
<summary><b>개발 규칙 (폴더 · 브랜치 · 커밋)</b></summary>

**폴더** — 계층 먼저, 그 안에서 기능 폴더로 나눕니다.

```
lib/
├── main.dart     앱 시작점 (API 구현체 선택)
├── core/         테마(색·글꼴), 공통 위젯, 금액·날짜 포맷
├── data/         모델, API 인터페이스(DdipApi), 서버 구현·목 구현, SSE·쿠키 클라이언트(http/), 결제
├── state/        앱 상태 (AppState, CartController, AppScope), 푸시
└── screens/      화면. 기능별 폴더
```

- 색·글꼴은 `core/theme.dart`의 `AppColors`, `AppText`를 씁니다. 화면에 색 값을 직접 쓰지 않습니다.
- 버튼·입력칸·카드·뱃지 등은 `core/widgets.dart`의 공통 위젯을 먼저 찾아 씁니다.
- 새 화면은 `screens/기능/`에 만듭니다.

**브랜치** — `develop`·`main`은 보호 브랜치라 **PR로만** 바꿀 수 있습니다 (리뷰 승인 필요). `develop`에서 `feature/번호-설명`(또는 `fix/`, `docs/`, `refactor/`) 브랜치를 따서 작업 → `develop`으로 PR → 머지 후 브랜치 삭제. 배포할 때 `develop` → `main` PR.

**커밋 메시지** — `종류: 내용`. Jira 번호는 붙이지 않거나, 붙일 때는 `DUDU-` 없이 번호만 씁니다.
예: `feat: 장바구니 화면 (#47)`, `fix: 주문 버튼 연타 방지`
종류: `feat` 기능 · `fix` 수정 · `refactor` 구조 개선 · `docs` 문서 · `test` 테스트 · `chore` 설정·빌드

</details>
