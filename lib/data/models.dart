/// 앱에서 쓰는 데이터 모델
/// 필드 이름은 DB 컬럼(store, menu, orders …)과 API(camelCase) 기준으로 맞춤.
library;

class User {
  const User({
    required this.userId,
    required this.loginId,
    required this.nickname,
    this.name,
    this.phone,
    this.profileEmoji,
  });

  /// 프로필 이모지를 고르지 않았을 때
  static const defaultEmoji = '🤖';

  final int userId;
  final String loginId; // 로그인 아이디 (영문 소문자·숫자 4~20자)
  final String nickname;
  final String? name;
  final String? phone;
  final String? profileEmoji; // 프로필 꾸미기 (null 이면 기본)

  String get emoji => (profileEmoji == null || profileEmoji!.isEmpty) ? defaultEmoji : profileEmoji!;

  User copyWith({String? nickname, String? profileEmoji}) => User(
        userId: userId,
        loginId: loginId,
        nickname: nickname ?? this.nickname,
        name: name,
        phone: phone,
        profileEmoji: profileEmoji ?? this.profileEmoji,
      );
}

/// 알림 수신 설정 (마이 > 설정, V17)
/// - 서비스 알림: 주문·배달현황, 리뷰 작성 요청 (기본 켜짐)
/// - 혜택 알림(광고성): 동의한 사람만. 야간(21~08시)은 따로 동의 (기본 꺼짐)
class NotificationSettings {
  const NotificationSettings({
    required this.orderPush,
    required this.reviewPush,
    required this.marketingPush,
    required this.nightPush,
    this.marketingPushAt,
    this.nightPushAt,
  });

  final bool orderPush;
  final bool reviewPush;
  final bool marketingPush;
  final bool nightPush;
  final DateTime? marketingPushAt; // 혜택 동의·철회 시각 (처리 결과 안내용)
  final DateTime? nightPushAt;

  NotificationSettings copyWith({
    bool? orderPush,
    bool? reviewPush,
    bool? marketingPush,
    bool? nightPush,
    DateTime? marketingPushAt,
    DateTime? nightPushAt,
  }) =>
      NotificationSettings(
        orderPush: orderPush ?? this.orderPush,
        reviewPush: reviewPush ?? this.reviewPush,
        marketingPush: marketingPush ?? this.marketingPush,
        nightPush: nightPush ?? this.nightPush,
        marketingPushAt: marketingPushAt ?? this.marketingPushAt,
        nightPushAt: nightPushAt ?? this.nightPushAt,
      );
}

class StoreCategory {
  const StoreCategory({required this.categoryId, required this.name, required this.emoji});

  final int categoryId;
  final String name;
  final String emoji; // 피그마 일러스트 대신 임시 아이콘
}

class Store {
  const Store({
    required this.storeId,
    required this.categoryId,
    required this.storeName,
    required this.storePhone,
    required this.address,
    required this.rating,
    required this.reviewCount,
    required this.distanceM,
    required this.minOrderAmount,
    required this.deliveryFee,
    required this.openTime,
    required this.closeTime,
    required this.status,
    required this.emoji,
    this.firstOrderFree = false,
    this.categoryName = '',
    this.imageUrl,
    this.baseDeliveryFee,
    this.surgeLevel = 'NORMAL',
  });

  final int storeId;
  final int categoryId;
  final String categoryName; // 서버 가게 목록은 카테고리 이름으로 옴
  final String storeName;
  final String storePhone;
  final String address;
  final double rating;
  final int reviewCount;
  final int distanceM;
  final int minOrderAmount;
  final int deliveryFee;
  final String openTime; // "10:00"
  final String closeTime; // "21:00"
  final String status; // OPEN / PREPARING / PAUSED / CLOSED (V0 스키마 기준)
  final String emoji;
  final bool firstOrderFree;
  final String? imageUrl; // 가게 대표 사진 (없으면 이모지)
  final int? baseDeliveryFee; // 가게 기본 배달팁 (deliveryFee는 지금 적용되는 동적 배달팁, DUDU-62)
  final String surgeLevel; // DISCOUNT / NORMAL / SURGE / NO_ROBOT

