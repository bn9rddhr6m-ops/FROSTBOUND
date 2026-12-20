# Облік сторонніх ліцензій (LAST HEAT)

Цей файл — **єдине джерело правди** про все чуже, що потрапляє у збірку гри або на сторінку в Steam:
код, рушій, плагіни, 3D-моделі, текстури, HDRI, звуки, музика, шрифти, іконки, відео.

> Правило: **нічого не додаємо в репозиторій, доки тут немає рядка про цей ресурс.**
> Якщо ліцензію неможливо підтвердити — ресурс не використовуємо.

Повний перелік кроків до релізу: [docs/legal/steam-release-checklist.md](docs/legal/steam-release-checklist.md).

## Як додати ресурс

1. Перевірте, що ліцензія дозволяє **комерційне** використання і **зміни** (див. таблицю нижче).
2. Збережіть доказ: скриншот або PDF сторінки ліцензії / чек покупки у `legal/receipts/` (тека поза git, у
   спільному сховищі) і вкажіть назву файлу в колонці «Доказ».
3. Додайте рядок у потрібну таблицю. Шлях — де ресурс лежить у репозиторії.
4. Якщо ліцензія вимагає атрибуції (CC BY, MIT, OFL тощо) — позначте «Так» у колонці «Титри»;
   такі рядки обов'язково потрапляють у титри та у файл ліцензій, що йде зі збіркою.

### Які ліцензії приймаємо

| Ліцензія | Можна? | Примітка |
| --- | --- | --- |
| CC0 / Public Domain | ✅ | Атрибуція не обов'язкова, але вказуємо автора в титрах із ввічливості |
| CC BY 4.0 / 3.0 | ✅ | Обов'язкова атрибуція: автор, назва, посилання, ліцензія, позначка про зміни |
| MIT, BSD, zlib, Apache-2.0 | ✅ | Текст ліцензії має йти зі збіркою |
| SIL Open Font License 1.1 | ✅ | Шрифт можна вбудувати; не можна продавати сам шрифт окремо |
| Куплена ліцензія (Fab Standard, Unity-магазин*, Sketchfab Standard, Epidemic, Artlist тощо) | ✅ лише після читання умов | Зберігаємо чек і текст ліцензії на дату покупки. *Ресурси з Unity Asset Store під Standard EULA зазвичай дозволені поза Unity, але перевіряти кожен |
| CC BY-SA | ⚠️ | Лише після окремого рішення: «share-alike» може поширюватися на похідні ресурси |
| CC BY-NC, CC BY-ND, «тільки для некомерційного», «editorial use only» | ❌ | Не сумісні з продажем у Steam або зі змінами |
| GPL / LGPL (код) | ❌ / ⚠️ | GPL несумісна з закритою збіркою; LGPL — лише як окрема динамічна бібліотека після рішення |
| Ресурси без ліцензії, «знайшов в інтернеті», рипи з інших ігор, Google Images | ❌ | Ніколи |
| Згенеровано ШІ | ⚠️ | Дозволено, лише якщо сервіс дає комерційні права; **обов'язково** записати тут і розкрити в анкеті Steam (Generative AI) |

## 1. Рушій, код і бібліотеки

| Компонент | Версія | Ліцензія | Автор / правовласник | Джерело | Де використовується | Титри |
| --- | --- | --- | --- | --- | --- | --- |
| Godot Engine | 4.8-stable | MIT | Godot Engine contributors; Juan Linietsky, Ariel Manzur | https://godotengine.org/license | Уся гра | Так |
| Сторонні компоненти Godot (FreeType, ENet, mbedTLS, HarfBuzz, ICU, Jolt Physics та ін.) | разом із Godot 4.8 | MIT, BSD, zlib, Apache-2.0, FTL тощо (див. `COPYRIGHT.txt` Godot) | різні | `COPYRIGHT.txt` з вихідного коду Godot 4.8; `Engine.get_copyright_info()` | Уся гра | Так |
| Jolt Physics | вбудований модуль Godot 4.8 | MIT | Jorrit Rouwe | https://github.com/jrouwe/JoltPhysics | Фізика | Так (покривається `COPYRIGHT.txt` Godot) |
| GodotSteam | — (ще не додано) | перевірити при інтеграції (очікується MIT) | GodotSteam contributors | https://godotsteam.com | Steam-мультиплеєр, досягнення | Так |
| NumPy, SciPy, Numba (лише інструмент запікання рельєфу `tools/terrain/`, у збірку не входять) | 2.5 / 1.18 / 0.68 | BSD-3-Clause, BSD-3-Clause, BSD-2-Clause | NumPy, SciPy, Numba developers | https://numpy.org/license.html · https://scipy.org · https://numba.pydata.org | Генерують `resources/regions/*_terrain.res` (наші власні дані) | Ні (не розповсюджуються) |
| Steamworks SDK (`steam_api64.dll` / `libsteam_api.so`) | — (ще не додано) | Steamworks SDK Access Agreement (Valve) | Valve Corporation | https://partner.steamgames.com | Розповсюджується лише через Steam | Ні (умови Valve) |

