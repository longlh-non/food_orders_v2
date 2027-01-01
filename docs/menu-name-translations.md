# Menu names in 10 languages

**Status (2027-01-01): agent drafts, unverified. Not accepted by the owner yet, and nothing in the apps uses them yet.**

32 names: the 25 dishes and drinks and 5 toppings of the starting menu (`backend/lib/database.dart`), plus the 2 toppings the owner decided on 2026-12-31. **The live menu was not seen.** If it has other names, add them: run this on the server and compare.

```bash
cd / && sudo -u '#10001' sqlite3 -readonly /var/lib/food-orders/data/orders.db "SELECT name FROM menu_items UNION SELECT name FROM toppings"
```

That is for the Docker setup. Without Docker the user is `food-orders` and the file is `/var/lib/food-orders/orders.db`.

Each translation belongs to the exact Vietnamese name. If a name changes, even by one accent, the dish shows in Vietnamese until its translation is entered under the new name.

## Ingredient warning

A wrong word can hide pork, egg or beef from someone with an allergy or a religious diet. **The owner confirms the ingredients using the English column.** The other languages need a fluent reader. Until then they are unverified.

## Please check

| Vietnamese | Taken to mean | The question |
|---|---|---|
| Chả | a steamed or fried roll of ground **pork** | Is it always pork? |
| Thịt, Xôi thịt, Thêm thịt | **pork** | Is it always pork, never chicken or beef? |
| Ruốc | dried, shredded **pork** (pork floss) | Pork, or chicken or shrimp? |
| Xúc xích | sausage, meat not named | Which meat? Worth adding if it is pork. |
| Lạp xưởng | sweet, cured Chinese sausage, usually **pork** | Pork? The translation doesn't say so. |
| Lạp xưởng nướng đá | grilled on a hot **stone** | Stone, or something else? |
| Trứng ốp, trứng rán, trứng tráng | sunny-side-up, fried on both sides, omelette | Are these three really different at the shop? |
| Trứng chần | egg poached in water | Right? |
| Trứng ngải cứu | egg fried with **mugwort** | Right herb? |
| Ngải cứu, cải (in "Thêm rau") | mugwort, mustard greens | Which kind of cải? Lao has no common word for mugwort. |
| Mì tôm | instant noodles, no shrimp | Does the soup powder contain shrimp? |
| Nước đóng chai | a bottled **drink** | Water or soft drinks? It costs twice as much as Lavie, so the neutral word was used. |
| Lavie thêm khoáng | Lavie water with added minerals | Is this the product? |
| Trà quất, trà chanh | kumquat tea, lime tea | Lime or lemon? |
| Đen | black coffee | Right? The name alone doesn't say coffee. |
| Nâu (Cà phê sữa) | coffee with milk | Condensed milk? |
| Bò húc | Red Bull, the brand | Is it always Red Bull? |

**For a fluent reader**, the words the agent is least sure of:

- Lao: ໝູຍໍ (chả), ຊາສົ້ມຈີດ (kumquat tea), ຜັກກາດ (cải), ໃບໂກດຈຸລາລຳພາ (mugwort), and the four egg styles.
- Chinese: 越式猪肉火腿 (chả), 炸蛋 (trứng rán), 摊鸡蛋 (trứng tráng).
- Japanese: 豚でんぶ (ruốc), よもぎ入り焼き卵 (trứng ngải cứu).
- Korean: 보푸라기 (ruốc), 반숙 (trứng ốp).
- Spanish: "huevo estrellado" (trứng ốp). Russian: "сушёная свинина" (ruốc).

The vegetable topping is long on purpose: its Vietnamese name lists the vegetables.

## English, German, Spanish

