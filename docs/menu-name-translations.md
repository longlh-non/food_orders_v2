# Menu names in 10 languages

**Status (2027-01-01): the owner answered the questions below and with them confirmed the English ingredients. The other 8 languages are agent drafts that no fluent speaker has checked (unverified).**

32 names: the 25 dishes and drinks and 5 toppings of the starting menu (`backend/lib/database.dart`), plus the 2 toppings the owner decided on 2026-12-31. **The live menu was not seen.** If it has other names, add them: run this on the server and compare.

```bash
cd / && sudo -u '#10001' sqlite3 -readonly /var/lib/food-orders/data/orders.db "SELECT name FROM menu_items UNION SELECT name FROM toppings"
```

That is for the Docker setup. Without Docker the user is `food-orders` and the file is `/var/lib/food-orders/orders.db`.

Each translation belongs to the exact Vietnamese name. If a name changes, even by one accent, the dish shows in Vietnamese until its translation is entered under the new name.

## Ingredient warning

A wrong word can hide pork, egg or beef from someone with an allergy or a religious diet. The English ingredients follow the owner's answers. **The other languages need a fluent reader.** Until then they are unverified.

## The owner's answers (2027-01-01)

| Vietnamese | Owner's answer | In English |
|---|---|---|
| Chả | Pork | Pork roll |
| Thịt, Xôi thịt, Thêm thịt | Pork | Pork |
| Ruốc | Pork | Pork floss |
| Xúc xích | Pork | Pork sausage |
| Lạp xưởng | Pork | Chinese pork sausage |
| Lạp xưởng nướng đá | Chinese sausage | Grilled Chinese pork sausage: "grilled" stays, to tell it from "Lạp xưởng" |
| Trứng ốp, trứng rán, trứng tráng | Fried egg, omelette, omelette | The same |
| Trứng chần | Yes, poached in water | Poached egg |
| Trứng ngải cứu | Yes, mugwort | Egg with mugwort |
| Ngải cứu, cải (in "Thêm rau") | Yes | Mugwort, mustard greens |
| Mì tôm | Instant noodles | Instant noodles |
| Nước đóng chai | Yes, a bottled drink | Bottled drink |
| Lavie thêm khoáng | Still water | Lavie still water with extra minerals |
| Trà quất, trà chanh | Lime | Kumquat tea, lime tea |
| Đen | Coffee | Vietnamese black coffee |
| Nâu (Cà phê sữa) | Condensed milk | Vietnamese coffee with condensed milk |
| Bò húc | Yes, Red Bull | Red Bull |

**Not answered:** whether the soup powder of "Mì tôm" contains shrimp. The names don't say; staff should be able to tell a customer who asks.

**For a fluent reader**, the words the agent is least sure of:

- Lao: ໝູຍໍ (chả), ຊາສົ້ມຈີດ (kumquat tea), ນົມຂຸ້ນ (condensed milk), ຜັກກາດ (cải), ໃບໂກດຈຸລາລຳພາ (mugwort), and the egg styles.
- Chinese: 越式猪肉火腿 (chả), 摊鸡蛋 (trứng rán, trứng tráng).
- Japanese: 豚でんぶ (ruốc), よもぎ入り焼き卵 (trứng ngải cứu).
- Korean: 보푸라기 (ruốc).
- Russian: "сушёная свинина" (ruốc).

The vegetable topping is long on purpose: its Vietnamese name lists the vegetables.

## English, German, Spanish

