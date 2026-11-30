# 띱 고객 앱

고객용 모바일 앱. Flutter (Dart), Material(`material_ui`). API는 백엔드 customer-server(8081)를 호출한다.

## 실행

Flutter 버전·설치는 [docs/flutter-setup.md](docs/flutter-setup.md) (stable, Flutter 3.47.0+, Dart 3.14+).

1. backend: `docker compose up -d` → `./gradlew :customer-server:bootRun` (8081)
2. `flutter pub get`
3. `flutter run -d chrome` → 크롬에서 앱 실행 (휴대폰 폭으로 보임)
4. 회원가입 → 로그인 (쿠키 로그인. 새로고침해도 로그인 유지)

서버 없이 화면만 볼 때: `flutter run -d chrome --dart-define=USE_MOCK=true` (아무 아이디로나 로그인됨)

| 명령 | 용도 |
|---|---|
| `flutter run -d chrome` | 크롬(웹)으로 실행 |
| `flutter run` | 연결된 에뮬레이터·기기로 실행 |
| `flutter analyze` | 정적 분석 (에러 0개 유지) |
| `flutter test` | 테스트 실행 |
| `flutter build apk` | 안드로이드 배포용 빌드 |

## 데이터 · API 연동

- 화면은 `lib/data/api.dart`의 `DdipApi` 인터페이스로만 데이터를 가져온다.
  - `HttpDdipApi`(`lib/data/http_api.dart`): 실제 customer-server. 기본값
  - `MockDdipApi`(`lib/data/mock_data.dart`): `--dart-define=USE_MOCK=true`일 때. 서버 규칙(장바구니 409·99개 제한 등)을 흉내 냄
- 서버 주소·실행 모드는 `lib/data/api_config.dart` (웹 `localhost:8081`, 안드로이드 에뮬레이터 `10.0.2.2:8081`, `--dart-define=API_BASE_URL=`로 변경)
- 장바구니는 서버(Redis)에 저장. 금액·최소주문·주문 가능 여부는 서버 계산값을 그대로 보여 준다 (DUDU-21, 47)
- 주문 추적은 SSE 구독 (`/api/customer/orders/{id}/stream`, DUDU-35·48). 화면을 나가면 연결을 끊고, 끊기면 3초 뒤 다시 구독
- 아직 서버 API가 없는 기능(가게 리뷰·내 리뷰·주소 검색)은 목으로 대신한다
- 모델 필드 이름은 백엔드 스키마 컬럼 / API(camelCase)와 맞춘다 (`lib/data/models.dart`)

## 로그인 (쿠키, #32)

- 로그인하면 서버가 HttpOnly 쿠키(`access_token` 30분, `refresh_token` 14일)를 준다. 앱은 토큰을 직접 읽거나 저장하지 않는다
- 웹은 fetch `credentials: include`, 앱은 `lib/data/http/client_io.dart`의 쿠키 보관함으로 쿠키를 보낸다
- 액세스 토큰이 만료되면 `/auth/refresh` 후 원래 요청을 다시 보낸다. 재발급도 실패하면 로그인 화면으로
- 앱 시작 시 `GET /auth/me`로 로그인 유지를 확인한다 (`screens/auth/start_screen.dart`)
- 로컬에서 로그인 없이 헤더로 확인하려면: 서버 `.env`에 `DEV_HEADER_ENABLED=true` + `flutter run -d chrome --dart-define=DEV_HEADER=true --dart-define=TEST_USER_ID=1` (배포에서는 절대 켜지 않기)
- 자세한 규칙은 backend `docs/auth.md`

## 화면

디자인: Figma 사용자 페이지 (USR-01 ~ USR-10)

| 화면 | 파일 | 디자인 |
|---|---|---|
| 로그인 · 회원가입 | `screens/auth/` | USR-01 |
| 배달 주소 (선택 시트 · 목록 · 검색 · 위치 확인) | `screens/address/` | USR-02 |
| 홈 · 검색 · 찜 · 마이 (하단 탭) | `screens/home/`, `search/`, `favorite/`, `my/`, `main_shell.dart` | USR-03 |
| 가게 상세 (메뉴 · 리뷰) · 메뉴 상세 | `screens/store/` | USR-04 |
| 장바구니 | `screens/cart/` | USR-05 |
| 주문서 · 결제 로딩 | `screens/order/checkout_screen.dart` | USR-06 |
| 주문 추적 (단계별, 접힘/펼침) | `screens/order/order_tracking_screen.dart` | USR-07 |
| 주문 내역 · 상세 | `screens/order/order_list_screen.dart`, `order_detail_screen.dart` | USR-08 |
| 주문 취소 (확인 모달 · 완료) | `screens/order/order_cancel_done_screen.dart` | USR-09 |
| 리뷰 작성 · 내가 쓴 리뷰 | `screens/review/` | USR-10 |

