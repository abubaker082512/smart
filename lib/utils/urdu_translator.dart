/// Converts English menu/category/variant names to Urdu when an explicit
/// Urdu name ([explicitUrdu]) has not been entered.
String toUrduMenuText(String english, [String? explicitUrdu]) {
  final trimmedUr = (explicitUrdu ?? '').trim();
  if (trimmedUr.isNotEmpty) return trimmedUr;

  final clean = english.trim();
  if (clean.isEmpty) return '';

  // If already contains Arabic/Urdu script, return as-is.
  if (RegExp(r'[\u0600-\u06FF]').hasMatch(clean)) return clean;

  final tokens = clean.split(RegExp(r'\s+'));
  final out = <String>[];
  for (final token in tokens) {
    final lower = token.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (lower.isEmpty) {
      out.add(token);
      continue;
    }
    final dictHit = _urduWordDict[lower];
    if (dictHit != null) {
      out.add(dictHit);
    } else if (RegExp(r'^\d+[a-z]*$').hasMatch(lower)) {
      out.add(token);
    } else {
      out.add(_transliterateWord(lower));
    }
  }
  return out.join(' ');
}

const Map<String, String> _urduWordDict = {
  // Categories & Mains
  'burger': 'برگر',
  'burgers': 'برگرز',
  'zinger': 'زنگر',
  'beef': 'بیف',
  'smash': 'سمیش',
  'chicken': 'چکن',
  'mutton': 'مٹن',
  'shawarma': 'شوارما',
  'roll': 'رول',
  'rolls': 'رولز',
  'paratha': 'پراٹھا',
  'fries': 'فرائز',
  'masala': 'مصالحہ',
  'sides': 'سائیڈز',
  'side': 'سائیڈ',
  'drink': 'ڈرنک',
  'drinks': 'مشروبات',
  'cold': 'کولڈ',
  'water': 'پانی',
  'mineral': 'منرل',
  'tea': 'چائے',
  'chai': 'چائے',
  'coffee': 'کافی',
  'lassi': 'لسی',
  'juice': 'جوس',
  'shake': 'شیک',
  'shakes': 'شیکس',
  'bbq': 'بی بی کیو',
  'fast': 'فاسٹ',
  'food': 'فوڈ',
  'breakfast': 'ناشتہ',
  'nashta': 'ناشتہ',
  'dessert': 'میٹھا',
  'desserts': 'میٹھے',
  'beverage': 'مشروب',
  'beverages': 'مشروبات',
  'platter': 'پلیٹر',
  'platters': 'پلیٹرز',
  'chinese': 'چائنیز',
  'rice': 'چاول',
  'soups': 'سوپس',
  'snacks': 'سنیکس',
  // Pakistani Dishes
  'daal': 'دال',
  'dal': 'دال',
  'maash': 'ماش',
  'mash': 'ماش',
  'chana': 'چنا',
  'channa': 'چنا',
  'roti': 'روٹی',
  'naan': 'نان',
  'nan': 'نان',
  'kulcha': 'کلچہ',
  'biryani': 'بریانی',
  'pulao': 'پلاؤ',
  'karahi': 'کڑاہی',
  'handi': 'ہانڈی',
  'tikka': 'تکہ',
  'kabab': 'کباب',
  'kebab': 'کباب',
  'seekh': 'سیخ',
  'boti': 'بوٹی',
  'malai': 'ملائی',
  'nihari': 'نہاری',
  'haleem': 'حلیم',
  'qorma': 'قورمہ',
  'korma': 'قورمہ',
  'paye': 'پائے',
  'keema': 'قیمہ',
  'qeema': 'قیمہ',
  'sabzi': 'سبزی',
  'aloo': 'آلو',
  'palak': 'پالک',
  'paneer': 'پنیر',
  'raita': 'رائتہ',
  'salad': 'سلاد',
  'soup': 'سوپ',
  'pizza': 'پیزا',
  'sandwich': 'سینڈوچ',
  'pasta': 'پاستا',
  'nuggets': 'نگٹس',
  'wings': 'ونگز',
  'broast': 'بروسٹ',
  'fried': 'فرائیڈ',
  'grilled': 'گرلڈ',
  'club': 'کلب',
  'sweet': 'میٹھا',
  'kheer': 'کھیر',
  'halwa': 'حلوہ',
  // Modifiers & Variants
  'single': 'سنگل',
  'double': 'ڈبل',
  'triple': 'ٹرپل',
  'regular': 'ریگولر',
  'small': 'سمال',
  'medium': 'میڈیم',
  'large': 'لارج',
  'half': 'ہاف',
  'full': 'فل',
  'quarter': 'کوارٹر',
  'plate': 'پلیٹ',
  'piece': 'پیس',
  'pcs': 'پیس',
  'pc': 'پیس',
  'special': 'سپیشل',
  'cheese': 'چیز',
  'extra': 'ایکسٹرا',
  'spicy': 'سپائسی',
  'plain': 'سادہ',
  'garlic': 'گارلک',
  'mayo': 'مایو',
  'sauce': 'ساس',
  'deal': 'ڈیل',
  'combo': 'کومبو',
  'family': 'فیملی',
  'box': 'باکس',
  'and': 'اور',
  'with': 'کے ساتھ',
};

String _transliterateWord(String word) {
  final sb = StringBuffer();
  int i = 0;
  while (i < word.length) {
    final two = i + 1 < word.length ? word.substring(i, i + 2) : '';
    if (_digraphs.containsKey(two)) {
      sb.write(_digraphs[two]);
      i += 2;
      continue;
    }
    final ch = word[i];
    if (i == 0 && (ch == 'a' || ch == 'e' || ch == 'i' || ch == 'o' || ch == 'u')) {
      sb.write(ch == 'a' ? 'ا' : (ch == 'u' || ch == 'o' ? 'او' : 'ای'));
      i++;
      continue;
    }
    sb.write(_singleChars[ch] ?? '');
    i++;
  }
  return sb.toString();
}

const Map<String, String> _digraphs = {
  'sh': 'ش',
  'ch': 'چ',
  'kh': 'خ',
  'gh': 'غ',
  'th': 'تھ',
  'ph': 'ف',
  'bh': 'بھ',
  'dh': 'دھ',
  'jh': 'جھ',
  'oo': 'و',
  'ee': 'ی',
  'aa': 'ا',
  'ai': 'ے',
  'ay': 'ے',
  'au': 'و',
  'ou': 'و',
};

const Map<String, String> _singleChars = {
  'a': 'ا',
  'b': 'ب',
  'c': 'ک',
  'd': 'ڈ',
  'e': 'ی',
  'f': 'ف',
  'g': 'گ',
  'h': 'ہ',
  'i': 'ی',
  'j': 'ج',
  'k': 'ک',
  'l': 'ل',
  'm': 'م',
  'n': 'ن',
  'o': 'و',
  'p': 'پ',
  'q': 'ق',
  'r': 'ر',
  's': 'س',
  't': 'ٹ',
  'u': 'و',
  'v': 'و',
  'w': 'و',
  'x': 'کس',
  'y': 'ی',
  'z': 'ز',
};
