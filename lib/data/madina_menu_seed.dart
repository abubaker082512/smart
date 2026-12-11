import '../models/pos_models.dart';

class MadinaMenuData {
  static const catBreakfast = 'madina-cat-breakfast';
  static const catDaal = 'madina-cat-daal';
  static const catRice = 'madina-cat-rice';
  static const catKarahi = 'madina-cat-karahi';
  static const catSpecials = 'madina-cat-specials';

  static List<Category> categories(DateTime now) => [
        Category(
          id: catBreakfast,
          name: 'Breakfast, Roti & Tea',
          nameUr: 'ناشتہ، روٹی اور چائے',
          sortOrder: 1,
          updatedAt: now,
        ),
        Category(
          id: catDaal,
          name: 'Daal, Chana & Sabzi',
          nameUr: 'دال، چنا اور سبزی',
          sortOrder: 2,
          updatedAt: now,
        ),
        Category(
          id: catRice,
          name: 'Rice, Biryani & Pulao',
          nameUr: 'چاول، بریانی اور پلاؤ',
          sortOrder: 3,
          updatedAt: now,
        ),
        Category(
          id: catKarahi,
          name: 'Karahi, Handi & Chinese',
          nameUr: 'کڑاہی، ہانڈی اور چائنیز',
          sortOrder: 4,
          updatedAt: now,
        ),
        Category(
          id: catSpecials,
          name: 'Daily Specials (Mon-Sat)',
          nameUr: 'روزانہ سپیشل (پیر تا ہفتہ)',
          sortOrder: 5,
          updatedAt: now,
        ),
      ];

  static MenuItem _item(
    String id,
    String catId,
    String name,
    String nameUr,
    int price,
    DateTime now, {
    List<(String vId, String vName, String vUr, int vPrice)> variants = const [],
  }) {
    return MenuItem(
      id: id,
      categoryId: catId,
      name: name,
      nameUr: nameUr,
      basePricePkr: price,
      updatedAt: now,
      variants: variants
          .map((v) => ItemVariant(
                id: v.$1,
                menuItemId: id,
                name: v.$2,
                nameUr: v.$3,
                pricePkr: v.$4,
                updatedAt: now,
              ))
          .toList(),
    );
  }