| vi | en | de | es |
|---|---|---|---|
| Xôi thịt | Sticky rice with pork | Klebreis mit Schweinefleisch | Arroz glutinoso con cerdo |
| Xôi chả | Sticky rice with pork roll | Klebreis mit Schweinefleischwurst | Arroz glutinoso con embutido de cerdo |
| Xôi ruốc | Sticky rice with pork floss | Klebreis mit Schweinefleischflocken | Arroz glutinoso con hebras de cerdo |
| Xôi trứng ốp | Sticky rice with fried egg | Klebreis mit Spiegelei | Arroz glutinoso con huevo frito |
| Xôi trứng rán | Sticky rice with omelette | Klebreis mit Omelett | Arroz glutinoso con tortilla francesa |
| Xôi xúc xích | Sticky rice with pork sausage | Klebreis mit Schweinswürstchen | Arroz glutinoso con salchicha de cerdo |
| Mì tôm trứng chần | Instant noodles with poached egg | Instantnudeln mit pochiertem Ei | Fideos instantáneos con huevo escalfado |
| Mì tôm trứng ốp | Instant noodles with fried egg | Instantnudeln mit Spiegelei | Fideos instantáneos con huevo frito |
| Mì tôm bò | Instant noodles with beef | Instantnudeln mit Rindfleisch | Fideos instantáneos con ternera |
| Trứng ngải cứu | Egg with mugwort | Ei mit Beifuß | Huevo con artemisa |
| Lạp xưởng nướng đá | Grilled Chinese pork sausage | Gegrillte chinesische Schweinswurst | Salchicha china de cerdo a la parrilla |
| Chả | Pork roll | Schweinefleischwurst | Embutido de cerdo |
| Thịt | Pork | Schweinefleisch | Cerdo |
| Trứng tráng | Omelette | Omelett | Tortilla francesa |
| Xúc xích | Pork sausage | Schweinswürstchen | Salchicha de cerdo |
| Lạp xưởng | Chinese pork sausage | Chinesische Schweinswurst | Salchicha china de cerdo |
| Trà đá | Iced tea | Eistee | Té helado |
| Nước đóng chai | Bottled drink | Getränk in der Flasche | Bebida embotellada |
| Lavie | Lavie | Lavie | Lavie |
| Lavie thêm khoáng | Lavie still water with extra minerals | Lavie stilles Wasser mit extra Mineralien | Lavie agua sin gas con minerales extra |
| Bò húc | Red Bull | Red Bull | Red Bull |
| Trà chanh | Lime tea | Limettentee | Té con lima |
| Trà quất | Kumquat tea | Kumquat-Tee | Té con kumquat |
| Đen | Vietnamese black coffee | Vietnamesischer schwarzer Kaffee | Café solo vietnamita |
| Nâu (Cà phê sữa) | Vietnamese coffee with condensed milk | Vietnamesischer Kaffee mit Kondensmilch | Café vietnamita con leche condensada |
| Thêm chả | Extra pork roll | Extra Schweinefleischwurst | Extra de embutido de cerdo |
| Thêm thịt | Extra pork | Extra Schweinefleisch | Extra de cerdo |
| Thêm trứng tráng | Extra omelette | Extra Omelett | Extra de tortilla francesa |
| Thêm xúc xích | Extra pork sausage | Extra Schweinswürstchen | Extra de salchicha de cerdo |
| Thêm lạp xưởng | Extra Chinese pork sausage | Extra chinesische Schweinswurst | Extra de salchicha china de cerdo |
| Thêm trứng chần | Extra poached egg | Extra pochiertes Ei | Extra de huevo escalfado |
| Thêm rau (giá, cải, ngải cứu, ...) | Extra greens (bean sprouts, mustard greens, mugwort, ...) | Extra Gemüse (Sojasprossen, Senfkohl, Beifuß, ...) | Extra de verduras (brotes de soja, mostaza china, artemisa, ...) |

## French, Russian, Lao