## 2. 3D-моделі, текстури, матеріали, HDRI

| ID | Ресурс | Шлях у репо | Автор | Джерело (URL) | Ліцензія | Змінено? | Дата | Доказ | Титри |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| M-001 | Модель «КВ-4 Мамонт» (геометрія, запечені текстури) | `assets/vehicles/kv4_mammoth/` | власна робота проєкту, згенерована скриптами `tools/blender/kv4_mammoth/` | цей репозиторій | власна (сторонніх моделей, текстур, HDRI немає) | — | 2026-12-14 | скрипти в репо | Ні |
| M-002 | Інтер'єр «КВ-4»: меблі (пічка, нари, верстак, стіл з картою, кріплення вантажу, сидіння, панель, лампи) і безшовні PBR-текстури салону | `assets/vehicles/kv4_mammoth/interior/` | власна робота проєкту, згенерована скриптами `tools/blender/kv4_mammoth/interior.py` і `interior_textures.py` | цей репозиторій | власна (сторонніх моделей і текстур немає) | — | 2026-12-14 | скрипти в репо | Ні |
| M-003 | Текстура PBR «box_profile_metal_sheet» (2k) | `assets/polyhaven/textures/box_profile_metal_sheet/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/box_profile_metal_sheet | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-004 | Текстура PBR «hangar_concrete_floor» (2k) | `assets/polyhaven/textures/hangar_concrete_floor/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/hangar_concrete_floor | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-005 | Текстура PBR «snow_02» (2k) | `assets/polyhaven/textures/snow_02/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/snow_02 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-006 | Текстура PBR «worn_corrugated_iron» (1k) | `assets/polyhaven/textures/worn_corrugated_iron/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/worn_corrugated_iron | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-007 | Текстура PBR «corrugated_iron_02» (1k) | `assets/polyhaven/textures/corrugated_iron_02/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/corrugated_iron_02 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-008 | Текстура PBR «rusty_painted_metal» (1k) | `assets/polyhaven/textures/rusty_painted_metal/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/rusty_painted_metal | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-009 | Текстура PBR «green_metal_rust» (1k) | `assets/polyhaven/textures/green_metal_rust/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/green_metal_rust | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-010 | Текстура PBR «old_wooden_floor_02» (1k) | `assets/polyhaven/textures/old_wooden_floor_02/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/old_wooden_floor_02 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-011 | Текстура PBR «old_linoleum_flooring_01» (1k) | `assets/polyhaven/textures/old_linoleum_flooring_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/old_linoleum_flooring_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-012 | Текстура PBR «peeling_painted_wall» (1k) | `assets/polyhaven/textures/peeling_painted_wall/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/peeling_painted_wall | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-013 | Текстура PBR «painted_plaster_wall» (1k) | `assets/polyhaven/textures/painted_plaster_wall/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/painted_plaster_wall | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-014 | Текстура PBR «metal_grate_rusty» (1k) | `assets/polyhaven/textures/metal_grate_rusty/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/metal_grate_rusty | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-015 | Текстура PBR «metal_plate» (1k) | `assets/polyhaven/textures/metal_plate/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/metal_plate | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-016 | Текстура PBR «weathered_planks» (1k) | `assets/polyhaven/textures/weathered_planks/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/weathered_planks | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-017 | Текстура PBR «blue_painted_planks» (1k) | `assets/polyhaven/textures/blue_painted_planks/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/blue_painted_planks | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-018 | 3D-модель «barrel_stove» (1k) | `assets/polyhaven/models/barrel_stove/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/barrel_stove | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-019 | 3D-модель «Barrel_01» (1k) | `assets/polyhaven/models/Barrel_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/Barrel_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-020 | 3D-модель «Barrel_02» (1k) | `assets/polyhaven/models/Barrel_02/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/Barrel_02 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-021 | 3D-модель «metal_jerrycan» (1k) | `assets/polyhaven/models/metal_jerrycan/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/metal_jerrycan | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-022 | 3D-модель «metal_tool_chest» (1k) | `assets/polyhaven/models/metal_tool_chest/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/metal_tool_chest | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-023 | 3D-модель «tool_cart» (1k) | `assets/polyhaven/models/tool_cart/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/tool_cart | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-024 | 3D-модель «bench_vice_01» (1k) | `assets/polyhaven/models/bench_vice_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/bench_vice_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-025 | 3D-модель «old_military_compressor» (1k) | `assets/polyhaven/models/old_military_compressor/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/old_military_compressor | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-026 | 3D-модель «portable_welding_cart» (1k) | `assets/polyhaven/models/portable_welding_cart/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/portable_welding_cart | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-027 | 3D-модель «steel_frame_shelves_01» (1k) | `assets/polyhaven/models/steel_frame_shelves_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/steel_frame_shelves_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-028 | 3D-модель «worn_metal_rack» (1k) | `assets/polyhaven/models/worn_metal_rack/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/worn_metal_rack | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-029 | 3D-модель «overhead_crane» (1k) | `assets/polyhaven/models/overhead_crane/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/overhead_crane | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-030 | 3D-модель «hanging_industrial_lamp» (1k) | `assets/polyhaven/models/hanging_industrial_lamp/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/hanging_industrial_lamp | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-031 | 3D-модель «industrial_wall_lamp» (1k) | `assets/polyhaven/models/industrial_wall_lamp/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/industrial_wall_lamp | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-032 | 3D-модель «flood_lights» (1k) | `assets/polyhaven/models/flood_lights/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/flood_lights | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-033 | 3D-модель «vintage_radio_transceiver» (1k) | `assets/polyhaven/models/vintage_radio_transceiver/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/vintage_radio_transceiver | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-034 | 3D-модель «metal_office_desk» (1k) | `assets/polyhaven/models/metal_office_desk/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/metal_office_desk | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-035 | 3D-модель «painted_wooden_chair_01» (1k) | `assets/polyhaven/models/painted_wooden_chair_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/painted_wooden_chair_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-036 | 3D-модель «old_bed_frame» (1k) | `assets/polyhaven/models/old_bed_frame/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/old_bed_frame | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-037 | 3D-модель «russian_food_cans_01» (1k) | `assets/polyhaven/models/russian_food_cans_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/russian_food_cans_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-038 | 3D-модель «pot_enamel_01» (1k) | `assets/polyhaven/models/pot_enamel_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/pot_enamel_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-039 | 3D-модель «rubber_boots» (1k) | `assets/polyhaven/models/rubber_boots/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/rubber_boots | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-040 | 3D-модель «old_tyre» (1k) | `assets/polyhaven/models/old_tyre/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/old_tyre | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-041 | 3D-модель «wooden_military_crate» (1k) | `assets/polyhaven/models/wooden_military_crate/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/wooden_military_crate | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-042 | 3D-модель «propane_tank» (1k) | `assets/polyhaven/models/propane_tank/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/propane_tank | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-043 | 3D-модель «wall_clock» (1k) | `assets/polyhaven/models/wall_clock/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/wall_clock | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-044 | 3D-модель «binoculars» (1k) | `assets/polyhaven/models/binoculars/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/binoculars | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-045 | Текстура PBR «long_white_tiles» (1k) | `assets/polyhaven/textures/long_white_tiles/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/long_white_tiles | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-046 | Текстура PBR «ceiling_interior» (1k) | `assets/polyhaven/textures/ceiling_interior/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/ceiling_interior | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-047 | Текстура PBR «linoleum_brown» (1k) | `assets/polyhaven/textures/linoleum_brown/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/linoleum_brown | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-048 | 3D-модель «electric_stove» (1k) | `assets/polyhaven/models/electric_stove/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/electric_stove | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-049 | 3D-модель «vintage_electric_kettle» (1k) | `assets/polyhaven/models/vintage_electric_kettle/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/vintage_electric_kettle | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-050 | 3D-модель «painted_wooden_cabinet» (1k) | `assets/polyhaven/models/painted_wooden_cabinet/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/painted_wooden_cabinet | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-051 | 3D-модель «painted_wooden_shelves» (1k) | `assets/polyhaven/models/painted_wooden_shelves/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/painted_wooden_shelves | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-052 | 3D-модель «wooden_bookshelf_worn» (1k) | `assets/polyhaven/models/wooden_bookshelf_worn/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/wooden_bookshelf_worn | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-053 | 3D-модель «chess_set» (1k) | `assets/polyhaven/models/chess_set/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/chess_set | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-054 | 3D-модель «painted_wooden_nightstand» (1k) | `assets/polyhaven/models/painted_wooden_nightstand/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/painted_wooden_nightstand | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-055 | 3D-модель «wooden_stool_01» (1k) | `assets/polyhaven/models/wooden_stool_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/wooden_stool_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-056 | 3D-модель «drawer_cabinet» (1k) | `assets/polyhaven/models/drawer_cabinet/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/drawer_cabinet | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-057 | 3D-модель «long_life_food» (1k) | `assets/polyhaven/models/long_life_food/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/long_life_food | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-058 | 3D-модель «medical_box» (1k) | `assets/polyhaven/models/medical_box/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/medical_box | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-059 | 3D-модель «clipboard» (1k) | `assets/polyhaven/models/clipboard/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/clipboard | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-060 | 3D-модель «retro_multimeter» (1k) | `assets/polyhaven/models/retro_multimeter/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/retro_multimeter | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-061 | 3D-модель «vintage_oil_lamp» (1k) | `assets/polyhaven/models/vintage_oil_lamp/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/vintage_oil_lamp | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-062 | 3D-модель «metal_jug» (1k) | `assets/polyhaven/models/metal_jug/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/metal_jug | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-063 | 3D-модель «wooden_bucket_01» (1k) | `assets/polyhaven/models/wooden_bucket_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/wooden_bucket_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-064 | 3D-модель «mounted_fluorescent_lights» (1k) | `assets/polyhaven/models/mounted_fluorescent_lights/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/mounted_fluorescent_lights | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-065 | 3D-модель «power_box_01» (1k) | `assets/polyhaven/models/power_box_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/power_box_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-066 | 3D-модель «cardboard_box_01» (1k) | `assets/polyhaven/models/cardboard_box_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/cardboard_box_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |
| M-067 | 3D-модель «plastic_crate_01» (1k) | `assets/polyhaven/models/plastic_crate_01/` | Poly Haven (автор на сторінці ресурсу) | https://polyhaven.com/a/plastic_crate_01 | CC0 1.0 | Ні (лише тонування в рушії) | 2026-12-14 | https://polyhaven.com/license (CC0, усі ресурси) | Ні (CC0; Poly Haven — у подяках) |