  static List<MenuItem> items(DateTime now) => [
        // 1. Breakfast, Roti & Tea
        _item('m-anda-tamatar', catBreakfast, 'Anda Tamatar', 'انڈہ ٹماٹر', 200, now),
        _item('m-chicken-sandwich', catBreakfast, 'Chicken Sandwich', 'چکن سینڈوچ', 200, now),
        _item('m-egg-sandwich', catBreakfast, 'Egg Sandwich', 'ایگ سینڈوچ', 130, now),
        _item('m-raita-salad', catBreakfast, 'Raita / Salad', 'رائتہ / سلاد', 80, now),
        _item('m-roti', catBreakfast, 'Roti', 'روٹی', 25, now),
        _item('m-chai-special', catBreakfast, 'Chai Special', 'چائے سپیشل', 90, now),
        _item('m-chai-gur', catBreakfast, 'Chai Gur Wali', 'چائے گڑ والی', 100, now),

        // 2. Daal, Chana & Sabzi
        _item('m-shahi-daal', catDaal, 'Shahi Daal', 'شاہی دال', 280, now),
        _item('m-karahi-plate', catDaal, 'Chicken Karahi Plate', 'چکن کڑاہی پلیٹ', 380, now),
        _item('m-daal-chana', catDaal, 'Daal Chana', 'دال چنا', 200, now),
        _item('m-daal-maash', catDaal, 'Daal Chana / Maash', 'دال چنا / ماش', 200, now),
        _item('m-murgh-chana', catDaal, 'Murgh Chana', 'مرغ چنے', 350, now),
        _item('m-anda-chana', catDaal, 'Anda Chana', 'انڈہ چنے', 260, now),
        _item('m-sabzi', catDaal, 'Sabzi', 'سبزی', 200, now),

        // 3. Rice, Biryani & Pulao
        _item('m-chicken-qorma', catRice, 'Chicken Qorma', 'چکن قورمہ', 380, now),
        _item('m-egg-fried-rice', catRice, 'Egg Fried Rice', 'ایگ فرائیڈ رائس', 280, now),
        _item('m-veg-fried-rice', catRice, 'Vegetable Fried Rice', 'ویجیٹیبل فرائیڈ رائس', 280, now),
        _item('m-daal-chawal', catRice, 'Daal Chawal', 'دال چاول', 230, now),
        _item(
          'm-chicken-biryani',
          catRice,
          'Chicken Biryani',
          'چکن بریانی',
          280,
          now,
          variants: [
            ('v-cb-half', 'Half', 'ہاف', 280),
            ('v-cb-full', 'Full', 'فل', 380),
          ],
        ),
        _item(
          'm-chicken-pulao',
          catRice,
          'Chicken Pulao',
          'چکن پلاؤ',
          280,
          now,
          variants: [
            ('v-cp-half', 'Half', 'ہاف', 280),
            ('v-cp-full', 'Full', 'فل', 380),
          ],
        ),
        _item(
          'm-chana-biryani',
          catRice,
          'Chana Biryani',
          'چنا بریانی',
          170,
          now,
          variants: [
            ('v-chb-half', 'Half', 'ہاف', 170),
            ('v-chb-full', 'Full', 'فل', 250),
          ],
        ),
        _item(
          'm-chana-pulao',
          catRice,
          'Chana Pulao',
          'چنا پلاؤ',
          200,
          now,
          variants: [
            ('v-chp-half-170', 'Half (Tue)', 'ہاف (منگل)', 170),
            ('v-chp-half', 'Half', 'ہاف', 200),
            ('v-chp-full-250', 'Full (Tue)', 'فل (منگل)', 250),
            ('v-chp-full', 'Full', 'فل', 300),
          ],
        ),
        _item(
          'm-zarda',
          catRice,
          'Zarda (Fri)',
          'زردہ (جمعہ)',
          170,
          now,
          variants: [
            ('v-zar-half', 'Half', 'ہاف', 170),
            ('v-zar-full', 'Full', 'فل', 250),
          ],
        ),

        // 4. Karahi, Handi & Chinese
        _item('m-karahi-full', catKarahi, 'Chicken Karahi Full', 'چکن کڑاہی فل', 2100, now),
        _item('m-karahi-half', catKarahi, 'Chicken Karahi Half', 'چکن کڑاہی ہاف', 1100, now),
        _item('m-jalfrezi', catKarahi, 'Chicken Jalfrezi / Ginger', 'چکن جلفریزی / جنجر', 450, now),
        _item('m-boneless-handi', catKarahi, 'Chicken Boneless Handi', 'چکن بون لیس ہانڈی', 800, now),
        _item('m-chilli-dry', catKarahi, 'Chicken Chilli Dry', 'چکن چلی ڈرائی', 480, now),
        _item('m-boneless-achar', catKarahi, 'Chicken Boneless / Achar', 'چکن بون لیس / اچار', 480, now),
        _item('m-shashlik', catKarahi, 'Chicken Shashlik', 'چکن شاشلک', 480, now),

        // 5. Daily Specials (Mon-Sat)
        _item('m-aloo-qeema', catSpecials, 'Aloo Qeema (Mon/Fri)', 'آلو قیمہ (پیر/جمعہ)', 400, now),
        _item('m-chicken-fried-rice', catSpecials, 'Chicken Fried Rice (Mon/Thu/Fri)', 'چکن فرائیڈ رائس', 380, now),
        _item('m-lobia', catSpecials, 'Lobia (Mon)', 'لوبیا (پیر)', 200, now),
        _item('m-lobia-chana', catSpecials, 'Lobia Chana / Maash (Mon/Tue/Thu)', 'لوبیا چنا / ماش', 200, now),
        _item('m-kali-masoor', catSpecials, 'Kali Masoor Daal (Tue)', 'کالی مسور دال (منگل)', 200, now),
        _item('m-kari-pakora', catSpecials, 'Kari Pakora (Tue/Wed)', 'کڑی پکوڑہ (منگل/بدھ)', 300, now),
        _item('m-chicken-kaleji', catSpecials, 'Chicken Kaleji (Wed)', 'چکن کلیجی (بدھ)', 380, now),
        _item('m-aloo-gosht', catSpecials, 'Aloo Gosht (Thu)', 'آلو گوشت (جمعرات)', 400, now),
        _item('m-pota-kaleji', catSpecials, 'Pota Kaleji (Sat)', 'پوٹا کلیجی (ہفتہ)', 280, now),
        _item('m-daal-kaddu', catSpecials, 'Daal Kaddu (Sat)', 'دال کدو (ہفتہ)', 200, now),
      ];
}
