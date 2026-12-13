/// 홈 카테고리 그림 (assets/images/category)
///
/// 서버 카테고리 이름(store_category.category_name)에 맞는 그림 파일을 고른다.
/// 이름에 키워드가 들어 있는지로 찾아서 "돈까스·회"처럼 묶인 이름도 맞게 찾는다.
/// 맞는 그림이 없으면 null → 화면에서 이모지로 대신 보여 준다.
String? categoryImage(String name) {
  const table = {
    '치킨': 'chicken',
    '분식': 'bunsik',
    '돈까스': 'donkatsu',
    '찜': 'stew',
    '패스트': 'burger',
    '한식': 'korean',
    '중식': 'chinese',
    '족발': 'jokbal',
    '양식': 'pasta',
    '피자': 'pizza',
    '고기': 'meat',
    '카페': 'cafe',
    '도시락': 'dosirak',
    '아시안': 'asian',
  };
  for (final entry in table.entries) {
    if (name.contains(entry.key)) return 'assets/images/category/${entry.value}.png';
  }
  return null;
}