| vi | fr | ru | lo |
|---|---|---|---|
| Xôi thịt | Riz gluant au porc | Клейкий рис со свининой | ເຂົ້າໜຽວໝູ |
| Xôi chả | Riz gluant au pâté de porc | Клейкий рис со свиным рулетом | ເຂົ້າໜຽວໝູຍໍ |
| Xôi ruốc | Riz gluant au porc effiloché séché | Клейкий рис с сушёной свининой | ເຂົ້າໜຽວໝູຝອຍ |
| Xôi trứng ốp | Riz gluant à l'œuf au plat | Клейкий рис с яичницей-глазуньей | ເຂົ້າໜຽວໄຂ່ດາວ |
| Xôi trứng rán | Riz gluant à l'omelette | Клейкий рис с омлетом | ເຂົ້າໜຽວໄຂ່ຈືນ |
| Xôi xúc xích | Riz gluant à la saucisse de porc | Клейкий рис со свиной сосиской | ເຂົ້າໜຽວໄສ້ກອກໝູ |
| Mì tôm trứng chần | Nouilles instantanées à l'œuf poché | Лапша быстрого приготовления с яйцом пашот | ໝີ່ສຳເລັດຮູບໄຂ່ດາວນ້ຳ |
| Mì tôm trứng ốp | Nouilles instantanées à l'œuf au plat | Лапша быстрого приготовления с глазуньей | ໝີ່ສຳເລັດຮູບໄຂ່ດາວ |
| Mì tôm bò | Nouilles instantanées au bœuf | Лапша быстрого приготовления с говядиной | ໝີ່ສຳເລັດຮູບຊີ້ນງົວ |
| Trứng ngải cứu | Œuf à l'armoise | Яйцо с полынью | ໄຂ່ໃສ່ໃບໂກດຈຸລາລຳພາ |
| Lạp xưởng nướng đá | Saucisse chinoise de porc grillée | Китайская свиная колбаска на гриле | ກຸນຊຽງໝູຍ່າງ |
| Chả | Pâté de porc | Свиной рулет | ໝູຍໍ |
| Thịt | Porc | Свинина | ໝູ |
| Trứng tráng | Omelette | Омлет | ໄຂ່ຈືນ |
| Xúc xích | Saucisse de porc | Свиная сосиска | ໄສ້ກອກໝູ |
| Lạp xưởng | Saucisse chinoise de porc | Китайская свиная колбаска | ກຸນຊຽງໝູ |
| Trà đá | Thé glacé | Чай со льдом | ຊາເຢັນ |
| Nước đóng chai | Boisson en bouteille | Напиток в бутылке | ເຄື່ອງດື່ມຂວດ |
| Lavie | Lavie | Lavie | Lavie |
| Lavie thêm khoáng | Lavie eau plate enrichie en minéraux | Lavie, вода без газа с минералами | Lavie ນ້ຳດື່ມບໍ່ມີແກັສເພີ່ມແຮ່ທາດ |
| Bò húc | Red Bull | Red Bull | Red Bull |
| Trà chanh | Thé au citron vert | Чай с лаймом | ຊາໝາກນາວ |
| Trà quất | Thé au kumquat | Чай с кумкватом | ຊາສົ້ມຈີດ |
| Đen | Café noir vietnamien | Вьетнамский чёрный кофе | ກາເຟດຳຫວຽດນາມ |
| Nâu (Cà phê sữa) | Café vietnamien au lait concentré | Вьетнамский кофе со сгущённым молоком | ກາເຟຫວຽດນາມໃສ່ນົມຂຸ້ນ |
| Thêm chả | Supplément pâté de porc | Добавка: свиной рулет | ເພີ່ມໝູຍໍ |
| Thêm thịt | Supplément porc | Добавка: свинина | ເພີ່ມໝູ |
| Thêm trứng tráng | Supplément omelette | Добавка: омлет | ເພີ່ມໄຂ່ຈືນ |
| Thêm xúc xích | Supplément saucisse de porc | Добавка: свиная сосиска | ເພີ່ມໄສ້ກອກໝູ |
| Thêm lạp xưởng | Supplément saucisse chinoise de porc | Добавка: китайская свиная колбаска | ເພີ່ມກຸນຊຽງໝູ |
| Thêm trứng chần | Supplément œuf poché | Добавка: яйцо пашот | ເພີ່ມໄຂ່ດາວນ້ຳ |
| Thêm rau (giá, cải, ngải cứu, ...) | Supplément légumes (pousses de soja, moutarde chinoise, armoise, ...) | Добавка: зелень (ростки фасоли, листовая горчица, полынь, ...) | ເພີ່ມຜັກ (ຖົ່ວງອກ, ຜັກກາດ, ໃບໂກດຈຸລາລຳພາ, ...) |