  bool get isOpen => status == 'OPEN';
  String get statusLabel => switch (status) {
        'OPEN' => '영업 중',
        'PREPARING' => '준비 중',
        'PAUSED' => '잠시 쉬어요',
        _ => '영업 종료',
      };
}

class Menu {
  const Menu({
    required this.menuId,
    required this.storeId,
    required this.menuName,
    required this.menuCategory,
    required this.price,
    required this.emoji,
    this.description,
    this.isSoldOut = false,
    this.isRepresentative = false,
    this.imageUrl,
  });

  final int menuId;
  final int storeId;
  final String menuName;
  final String menuCategory; // "든든한 덮밥"
  final int? price; // NULL = 가격 미정
  final String emoji;
  final String? description;
  final bool isSoldOut;
  final bool isRepresentative;
  final String? imageUrl; // 메뉴 사진 (없으면 이모지)

  /// 장바구니에 담을 수 있는지 (가격 없음·품절 불가)
  bool get canOrder => price != null && !isSoldOut;
}

class Address {
  const Address({
    required this.addressId,
    required this.label,
    required this.address,
    required this.addressDetail,
    this.jibun,
    this.lat,
    this.lng,
    this.isDefault = false,
  });

  final int addressId;
  final String label; // 집 / 회사 / 기타
  final String address;
  final String addressDetail;
  final String? jibun;
  final double? lat; // 저장된 위치: 수정 화면에서 지도를 이 위치로 열 때 씀
  final double? lng;
  final bool isDefault;

  String get oneLine => '$address · $addressDetail';

  Address copyWith({bool? isDefault, String? label, String? addressDetail}) => Address(
        addressId: addressId,
        label: label ?? this.label,
        address: address,
        addressDetail: addressDetail ?? this.addressDetail,
        jibun: jibun,
        lat: lat,
        lng: lng,
        isDefault: isDefault ?? this.isDefault,
      );
}

/// 주소 검색 결과
class AddressSearchResult {
  const AddressSearchResult({
    required this.roadAddress,
    required this.buildingName,
    required this.zipCode,
    required this.jibun,
    this.lat,
    this.lng,
  });

  final String roadAddress;
  final String buildingName;
  final String zipCode;
  final String jibun;
  final double? lat; // 서버에 주소를 등록하려면 좌표가 필요함 (주소 검색 API 연동 후 채워짐)
  final double? lng;
}

class CartItem {
  CartItem({required this.menu, required this.quantity, String? cartItemId})
      : cartItemId = cartItemId ?? '${menu.menuId}';

  final Menu menu;
  final int quantity;

  /// 서버 장바구니 항목 번호 (지금은 메뉴 번호. 옵션이 생기면 서버에서 확장)
  final String cartItemId;
  int get itemAmount => (menu.price ?? 0) * quantity;

  CartItem copyWith({int? quantity}) =>
      CartItem(menu: menu, quantity: quantity ?? this.quantity, cartItemId: cartItemId);
}

/// 서버 장바구니 (GET /api/customer/cart 응답). 금액·주문 가능 여부는 서버 계산값
class CartSnapshot {
  const CartSnapshot({
    this.storeId,
    this.storeName,
    this.items = const [],
    this.menuAmount = 0,
    this.deliveryFee = 0,
    this.totalAmount = 0,
    this.minOrderAmount = 0,
    this.orderable = false,
    this.baseDeliveryFee = 0,
    this.surgeLevel = 'NORMAL',
  });

  static const empty = CartSnapshot();

  final int? storeId;
  final String? storeName;
  final List<CartItem> items;
  final int menuAmount;
  final int deliveryFee;
  final int totalAmount;
  final int minOrderAmount;
  final bool orderable;
  final int baseDeliveryFee; // 가게 기본 배달팁 (DUDU-62)
  final String surgeLevel; // DISCOUNT / NORMAL / SURGE / NO_ROBOT
}