| vi | en | de | es |
|---|---|---|---|
| Xôi thịt | Sticky rice with pork | Klebreis mit Schweinefleisch | Arroz glutinoso con cerdo |
| Xôi chả | Sticky rice with pork roll | Klebreis mit Schweinefleischwurst | Arroz glutinoso con embutido de cerdo |
| Xôi ruốc | Sticky rice with pork floss | Klebreis mit Schweinefleischflocken | Arroz glutinoso con hebras de cerdo |
| Xôi trứng ốp | Sticky rice, sunny-side-up egg | Klebreis mit Spiegelei | Arroz glutinoso con huevo estrellado |
| Xôi trứng rán | Sticky rice with fried egg | Klebreis mit gebratenem Ei | Arroz glutinoso con huevo frito |
| Xôi xúc xích | Sticky rice with sausage | Klebreis mit Würstchen | Arroz glutinoso con salchicha |
| Mì tôm trứng chần | Instant noodles, poached egg | Instantnudeln mit pochiertem Ei | Fideos instantáneos con huevo escalfado |
| Mì tôm trứng ốp | Instant noodles, sunny-side-up egg | Instantnudeln mit Spiegelei | Fideos instantáneos con huevo estrellado |
| Mì tôm bò | Instant noodles with beef | Instantnudeln mit Rindfleisch | Fideos instantáneos con ternera |
| Trứng ngải cứu | Egg with mugwort | Ei mit Beifuß | Huevo con artemisa |
| Lạp xưởng nướng đá | Stone-grilled Chinese sausage | Chinesische Wurst vom heißen Stein | Salchicha china a la piedra |
| Chả | Pork roll | Schweinefleischwurst | Embutido de cerdo |
| Thịt | Pork | Schweinefleisch | Cerdo |
| Trứng tráng | Omelette | Omelett | Tortilla francesa |
| Xúc xích | Sausage | Würstchen | Salchicha |
| Lạp xưởng | Chinese sausage | Chinesische Wurst | Salchicha china |
| Trà đá | Iced tea | Eistee | Té helado |
| Nước đóng chai | Bottled drink | Getränk in der Flasche | Bebida embotellada |
| Lavie | Lavie | Lavie | Lavie |
| Lavie thêm khoáng | Lavie with added minerals | Lavie mit zusätzlichen Mineralien | Lavie con minerales añadidos |
| Bò húc | Red Bull | Red Bull | Red Bull |
| Trà chanh | Lime tea | Limettentee | Té con lima |
| Trà quất | Kumquat tea | Kumquat-Tee | Té con kumquat |
| Đen | Black coffee | Schwarzer Kaffee | Café solo |
| Nâu (Cà phê sữa) | Coffee with milk | Kaffee mit Milch | Café con leche |
| Thêm chả | Extra pork roll | Extra Schweinefleischwurst | Extra de embutido de cerdo |
| Thêm thịt | Extra pork | Extra Schweinefleisch | Extra de cerdo |
| Thêm trứng tráng | Extra omelette | Extra Omelett | Extra de tortilla francesa |
| Thêm xúc xích | Extra sausage | Extra Würstchen | Extra de salchicha |
| Thêm lạp xưởng | Extra Chinese sausage | Extra chinesische Wurst | Extra de salchicha china |
| Thêm trứng chần | Extra poached egg | Extra pochiertes Ei | Extra de huevo escalfado |
| Thêm rau (giá, cải, ngải cứu, ...) | Extra greens (bean sprouts, mustard greens, mugwort, ...) | Extra Gemüse (Sojasprossen, Senfkohl, Beifuß, ...) | Extra de verduras (brotes de soja, mostaza china, artemisa, ...) |

## French, Russian, Lao