## Japanese, Chinese (simplified), Korean

| vi | ja | zh | ko |
|---|---|---|---|
| Xôi thịt | 豚肉のせおこわ | 猪肉糯米饭 | 돼지고기 찹쌀밥 |
| Xôi chả | ベトナム豚ハムのせおこわ | 越式猪肉火腿糯米饭 | 베트남 돼지고기햄 찹쌀밥 |
| Xôi ruốc | 豚でんぶのせおこわ | 猪肉松糯米饭 | 말린 돼지고기 보푸라기 찹쌀밥 |
| Xôi trứng ốp | 目玉焼きのせおこわ | 煎蛋糯米饭 | 달걀프라이 찹쌀밥 |
| Xôi trứng rán | 薄焼き卵のせおこわ | 摊鸡蛋糯米饭 | 오믈렛 찹쌀밥 |
| Xôi xúc xích | ポークソーセージのせおこわ | 猪肉香肠糯米饭 | 돼지고기 소시지 찹쌀밥 |
| Mì tôm trứng chần | ポーチドエッグ入り即席麺 | 水煮荷包蛋方便面 | 수란 라면 |
| Mì tôm trứng ốp | 目玉焼きのせ即席麺 | 煎蛋方便面 | 달걀프라이 라면 |
| Mì tôm bò | 牛肉入り即席麺 | 牛肉方便面 | 소고기 라면 |
| Trứng ngải cứu | よもぎ入り焼き卵 | 艾草煎蛋 | 쑥 달걀부침 |
| Lạp xưởng nướng đá | 豚の腸詰グリル | 烤猪肉腊肠 | 구운 중국식 돼지고기 소시지 |
| Chả | ベトナム豚ハム | 越式猪肉火腿 | 베트남 돼지고기햄 |
| Thịt | 豚肉 | 猪肉 | 돼지고기 |
| Trứng tráng | 薄焼き卵 | 摊鸡蛋 | 오믈렛 |
| Xúc xích | ポークソーセージ | 猪肉香肠 | 돼지고기 소시지 |
| Lạp xưởng | 豚の腸詰 | 猪肉腊肠 | 중국식 돼지고기 소시지 |
| Trà đá | アイスティー | 冰茶 | 아이스티 |
| Nước đóng chai | ボトル飲料 | 瓶装饮料 | 병음료 |
| Lavie | Lavie | Lavie | Lavie |
| Lavie thêm khoáng | Lavie 炭酸なしの水（ミネラル添加） | Lavie 无气饮用水（加矿物质） | Lavie 탄산 없는 물 (미네랄 첨가) |
| Bò húc | Red Bull | Red Bull | Red Bull |
| Trà chanh | ライムティー | 青柠茶 | 라임차 |
| Trà quất | 金柑ティー | 金橘茶 | 금귤차 |
| Đen | ベトナムブラックコーヒー | 越南黑咖啡 | 베트남 블랙커피 |
| Nâu (Cà phê sữa) | コンデンスミルク入りベトナムコーヒー | 越南炼乳咖啡 | 연유를 넣은 베트남 커피 |
| Thêm chả | ベトナム豚ハム追加 | 加越式猪肉火腿 | 베트남 돼지고기햄 추가 |
| Thêm thịt | 豚肉追加 | 加猪肉 | 돼지고기 추가 |
| Thêm trứng tráng | 薄焼き卵追加 | 加摊鸡蛋 | 오믈렛 추가 |
| Thêm xúc xích | ポークソーセージ追加 | 加猪肉香肠 | 돼지고기 소시지 추가 |
| Thêm lạp xưởng | 豚の腸詰追加 | 加猪肉腊肠 | 중국식 돼지고기 소시지 추가 |
| Thêm trứng chần | ポーチドエッグ追加 | 加水煮荷包蛋 | 수란 추가 |
| Thêm rau (giá, cải, ngải cứu, ...) | 野菜追加（もやし、からし菜、よもぎなど） | 加蔬菜（豆芽、芥菜、艾草等） | 채소 추가 (숙주, 갓, 쑥 등) |