/// 주문 상태 (DUDU-8 합의안 초안 기준)
enum OrderStatus {
  pending, // 접수 대기 (화면: 결제완료)
  accepted, // 접수
  cooking, // 조리 중
  cooked, // 조리 완료 (Sprint 1 서버 흐름은 여기까지)
  delivering, // 배달 중 (로봇 출발)
  arrived, // 로봇 도착
  delivered, // 배달 완료
  canceled, // 고객 취소
  rejected; // 점주 거절

  /// 서버 상태 값(PENDING …) → 앱 상태. 모르는 값은 접수 대기로
  static OrderStatus fromServer(String value) => switch (value) {
        'PENDING' => OrderStatus.pending,
        'ACCEPTED' => OrderStatus.accepted,
        'COOKING' => OrderStatus.cooking,
        'COOKED' => OrderStatus.cooked,
        'DELIVERING' => OrderStatus.delivering,
        'DELIVERED' => OrderStatus.delivered,
        'CANCELED' => OrderStatus.canceled,
        'REJECTED' => OrderStatus.rejected,
        _ => OrderStatus.pending,
      };

  /// 화면의 진행 표시 위치 (orderSteps 순서)
  /// '접수' 단계는 화면에서 뺌 → 가게가 접수하면 바로 '조리 중'으로 보여 줌
  int get step => switch (this) {
        OrderStatus.pending => 0,
        OrderStatus.accepted => 1,
        OrderStatus.cooking => 1,
        OrderStatus.cooked => 2,
        OrderStatus.delivering => 3,
        OrderStatus.arrived => 4,
        OrderStatus.delivered => 4,
        OrderStatus.canceled => 0,
        OrderStatus.rejected => 0,
      };

  bool get isCancelable => this == OrderStatus.pending;
  bool get isFinished => this == OrderStatus.delivered || isCanceledLike;
  bool get isCanceledLike => this == OrderStatus.canceled || this == OrderStatus.rejected;

  String get badgeLabel => switch (this) {
        OrderStatus.delivered => '배달 완료',
        OrderStatus.canceled => '주문 취소',
        OrderStatus.rejected => '주문 거절',
        _ => '진행 중',
      };
}

const orderSteps = ['접수 대기', '조리 중', '조리 완료', '배달 중', '도착'];

/// 주문 생성(= 결제 준비) 결과 (DUDU-71)
/// 서버가 결제대기(PAYMENT_PENDING)로 만들면 토스 결제창에 넘길 값이 같이 옴
class CheckoutResult {
  const CheckoutResult({
    required this.orderId,
    required this.needsPayment,
    this.pgOrderId,
    this.orderName,
    this.amount,
    this.order,
  });

  final int orderId;
  final bool needsPayment; // 결제창을 거쳐야 하는지 (서버 status == PAYMENT_PENDING)
  final String? pgOrderId; // 토스 orderId (서버가 만든 결제용 주문번호)
  final String? orderName; // 결제창에 보일 상품명
  final int? amount; // 서버가 고정한 결제 금액 (앱은 바꾸지 않고 그대로 넘김)
  final Order? order; // 목 모드: 결제 없이 바로 만들어진 주문
}

/// 주문 추적 지도에 찍을 좌표 (GET /api/customer/orders/{id}/tracking)
class TrackingPoints {
  const TrackingPoints({
    required this.storeLat,
    required this.storeLng,
    required this.destLat,
    required this.destLng,
    this.deliveryStatus,
    this.robot,
    this.routePhase,
    this.route = const [],
  });

  final double storeLat; // 가게
  final double storeLng;
  final double destLat; // 배달지 (주문 시점 주소)
  final double destLng;
  final String? deliveryStatus; // WAITING / ASSIGNED / DELIVERING / DELIVERED (조리 완료 전이면 null, DUDU-81)
  final TrackingRobot? robot; // 배정된 로봇 (배정 전이면 null)
  final String? routePhase; // 경로가 어느 단계 길인지: TO_STORE(가게로) / TO_CUSTOMER(집으로)
  final List<(double, double)> route; // 로봇이 가는 길 [(위도, 경도)] (티맵, 없으면 빈 목록, #53)