| vi | fr | ru | lo |
|---|---|---|---|
| Xôi thịt | Riz gluant au porc | Клейкий рис со свининой | ເຂົ້າໜຽວໝູ |
| Xôi chả | Riz gluant au pâté de porc | Клейкий рис со свиным рулетом | ເຂົ້າໜຽວໝູຍໍ |
| Xôi ruốc | Riz gluant au porc effiloché séché | Клейкий рис с сушёной свининой | ເຂົ້າໜຽວໝູຝອຍ |
| Xôi trứng ốp | Riz gluant à l'œuf au plat | Клейкий рис с яичницей-глазуньей | ເຂົ້າໜຽວໄຂ່ດາວ |
| Xôi trứng rán | Riz gluant à l'œuf frit | Клейкий рис с жареным яйцом | ເຂົ້າໜຽວໄຂ່ທອດ |
| Xôi xúc xích | Riz gluant à la saucisse | Клейкий рис с сосиской | ເຂົ້າໜຽວໄສ້ກອກ |
| Mì tôm trứng chần | Nouilles instantanées, œuf poché | Лапша быстрого приготовления с яйцом пашот | ໝີ່ສຳເລັດຮູບໄຂ່ດາວນ້ຳ |
| Mì tôm trứng ốp | Nouilles instantanées, œuf au plat | Лапша быстрого приготовления с глазуньей | ໝີ່ສຳເລັດຮູບໄຂ່ດາວ |
| Mì tôm bò | Nouilles instantanées au bœuf | Лапша быстрого приготовления с говядиной | ໝີ່ສຳເລັດຮູບຊີ້ນງົວ |
| Trứng ngải cứu | Œuf à l'armoise | Яйцо с полынью | ໄຂ່ໃສ່ໃບໂກດຈຸລາລຳພາ |
| Lạp xưởng nướng đá | Saucisse chinoise grillée sur pierre | Китайская колбаска на камне | ກຸນຊຽງຍ່າງຫີນ |
| Chả | Pâté de porc | Свиной рулет | ໝູຍໍ |
| Thịt | Porc | Свинина | ໝູ |
| Trứng tráng | Omelette | Омлет | ໄຂ່ຈືນ |
| Xúc xích | Saucisse | Сосиска | ໄສ້ກອກ |
| Lạp xưởng | Saucisse chinoise | Китайская колбаска | ກຸນຊຽງ |
| Trà đá | Thé glacé | Чай со льдом | ຊາເຢັນ |
| Nước đóng chai | Boisson en bouteille | Напиток в бутылке | ເຄື່ອງດື່ມຂວດ |
| Lavie | Lavie | Lavie | Lavie |
| Lavie thêm khoáng | Lavie enrichie en minéraux | Lavie с добавлением минералов | Lavie ເພີ່ມແຮ່ທາດ |
| Bò húc | Red Bull | Red Bull | Red Bull |
| Trà chanh | Thé au citron vert | Чай с лаймом | ຊາໝາກນາວ |
| Trà quất | Thé au kumquat | Чай с кумкватом | ຊາສົ້ມຈີດ |
| Đen | Café noir | Чёрный кофе | ກາເຟດຳ |
| Nâu (Cà phê sữa) | Café au lait | Кофе с молоком | ກາເຟນົມ |
| Thêm chả | Supplément pâté de porc | Добавка: свиной рулет | ເພີ່ມໝູຍໍ |
| Thêm thịt | Supplément porc | Добавка: свинина | ເພີ່ມໝູ |
| Thêm trứng tráng | Supplément omelette | Добавка: омлет | ເພີ່ມໄຂ່ຈືນ |
| Thêm xúc xích | Supplément saucisse | Добавка: сосиска | ເພີ່ມໄສ້ກອກ |
| Thêm lạp xưởng | Supplément saucisse chinoise | Добавка: китайская колбаска | ເພີ່ມກຸນຊຽງ |
| Thêm trứng chần | Supplément œuf poché | Добавка: яйцо пашот | ເພີ່ມໄຂ່ດາວນ້ຳ |
| Thêm rau (giá, cải, ngải cứu, ...) | Supplément légumes (pousses de soja, moutarde chinoise, armoise, ...) | Добавка: зелень (ростки фасоли, листовая горчица, полынь, ...) | ເພີ່ມຜັກ (ຖົ່ວງອກ, ຜັກກາດ, ໃບໂກດຈຸລາລຳພາ, ...) |