## 3. Звуки та музика

| ID | Ресурс | Шлях у репо | Автор | Джерело (URL) | Ліцензія | Змінено? | Дата | Доказ | Титри |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| AI-001 | Код генератора моделі «КВ-4 Мамонт» (`tools/blender/kv4_mammoth/`) і код гри написані з допомогою Claude Code (Anthropic) | Claude Code | так, вихідні дані належать користувачу (Anthropic Commercial/Consumer Terms) | дизайн, референс і правки від автора гри | 2026-12-14 | | | | |

> Музика: перевіряйте, чи трек не зареєстрований у Content ID (YouTube/Twitch). Інакше стримери гри
> отримуватимуть претензії. Найкраще — музика на замовлення з договором передачі прав.

## 4. Шрифти

| ID | Шрифт | Шлях у репо | Автор | Джерело (URL) | Ліцензія | Дата | Доказ | Титри |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| F-001 | Inter (лише запечені трафаретні написи на текстурах M-001; файл шрифту в гру не входить) | — (вбудований у Blender) | Rasmus Andersson | https://github.com/rsms/inter | SIL OFL 1.1 | 2026-12-14 | ліцензія в складі Blender | Так |
| — | Інтерфейс: вбудований шрифт Godot (покривається ліцензією Godot) | | | | | | | |