  bool get waitingRobot => deliveryStatus == 'WAITING';
  bool get robotToStore => robot?.phase == 'TO_STORE';
}

/// 추적 화면의 배정 로봇 (GET /tracking 의 robot, DUDU-81)
class TrackingRobot {
  const TrackingRobot({
    required this.robotId,
    required this.name,
    required this.lat,
    required this.lng,
    required this.phase,
    this.remainingMeters,
    this.remainingSeconds,
    this.measuredAt,
  });

  final int robotId;
  final String name; // 띱-01
  final double lat; // 현재 위치
  final double lng;
  final String phase; // TO_STORE(가게로 가는 중) / TO_CUSTOMER(배달 중) / ARRIVED(도착)
  final int? remainingMeters; // 지금 가는 곳까지 직선거리 (GET /tracking)
  final int? remainingSeconds; // 집 도착까지 남은 시간 (SSE robot-location, DUDU-37·81)
  final DateTime? measuredAt; // 위치를 잰 시각 (늦게 온 위치 버리기용)

  bool sameSpot(TrackingRobot? other) =>
      other != null && other.robotId == robotId && other.lat == lat && other.lng == lng && other.phase == phase;
}

/// 주문의 결제·환불 내역 (GET /api/customer/orders/{id}/payment, DUDU-103)
class PaymentDetail {
  const PaymentDetail({
    required this.paymentStatus,
    required this.amount,
    required this.refundedAmount,
    required this.refundInProgress,
    required this.method,
    required this.refunds,
  });

  final String paymentStatus; // DONE, CANCELED, EXPIRED ...
  final int amount; // 결제 금액
  final int refundedAmount; // 실제로 환불이 끝난 금액
  final bool refundInProgress; // 환불 처리 중 (토스 응답 대기·자동 재시도 대기)
  final String? method; // 카드, 계좌이체 ...
  final List<RefundRecord> refunds;

  /// 돈이 나간 적 있는 결제인지 (승인 전·만료 결제는 환불할 게 없음)
  bool get wasPaid => paymentStatus == 'DONE' || paymentStatus == 'PARTIAL_CANCELED' || paymentStatus == 'CANCELED';

  bool get fullyRefunded => wasPaid && refundedAmount >= amount;

  /// 마지막으로 환불이 끝난 시각
  DateTime? get refundedAt {
    final done = refunds.where((r) => r.status == 'DONE' && r.canceledAt != null).toList();
    return done.isEmpty ? null : done.last.canceledAt;
  }
}

class RefundRecord {
  const RefundRecord({required this.amount, required this.reason, required this.status, this.canceledAt});

  final int amount;
  final String reason;
  final String status; // REQUESTED, DONE, FAILED
  final DateTime? canceledAt;
}

class OrderItem {
  const OrderItem({required this.menuId, required this.menuName, required this.unitPrice, required this.quantity});

  final int menuId;
  final String menuName; // 주문 시점 이름 (스냅샷)
  final int unitPrice; // 주문 시점 가격 (스냅샷)
  final int quantity;

  int get amount => unitPrice * quantity;
}

class Order {
  const Order({
    required this.orderId,
    required this.orderKey,
    required this.orderNo,
    required this.storeId,
    required this.storeName,
    required this.storePhone,
    required this.storeEmoji,
    required this.items,
    required this.menuAmount,
    required this.deliveryFee,
    required this.deliveryAddress,
    required this.deliveryAddressDetail,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.requestStore,
    this.requestRider,
    this.estimatedArrivalAt,
    this.reviewed = false,
    this.robotName = '띱 로봇', // 배정 로봇 이름은 추적 정보(TrackingPoints.robot)를 우선 사용
    this.remainingMeters,
    this.menuSummary,
    this.requestNote,
    this.estimatedReadyAt,
    this.cancelReason,
    this.discountAmount = 0,
  });