## Japanese, Chinese (simplified), Korean

| vi | ja | zh | ko |
|---|---|---|---|
| Xôi thịt | 豚肉のせおこわ | 猪肉糯米饭 | 돼지고기 찹쌀밥 |
| Xôi chả | ベトナム豚ハムのせおこわ | 越式猪肉火腿糯米饭 | 베트남 돼지고기햄 찹쌀밥 |
| Xôi ruốc | 豚でんぶのせおこわ | 猪肉松糯米饭 | 말린 돼지고기 보푸라기 찹쌀밥 |
| Xôi trứng ốp | 目玉焼きのせおこわ | 煎蛋糯米饭（单面煎） | 달걀프라이(반숙) 찹쌀밥 |
| Xôi trứng rán | 揚げ焼き卵のせおこわ | 炸蛋糯米饭 | 부친 달걀 찹쌀밥 |
| Xôi xúc xích | ソーセージのせおこわ | 香肠糯米饭 | 소시지 찹쌀밥 |
| Mì tôm trứng chần | ポーチドエッグ入り即席麺 | 水煮荷包蛋方便面 | 수란 라면 |
| Mì tôm trứng ốp | 目玉焼きのせ即席麺 | 煎蛋方便面（单面煎） | 달걀프라이(반숙) 라면 |
| Mì tôm bò | 牛肉入り即席麺 | 牛肉方便面 | 소고기 라면 |
| Trứng ngải cứu | よもぎ入り焼き卵 | 艾草煎蛋 | 쑥 달걀부침 |
| Lạp xưởng nướng đá | 腸詰の石焼き | 石烤腊肠 | 돌구이 중국식 소시지 |
| Chả | ベトナム豚ハム | 越式猪肉火腿 | 베트남 돼지고기햄 |
| Thịt | 豚肉 | 猪肉 | 돼지고기 |
| Trứng tráng | 薄焼き卵 | 摊鸡蛋 | 오믈렛 |
| Xúc xích | ソーセージ | 香肠 | 소시지 |
| Lạp xưởng | 腸詰 | 腊肠 | 중국식 소시지 |
| Trà đá | アイスティー | 冰茶 | 아이스티 |
| Nước đóng chai | ボトル飲料 | 瓶装饮料 | 병음료 |
| Lavie | Lavie | Lavie | Lavie |
| Lavie thêm khoáng | Lavie ミネラル添加 | Lavie 加矿物质 | Lavie 미네랄 첨가 |
| Bò húc | Red Bull | Red Bull | Red Bull |
| Trà chanh | ライムティー | 青柠茶 | 라임차 |
| Trà quất | 金柑ティー | 金橘茶 | 금귤차 |
| Đen | ブラックコーヒー | 黑咖啡 | 블랙커피 |
| Nâu (Cà phê sữa) | ミルクコーヒー | 牛奶咖啡 | 밀크커피 |
| Thêm chả | ベトナム豚ハム追加 | 加越式猪肉火腿 | 베트남 돼지고기햄 추가 |
| Thêm thịt | 豚肉追加 | 加猪肉 | 돼지고기 추가 |
| Thêm trứng tráng | 薄焼き卵追加 | 加摊鸡蛋 | 오믈렛 추가 |
| Thêm xúc xích | ソーセージ追加 | 加香肠 | 소시지 추가 |
| Thêm lạp xưởng | 腸詰追加 | 加腊肠 | 중국식 소시지 추가 |
| Thêm trứng chần | ポーチドエッグ追加 | 加水煮荷包蛋 | 수란 추가 |
| Thêm rau (giá, cải, ngải cứu, ...) | 野菜追加（もやし、からし菜、よもぎなど） | 加蔬菜（豆芽、芥菜、艾草等） | 채소 추가 (숙주, 갓, 쑥 등) |
