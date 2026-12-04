import '../domain/nutrition.dart';

/// Foods built into the app: values per 100 g, so logging works offline
/// with nothing to download.
///
/// Sources: unless marked `estimate`, values are typical USDA FoodData
/// Central reference values (public domain), rounded. Liquids are logged
/// in grams (1 ml ≈ 1 g). Home-cooked Syrian and Arabic dishes have no
/// official reference — recipes differ from house to house — so those are
/// marked as estimates for a typical recipe and shown that way in the app.
final List<Food> foodCatalog = [
  // -- Meat, fish, eggs ---------------------------------------------------
  _f('chicken_breast_cooked', 'Chicken breast, cooked', 165, 31, 0, 3.6),
  _f('chicken_breast_raw', 'Chicken breast, raw', 120, 22.5, 0, 2.6),
  _f('chicken_thigh_cooked', 'Chicken thigh, cooked, skinless', 179, 24.8, 0, 8.2),
  _f('chicken_thigh_raw', 'Chicken thigh, raw, skinless', 119, 19.7, 0, 3.9),
  _f('turkey_breast_cooked', 'Turkey breast, cooked', 135, 30, 0, 0.7),
  _f('beef_mince_cooked', 'Beef mince 85% lean, cooked', 250, 26, 0, 15),
  _f('beef_mince_raw', 'Beef mince 80% lean, raw', 254, 17.2, 0, 20),
  _f('beef_steak_cooked', 'Beef steak, lean, cooked', 201, 30, 0, 8),
  _f('lamb_cooked', 'Lamb, cooked', 294, 25, 0, 21),
  _f('salmon_cooked', 'Salmon, cooked', 206, 22, 0, 12),
  _f('tuna_water', 'Tuna, canned in water, drained', 116, 25.5, 0, 0.8, serving: (80, 'can')),
  _f('tuna_oil', 'Tuna, canned in oil, drained', 198, 29, 0, 8.2, serving: (80, 'can')),
  _f('white_fish_cooked', 'White fish (tilapia), cooked', 128, 26, 0, 2.7),
  _f('shrimp_cooked', 'Shrimp, cooked', 99, 24, 0.2, 0.3),
  _f('egg', 'Egg, whole', 155, 12.6, 1.1, 10.6, serving: (50, 'egg')),
  _f('egg_white', 'Egg white', 52, 10.9, 0.7, 0.2, serving: (33, 'white')),

  // -- Dairy and protein --------------------------------------------------
  _f('whey', 'Whey protein powder', 400, 80, 8, 6, serving: (30, 'scoop')),
  _f('milk_whole', 'Milk, whole', 61, 3.2, 4.8, 3.3, serving: (250, 'glass')),
  _f('milk_skim', 'Milk, skimmed', 34, 3.4, 5, 0.1, serving: (250, 'glass')),
  _f('greek_yogurt_0', 'Greek yogurt, plain, 0% fat', 59, 10.3, 3.6, 0.4, serving: (170, 'pot')),
  _f('greek_yogurt_full', 'Greek yogurt, plain, full fat', 97, 9, 4, 5, serving: (170, 'pot')),
  _f('yogurt_plain', 'Yogurt, plain, whole milk', 61, 3.5, 4.7, 3.3),
  _f('cottage_cheese', 'Cottage cheese, low fat', 81, 10.5, 4.8, 2.3),
  _f('cheddar', 'Cheddar cheese', 403, 25, 1.3, 33, serving: (28, 'slice')),
  _f('mozzarella', 'Mozzarella', 300, 22, 2.2, 22),
  _f('feta', 'Feta cheese', 264, 14.2, 4.1, 21.3),
  _f('halloumi', 'Halloumi', 321, 21, 2.2, 25, estimate: true),
  _f('akkawi', 'Akkawi cheese', 300, 20, 2, 24, estimate: true),
  _f('labneh', 'Labneh', 180, 8, 4, 15, estimate: true, serving: (30, 'tbsp')),
  _f('tofu', 'Tofu, firm', 144, 17.3, 2.8, 8.7),

  // -- Legumes ------------------------------------------------------------
  _f('lentils_cooked', 'Lentils, cooked', 116, 9, 20, 0.4),
  _f('chickpeas_cooked', 'Chickpeas, cooked', 164, 8.9, 27.4, 2.6),
  _f('fava_cooked', 'Fava beans, cooked', 110, 7.6, 19.7, 0.4),
  _f('kidney_beans_cooked', 'Kidney beans, cooked', 127, 8.7, 22.8, 0.5),

  // -- Grains, bread, potatoes --------------------------------------------
  _f('rice_white_cooked', 'Rice, white, cooked', 130, 2.7, 28.2, 0.3),
  _f('rice_brown_cooked', 'Rice, brown, cooked', 123, 2.7, 25.6, 1),
  _f('bulgur_cooked', 'Bulgur, cooked', 83, 3.1, 18.6, 0.2),
  _f('couscous_cooked', 'Couscous, cooked', 112, 3.8, 23.2, 0.2),
  _f('pasta_cooked', 'Pasta, cooked', 158, 5.8, 30.9, 0.9),
  _f('oats', 'Oats, dry', 389, 16.9, 66.3, 6.9, serving: (40, 'serving')),
  _f('arabic_bread', 'Arabic bread (pita), white', 275, 9.1, 55.7, 1.2, serving: (60, 'small loaf')),
  _f('arabic_bread_brown', 'Arabic bread (pita), wholemeal', 266, 9.8, 55, 2.6, serving: (60, 'small loaf')),
  _f('bread_white', 'Bread, white (toast)', 265, 9, 49, 3.2, serving: (28, 'slice')),
  _f('bread_wholemeal', 'Bread, wholemeal', 252, 12.4, 42.7, 3.5, serving: (32, 'slice')),
  _f('cornflakes', 'Corn flakes', 357, 7.5, 84, 0.4, serving: (30, 'bowl')),
  _f('granola', 'Granola', 471, 10, 64, 20, serving: (45, 'serving')),
  _f('rice_cake', 'Rice cake', 387, 8.2, 81.5, 2.8, serving: (9, 'cake')),
  _f('potato_boiled', 'Potato, boiled', 87, 1.9, 20.1, 0.1),
  _f('sweet_potato', 'Sweet potato, baked', 90, 2, 20.7, 0.2),
  _f('fries', 'French fries', 312, 3.4, 41, 15),

  // -- Fruit ----------------------------------------------------------------
  _f('banana', 'Banana', 89, 1.1, 22.8, 0.3, serving: (118, 'banana')),
  _f('apple', 'Apple', 52, 0.3, 13.8, 0.2, serving: (180, 'apple')),
  _f('orange', 'Orange', 47, 0.9, 11.8, 0.1, serving: (130, 'orange')),
  _f('dates', 'Dates, dried', 282, 2.5, 75, 0.4, serving: (8, 'date')),
  _f('grapes', 'Grapes', 69, 0.7, 18.1, 0.2),
  _f('strawberries', 'Strawberries', 32, 0.7, 7.7, 0.3),
  _f('watermelon', 'Watermelon', 30, 0.6, 7.6, 0.2),
  _f('mango', 'Mango', 60, 0.8, 15, 0.4),
  _f('raisins', 'Raisins', 299, 3.1, 79, 0.5),

  // -- Vegetables -----------------------------------------------------------
  _f('tomato', 'Tomato', 18, 0.9, 3.9, 0.2),
  _f('cucumber', 'Cucumber', 15, 0.7, 3.6, 0.1),
  _f('lettuce', 'Lettuce', 17, 1.2, 3.3, 0.3),
  _f('onion', 'Onion', 40, 1.1, 9.3, 0.1),
  _f('carrot', 'Carrot', 41, 0.9, 9.6, 0.2),
  _f('broccoli', 'Broccoli, cooked', 35, 2.4, 7.2, 0.4),
  _f('spinach', 'Spinach, raw', 23, 2.9, 3.6, 0.4),
  _f('bell_pepper', 'Bell pepper', 31, 1, 6, 0.3),
  _f('zucchini', 'Zucchini, cooked', 15, 1.1, 2.7, 0.4),
  _f('eggplant', 'Eggplant, cooked', 35, 0.8, 8.7, 0.2),
  _f('green_beans', 'Green beans, cooked', 35, 1.9, 7.9, 0.3),
  _f('peas', 'Peas, cooked', 84, 5.4, 15.6, 0.2),
  _f('corn', 'Sweetcorn, cooked', 96, 3.4, 21, 1.5),
  _f('mushrooms', 'Mushrooms', 22, 3.1, 3.3, 0.3),
  _f('avocado', 'Avocado', 160, 2, 8.5, 14.7),

  // -- Fats, nuts, sweet ----------------------------------------------------
  _f('olive_oil', 'Olive oil', 884, 0, 0, 100, serving: (13.5, 'tbsp')),
  _f('butter', 'Butter', 717, 0.9, 0.1, 81, serving: (14, 'tbsp')),
  _f('ghee', 'Ghee (samneh)', 876, 0.3, 0, 99.5, serving: (13, 'tbsp')),
  _f('peanut_butter', 'Peanut butter', 588, 25, 20, 50, serving: (16, 'tbsp')),
  _f('tahini', 'Tahini', 595, 17, 21.2, 53.8, serving: (15, 'tbsp')),
  _f('almonds', 'Almonds', 579, 21.2, 21.6, 49.9, serving: (28, 'handful')),
  _f('peanuts', 'Peanuts', 567, 25.8, 16.1, 49.2, serving: (28, 'handful')),
  _f('walnuts', 'Walnuts', 654, 15.2, 13.7, 65.2, serving: (28, 'handful')),
  _f('cashews', 'Cashews', 553, 18.2, 30.2, 43.9, serving: (28, 'handful')),
  _f('pistachios', 'Pistachios', 560, 20.2, 27.2, 45.3, serving: (28, 'handful')),
  _f('sunflower_seeds', 'Sunflower seeds', 584, 20.8, 20, 51.5),
  _f('honey', 'Honey', 304, 0.3, 82.4, 0, serving: (21, 'tbsp')),
  _f('sugar', 'Sugar', 387, 0, 100, 0, serving: (4, 'tsp')),
  _f('jam', 'Jam', 278, 0.4, 69, 0.1, serving: (20, 'tbsp')),
  _f('dark_chocolate', 'Dark chocolate 70–85%', 598, 7.8, 45.9, 42.6),
  _f('milk_chocolate', 'Milk chocolate', 535, 7.6, 59.4, 29.7),

  // -- Drinks ---------------------------------------------------------------
  _f('orange_juice', 'Orange juice', 45, 0.7, 10.4, 0.2, serving: (250, 'glass')),
  _f('cola', 'Cola', 42, 0, 10.6, 0, serving: (330, 'can')),

  // -- Syrian and Arabic dishes ---------------------------------------------
  _f('hummus', 'Hummus', 166, 7.9, 14.3, 9.6, serving: (60, 'serving')),
  _f('falafel', 'Falafel', 333, 13.3, 31.8, 17.8, serving: (17, 'piece')),
  _f('baklava', 'Baklava', 428, 6.7, 37.6, 29, serving: (30, 'piece')),
  _f('foul', 'Foul medames, with olive oil', 130, 7, 15, 5, estimate: true),
  _f('shawarma_chicken', 'Chicken shawarma, meat only', 200, 25, 3, 10, estimate: true),
  _f('shawarma_chicken_wrap', 'Chicken shawarma sandwich', 230, 13, 22, 10, estimate: true, serving: (250, 'sandwich')),
  _f('shawarma_beef', 'Beef shawarma, meat only', 250, 22, 3, 17, estimate: true),
  _f('shish_tawook', 'Shish tawook (grilled chicken)', 170, 26, 2, 6, estimate: true),
  _f('kofta', 'Kofta, grilled', 260, 18, 4, 19, estimate: true, serving: (60, 'skewer')),
  _f('kibbeh_fried', 'Kibbeh, fried', 270, 12, 22, 15, estimate: true, serving: (60, 'piece')),
  _f('kibbeh_baked', 'Kibbeh, baked (tray)', 220, 13, 18, 11, estimate: true),
  _f('mujaddara', 'Mujaddara', 150, 5.5, 22, 4.5, estimate: true),
  _f('kabsa', 'Chicken kabsa (with rice)', 170, 9, 20, 6, estimate: true),
  _f('maqluba', 'Maqluba', 160, 7, 20, 6, estimate: true),
  _f('molokhia', 'Molokhia with chicken', 90, 7, 4, 5, estimate: true),
  _f('molokhia_plain', 'Molokhia, no meat', 55, 3, 5, 2.8, estimate: true),
  // Vegetables cooked in olive oil with onion ("bi zeit"), eaten as a dish.
  _f('spinach_oil', 'Spinach with olive oil (sabanekh bi zeit)', 95, 2.8, 6, 7, estimate: true),
  _f('green_beans_oil', 'Green beans in oil (fasolia bi zeit)', 90, 2, 8, 6, estimate: true),
  _f('okra_oil', 'Okra in oil (bamia bi zeit)', 85, 2, 8, 5.5, estimate: true),
  _f('chard_oil', 'Chard with olive oil (silq bi zeit)', 85, 2.2, 5, 6.5, estimate: true),
  _f('yabraq', 'Yabraq (stuffed grape leaves)', 150, 3, 20, 7, estimate: true, serving: (25, 'roll')),
  _f('lentil_soup', 'Lentil soup (shorbat adas)', 75, 4, 11, 1.8, estimate: true, serving: (250, 'bowl')),
  _f('fattoush', 'Fattoush', 90, 1.8, 9, 5.5, estimate: true),
  _f('tabbouleh', 'Tabbouleh', 120, 2.2, 11, 8, estimate: true),
  _f('baba_ghanoush', 'Baba ghanoush (mutabbal)', 115, 2.5, 8, 8.5, estimate: true),
  _f('sfiha_meat', 'Sfiha, meat (lahm bi ajeen)', 290, 12, 30, 13, estimate: true, serving: (50, 'piece')),
  _f('sfiha_chicken', 'Sfiha, chicken', 250, 14, 30, 8, estimate: true, serving: (50, 'piece')),
  _f('fatayer_spinach', 'Fatayer, spinach', 230, 5, 30, 10, estimate: true, serving: (60, 'piece')),
  _f('fatayer_cheese', 'Fatayer, cheese', 300, 11, 32, 14, estimate: true, serving: (60, 'piece')),
  _f('manakish_zaatar', 'Manakish, za\'atar', 330, 8, 42, 15, estimate: true, serving: (120, 'piece')),
  _f('manakish_cheese', 'Manakish, cheese', 300, 11, 35, 13, estimate: true, serving: (120, 'piece')),
  _f('knafeh', 'Knafeh', 330, 7, 40, 16, estimate: true, serving: (120, 'piece')),
];

Food _f(
  String key,
  String name,
  double kcal,
  double protein,
  double carbs,
  double fat, {
  (double, String)? serving,
  bool estimate = false,
}) => Food(
  ref: 'b:$key',
  name: name,
  per100g: Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
  servingGrams: serving?.$1,
  servingName: serving?.$2,
  estimate: estimate,
);