  final int orderId;
  final String orderKey;
  final String orderNo; // DD260519-001
  final int storeId;
  final String storeName;
  final String storePhone;
  final String storeEmoji;
  final List<OrderItem> items;
  final int menuAmount;
  final int deliveryFee;
  final String deliveryAddress;
  final String deliveryAddressDetail;
  final String paymentMethod; // CARD / EASY_PAY
  final OrderStatus status;
  final DateTime createdAt;
  final String? requestStore;
  final String? requestRider;
  final DateTime? estimatedArrivalAt;
  final bool reviewed;
  final String robotName;
  final int? remainingMeters;
  final String? menuSummary; // 주문 목록 응답의 "후라이드 외 2개" (목록에는 items가 없음)
  final String? requestNote; // 서버 요청사항 (가게·배달 요청을 합친 한 줄)
  final DateTime? estimatedReadyAt; // 조리 예상 완료 시각 (접수 때 서버가 계산)
  final String? cancelReason; // 거절·취소 사유
  final int discountAmount; // 쿠폰 할인 (DUDU-41)

  int get totalPrice => menuAmount + deliveryFee - discountAmount;

  String get itemSummary {
    if (items.isEmpty) return menuSummary ?? '';
    final first = items.first;
    final rest = items.length - 1;
    return rest > 0 ? '${first.menuName} 외 $rest개' : '${first.menuName} ${first.quantity}개';
  }

  String get paymentLabel => paymentMethod == 'CARD' ? '카드 결제' : '간편결제';

  Order copyWith({
    OrderStatus? status,
    bool? reviewed,
    DateTime? estimatedArrivalAt,
    int? remainingMeters,
    DateTime? estimatedReadyAt,
    String? cancelReason,
  }) =>
      Order(
        orderId: orderId,
        orderKey: orderKey,
        orderNo: orderNo,
        storeId: storeId,
        storeName: storeName,
        storePhone: storePhone,
        storeEmoji: storeEmoji,
        items: items,
        menuAmount: menuAmount,
        deliveryFee: deliveryFee,
        deliveryAddress: deliveryAddress,
        deliveryAddressDetail: deliveryAddressDetail,
        paymentMethod: paymentMethod,
        status: status ?? this.status,
        createdAt: createdAt,
        requestStore: requestStore,
        requestRider: requestRider,
        estimatedArrivalAt: estimatedArrivalAt ?? this.estimatedArrivalAt,
        reviewed: reviewed ?? this.reviewed,
        robotName: robotName,
        remainingMeters: remainingMeters ?? this.remainingMeters,
        menuSummary: menuSummary,
        requestNote: requestNote,
        estimatedReadyAt: estimatedReadyAt ?? this.estimatedReadyAt,
        cancelReason: cancelReason ?? this.cancelReason,
        discountAmount: discountAmount,
      );
}

class Review {
  const Review({
    required this.reviewId,
    required this.storeId,
    required this.storeName,
    required this.nickname,
    required this.rating,
    required this.body,
    required this.menuSummary,
    required this.createdAt,
    this.orderId,
    this.reply,
  });

  final int reviewId;
  final int storeId;
  final String storeName;
  final String nickname;
  final double rating;
  final String body;
  final String menuSummary;
  final DateTime createdAt;
  final int? orderId;
  final String? reply;
}

/// SSE order-status 이벤트 (DUDU-35)
class OrderStatusEvent {
  const OrderStatusEvent({
    required this.orderId,
    required this.status,
    this.cookingMinutes,
    this.estimatedReadyAt,
    this.reason,
  });

  final int orderId;
  final OrderStatus status;
  final int? cookingMinutes;
  final DateTime? estimatedReadyAt;
  final String? reason;
}

/// 카테고리 이름 → 임시 아이콘 (서버 카테고리에는 아이콘이 없음)
String categoryEmoji(String name) {
  const table = {
    '한식': '🍚', '중식': '🥟', '일식': '🍣', '치킨': '🍗', '피자': '🍕', '분식': '🍢',
    '카페': '☕', '디저트': '🍰', '패스트': '🍔', '버거': '🍔', '양식': '🍝', '족발': '🐷',
    '보쌈': '🐷', '고기': '🥩', '회': '🐟', '해산물': '🦐', '야식': '🌙', '도시락': '🍱',
    '아시안': '🍜', '찜': '🍲', '탕': '🍲', '샐러드': '🥗',
  };
  for (final entry in table.entries) {
    if (name.contains(entry.key)) return entry.value;
  }
  return '🍽️';
}