주문 상태와 화면 단계(접수 대기 · 접수 · 조리 중 · 조리 완료 · 배달 중 · 도착) 매핑은 `lib/data/models.dart`의 `OrderStatus`에 있다.

## 폴더 규칙

계층 먼저, 그 안에서 기능 폴더로 나눈다. 기능: auth, home, search, favorite, my, address, store, cart, order, review

```
lib/
├── main.dart        앱 시작점 (API 구현체 선택)
├── core/            테마(색·글꼴), 공통 위젯, 금액·날짜 포맷
├── data/            모델, API 인터페이스(DdipApi), 서버 구현(http_api)·목 구현, SSE·쿠키 클라이언트(http/)
├── state/           앱 상태 (AppState, CartController, AppScope)
└── screens/         화면. 기능별 폴더
    ├── common/        여러 화면이 쓰는 조각 (가짜 지도 등)
    └── main_shell.dart 하단 탭
test/                장바구니 규칙 · 주문 중복 방지 · 로그인 유지 · SSE 파싱 테스트
```

- 색·글꼴은 `core/theme.dart`의 `AppColors`, `AppText`를 쓴다 (Figma '한입배달' 변수 기준). 화면에 색 값을 직접 쓰지 않는다.
- 버튼·입력칸·카드·뱃지 등은 `core/widgets.dart`의 공통 위젯을 먼저 찾아 쓴다.
- 상태 관리는 외부 패키지 없이 `ChangeNotifier` + `InheritedWidget`(`AppScope`)을 쓴다. 화면에서는 `AppScope.of(context)`로 꺼내고 `ListenableBuilder`로 다시 그린다.
- 새 화면은 `screens/기능/`에 만든다.
- 음식 사진(이모지)과 지도(그림)는 임시다. 실제 이미지·지도 SDK는 Sprint 2에 붙인다.

## 브랜치

- `develop`·`main`은 보호 브랜치라 **PR로만** 바꿀 수 있다 (리뷰 승인 필요).
- `develop`에서 `feature/번호-설명`(또는 `fix/`, `docs/`, `refactor/`) 브랜치를 따서 작업 → `develop`으로 PR → 머지 후 브랜치 삭제.
- 배포할 때 `develop` → `main` PR.
- 같은 파일(라우팅, 테마, 상태)을 동시에 고칠 때는 미리 팀원과 맞춘다.

## 커밋 메시지

`종류: 내용` 형식으로 쓴다. Jira 번호는 붙이지 않거나, 붙일 때는 `DUDU-` 없이 번호만 쓴다.
예: `feat: 장바구니 화면`, `feat: 장바구니 화면 (#47)`, `fix: 주문 버튼 연타 방지`
종류: `feat`(기능), `fix`(수정), `refactor`(구조 개선), `docs`(문서), `test`(테스트), `chore`(설정·빌드)

## 카카오맵 (주소 위치 확인 화면)

지도 키는 저장소에 올리지 않는다. 팀 톡방에서 키를 받아 아래대로 설정한다.

1. `dart_defines.example.json`을 복사해 `dart_defines.json`으로 만들고 키를 채운다 (`dart_defines.json`은 gitignore 대상).
2. 웹은 포트를 5050으로 고정해서 실행한다. 카카오 콘솔에 `http://localhost:5050`만 등록되어 있어 다른 포트에서는 지도가 뜨지 않는다.

```
flutter run -d chrome --web-port 5050 --dart-define-from-file=dart_defines.json
```

- 키 파일 없이 실행하면 기존 목업 지도(FakeMap)로 동작한다.
- 같은 와이파이의 폰 브라우저로 볼 때는 `--web-hostname 0.0.0.0`, `--dart-define=API_BASE_URL=http://PC주소:8081`을 추가하고 카카오 콘솔 JS SDK 도메인에 `http://PC주소:5050`도 등록한다.