> Шрифт має підтримувати кирилицю (укр.) і латиницю. Беремо шрифти під OFL (наприклад, з Google Fonts)
> і кладемо поруч файл `OFL.txt`.

## 5. Іконки, UI, зображення для сторінки Steam, відео

| ID | Ресурс | Де використовується | Автор | Джерело (URL) | Ліцензія | Дата | Доказ | Титри |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| — | _поки немає_ | | | | | | | |

## 6. Генеративний ШІ

Кожен ресурс, повністю або частково створений ШІ, що потрапляє у гру, на сторінку Steam або в маркетинг.
Інструменти-помічники для коду (автодоповнення тощо) Steam розкривати не вимагає, але для прозорості їх
варто перелічити окремим рядком.

| ID | Що створено | Інструмент / сервіс | Чи дає сервіс комерційні права (посилання на умови) | Що змінено людиною | Дата |
| --- | --- | --- | --- | --- | --- |
| — | _поки немає_ | | | | |

## 7. Люди, що працювали над грою

Для кожного учасника (програміст, художник, композитор, актор озвучення, тестувальник), який створює
щось для гри, має бути письмова угода про передачу або ліцензування майнових прав на результат роботи.

| Ім'я / нік | Роль | Що створює | Угода (так/ні, де зберігається) | Як підписувати в титрах |
| --- | --- | --- | --- | --- |
| | | | | |