/// 알림센터 한 줄 (DUDU-93). Flutter의 Notification과 이름이 겹쳐서 AppNotification
/// 공통 발송 이후: 주문 말고도 리뷰 요청·쿠폰·타임딜 알림이 들어옴 (type + targetId)
class AppNotification {
  const AppNotification({
    required this.notificationId,
    this.type = 'ORDER',
    this.targetId,
    required this.orderId,
    required this.status,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
  });

  final int notificationId;
  final String type; // ORDER / REVIEW / COUPON / TIMEDEAL
  final int? targetId; // 누르면 갈 대상 번호 (주문·쿠폰 이벤트·타임딜)
  final int? orderId; // 주문 알림만 (그 외는 null)
  final String? status; // 주문 알림만: 알림 당시 주문 상태 (ACCEPTED 등)

  /// 누르면 갈 대상 번호 (예전 알림은 targetId 가 없어서 주문 번호)
  int get target => targetId ?? orderId ?? 0;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;

  AppNotification copyWith({bool? read}) => AppNotification(
        notificationId: notificationId,
        type: type,
        targetId: targetId,
        orderId: orderId,
        status: status,
        title: title,
        body: body,
        read: read ?? this.read,
        createdAt: createdAt,
      );
}

/// 알림 목록 한 페이지 + 안 읽은 개수
class NotificationPage {
  const NotificationPage({required this.items, required this.unreadCount, required this.hasNext});

  final List<AppNotification> items;
  final int unreadCount;
  final bool hasNext;
}

/// 선착순 쿠폰 이벤트 (홈 배너, DUDU-41). 진행 중이거나 곧 시작하는 것
class CouponEvent {
  const CouponEvent({
    required this.eventId,
    required this.name,
    required this.discountAmount,
    required this.minOrderAmount,
    required this.totalQuantity,
    required this.remaining,
    required this.issued,
    this.startsAt,
    this.endsAt,
    this.open = true,
    this.notifyRequested = false,
  });

  final int eventId;
  final String name;
  final int discountAmount;
  final int minOrderAmount;
  final int totalQuantity;
  final int remaining; // 남은 수량
  final bool issued; // 내가 이미 받았는지
  final DateTime? startsAt; // 받기 시작 시각
  final DateTime? endsAt; // 받기 끝 시각
  final bool open; // 지금 받을 수 있는 시간인지 (서버 시각 기준)
  final bool notifyRequested; // 오픈 알림을 신청했는지

  bool get soldOut => remaining <= 0;

  /// 아직 시작 전 (오픈 알림 신청 가능)
  bool get upcoming => !open && startsAt != null && DateTime.now().isBefore(endsAt ?? startsAt!);

  CouponEvent copyWith({int? remaining, bool? issued, bool? open, bool? notifyRequested}) => CouponEvent(
        eventId: eventId,
        name: name,
        discountAmount: discountAmount,
        minOrderAmount: minOrderAmount,
        totalQuantity: totalQuantity,
        remaining: remaining ?? this.remaining,
        issued: issued ?? this.issued,
        startsAt: startsAt,
        endsAt: endsAt,
        open: open ?? this.open,
        notifyRequested: notifyRequested ?? this.notifyRequested,
      );
}

/// 내 쿠폰함의 쿠폰 1장 (DUDU-41)
class MyCoupon {
  const MyCoupon({
    required this.couponId,
    required this.name,
    required this.discountAmount,
    required this.minOrderAmount,
    required this.status,
    required this.expiresAt,
    required this.usable,
  });

  final int couponId;
  final String name;
  final int discountAmount;
  final int minOrderAmount;
  final String status; // ISSUED / USED
  final DateTime expiresAt;
  final bool usable; // 지금 쓸 수 있는지 (서버 기준: 안 썼고 만료 전)

  bool get used => status == 'USED';

  /// 이 주문 금액(메뉴 금액)에 쓸 수 있는지
  bool canApply(int menuAmount) => usable && menuAmount >= minOrderAmount;

