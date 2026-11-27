/// 앱에서 쓰는 데이터 모델
/// 필드 이름은 DB 컬럼(store, menu, orders …)과 API(camelCase) 기준으로 맞춤.
library;

class User {
  const User({required this.userId, required this.email, required this.nickname, this.phone});

  final int userId;
  final String email;
  final String nickname;
  final String? phone;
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
  });

  final int storeId;
  final int categoryId;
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
    this.isDefault = false,
  });

  final int addressId;
  final String label; // 집 / 회사 / 기타
  final String address;
  final String addressDetail;
  final String? jibun;
  final bool isDefault;

  String get oneLine => '$address · $addressDetail';

  Address copyWith({bool? isDefault, String? label, String? addressDetail}) => Address(
        addressId: addressId,
        label: label ?? this.label,
        address: address,
        addressDetail: addressDetail ?? this.addressDetail,
        jibun: jibun,
        isDefault: isDefault ?? this.isDefault,
      );
}

/// 주소 검색 결과
class AddressSearchResult {
  const AddressSearchResult({required this.roadAddress, required this.buildingName, required this.zipCode, required this.jibun});

  final String roadAddress;
  final String buildingName;
  final String zipCode;
  final String jibun;
}

class CartItem {
  const CartItem({required this.menu, required this.quantity});

  final Menu menu;
  final int quantity;

  /// 옵션이 생기면 "메뉴ID:정렬된옵션ID" 형태로 확장
  String get cartItemId => 'm${menu.menuId}';
  int get itemAmount => (menu.price ?? 0) * quantity;

  CartItem copyWith({int? quantity}) => CartItem(menu: menu, quantity: quantity ?? this.quantity);
}

/// 주문 상태 (DUDU-8 합의안 초안 기준)
enum OrderStatus {
  pending, // 접수 대기 (화면: 결제완료)
  accepted, // 접수
  cooking, // 조리 중
  delivering, // 배달 중 (로봇 출발)
  arrived, // 로봇 도착
  delivered, // 배달 완료
  canceled, // 고객 취소
  rejected; // 점주 거절

  /// 화면의 5단계 진행 표시 위치 (결제완료·접수·조리 중·배달 중·도착)
  int get step => switch (this) {
        OrderStatus.pending => 0,
        OrderStatus.accepted => 1,
        OrderStatus.cooking => 2,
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

const orderSteps = ['결제완료', '접수', '조리 중', '배달 중', '도착'];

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
    this.robotName = '띱로봇 #A-07',
    this.remainingMeters,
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

  int get totalPrice => menuAmount + deliveryFee;

  String get itemSummary {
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