  /// 실제 할인액 (메뉴 금액을 넘지 않음, 서버와 같은 규칙)
  int discountFor(int menuAmount) => discountAmount < menuAmount ? discountAmount : menuAmount;
}

/// 가게·메뉴 검색 결과 (DUDU-40)
class StoreSearchResult {
  const StoreSearchResult({required this.stores, required this.matchedMenus, this.correctedQuery});

  final List<Store> stores;
  final Map<int, List<String>> matchedMenus; // 가게 ID → 검색어와 일치한 메뉴 이름
  final String? correctedQuery; // 오타를 고쳐서 다시 찾았으면 고친 검색어 (예: 치킹 → 치킨)
}

/// 타임딜 선착순 반값 (DUDU-113). 남은 수량은 서버가 알려 주지 않음 (마감 여부만)
class TimeDeal {
  const TimeDeal({
    required this.dealId,
    required this.brandKeyword,
    required this.menuKeyword,
    required this.discountPercent,
    required this.status,
    this.startsAt,
    this.endsAt,
  });

  final int dealId;
  final String brandKeyword; // 예: BBQ
  final String menuKeyword; // 예: 황금올리브
  final int discountPercent; // 50 = 반값
  final String status; // WAITING(시작 전) / OPEN(진행 중) / SOLD_OUT(마감)
  final DateTime? startsAt;
  final DateTime? endsAt;

  bool get isOpen => status == 'OPEN';
  bool get soldOut => status == 'SOLD_OUT';

  /// 타임딜 메뉴인지 (서버와 같은 규칙: 공백·기호(™ 등) 빼고 대문자로 바꿔서 이름이 같아야 함)
  /// 포함이 아니라 같음 → 키워드가 "황금올리브치킨"이면 "황금올리브치킨™양념"은 대상 아님
  bool matchesMenu(Menu menu) => _normalize(menu.menuName) == _normalize(menuKeyword);

  /// 메뉴 1개 할인액 (서버와 같은 규칙: 10원 단위 버림)
  int discountOf(int price) => price * discountPercent ~/ 100 ~/ 10 * 10;

  static String _normalize(String value) => value.replaceAll(RegExp(r'[^0-9A-Za-z가-힣]'), '').toUpperCase();
}

/// 시연 "1,000명 동시 접속" 진행 상황 (서버 DemoRushStatus, 값은 전부 서버 실제 값)
class DemoRushStatus {
  const DemoRushStatus({
    required this.eventId,
    required this.total,
    required this.arrived,
    required this.processed,
    required this.issued,
    required this.soldOut,
    required this.remaining,
    required this.done,
  });

  final int eventId;
  final int total; // 가상 사용자 수 (999)
  final int arrived; // 지금까지 도착한 요청
  final int processed; // Redis Lua 판정이 끝난 요청
  final int issued; // 가상 사용자 중 받은 수
  final int soldOut; // 가상 사용자 중 마감으로 못 받은 수
  final int? remaining; // 지금 남은 쿠폰 (Redis 재고)
  final bool done;

  /// 아직 판정을 기다리는 요청 (도착 안 한 것 포함)
  int get waiting => (total - processed).clamp(0, total);
}

/// 선착순 쿠폰 대기열에서 내 상태 (서버 Redis 줄 기준 실제 값)
class CouponQueueStatus {
  const CouponQueueStatus({
    required this.eventId,
    required this.status,
    required this.position,
    required this.waiting,
    this.result,
    this.message,
  });

  final int eventId;
  final String status; // WAITING: 줄 서는 중 / DONE: 처리 끝
  final int position; // 나의 대기 순서 (1부터). 꺼내져서 처리 중이면 0
  final int waiting; // 지금 줄에 서 있는 전체 인원
  final String? result; // DONE: ISSUED 또는 실패 코드 (COUPON_SOLD_OUT, COUPON_ALREADY_ISSUED …)
  final String? message; // DONE: 안내 문구

  bool get done => status == 'DONE';
  bool get issued => result == 'ISSUED';
}
