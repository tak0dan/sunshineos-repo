[English](README.md) | [Українська](README.uk.md) | [Español](README.es.md) | [Français](README.fr.md)

# sunshineos-repo

Репозиторій pacman і план «перетворити будь-яку систему Arch» для [Sunshine OS](https://github.com/tak0dan/SunshineOS).

Новий канал пакетів — `repo-2026d`, підписаний ключем 2026-D (`D529E172B85954614BE625CDA74372511A583EBA`). Його перша заява про ключ відкликає втрачений ключ 2026-C. Попередній реліз `repo-2026c` залишається без змін. `bootstrap.sh` довіряє новому ключу та додає репозиторій:

```ini
# /etc/pacman.conf
[sunshine]
SigLevel = PackageRequired DatabaseOptional
Server = https://github.com/tak0dan/sunshineos-repo/releases/download/repo-2026d
```

Реліз може бути старшим за рецепти в цій гілці: зміна рецепта доходить до користувачів лише з наступною публікацією.
`windfall` і `librepods` необов'язкові й не входять до ISO Sunshine OS; встановлюйте їх із цього репозиторію.
`bootstrap.sh` завантажує `sunshine-converge` з гілки `main`, тож однорядкова команда слідує каналу 2026 лише тоді, коли
`main` містить ці вихідні коди.

Наявний реліз `repo-2026c` залишається без змін. Системи на ньому не можуть перейти на `repo-2026d` через автентифіковане оновлення, бо парольна фраза підпису 2026-C недоступна.

## Політика пакування

Upstream-first: пакети, що існують в upstream, зберігають свої upstream-назви, `sunshine-*` — лише для інструментів, специфічних для Sunshine, а `[sunshine]`
є останнім репозиторієм у `pacman.conf` (після core, extra, multilib і chaotic-aur). Старі пакети-обгортки `sunshine-app-*` зникли:
застосунок — це його upstream-пакет (який саме, скаже каталог застосунків SunshineOS). Видання та місяці (`sunshine-edition-*`, `sunshine-moon-*`),
зоряна мапа та інші пакети, зібрані збіркою ISO (`SunshineOS/repo`), додаються до репозиторію скриптом `scripts/build-repo.sh`.

## Випуск

Наступний набір пакетів використовує окремий канал `repo-2026d` і ключ 2026-D.
Не чіпайте опубліковані канали `repo`, `repo-2026` і `repo-2026c`. Використовуйте
`scripts/release-channels.sh`, щоб підписати повний набір пакетів і новий канал
інструментів; заява 2026-D фіксує відкликання 2026-C:

```sh
repo-keys statement new --name sunshine --dir STATEMENT_DIR \
  --sign-with D529E172B85954614BE625CDA74372511A583EBA \
  --valid D529E172B85954614BE625CDA74372511A583EBA \
  --revoke 3C3DAF1291CF343D16E2C11C606C659613D69B87 \
  --gnupghome KEYDIR
SUNSHINE_KEYRING_SRC=/path/to/sunshine-keyring scripts/release-channels.sh \
  --key-dir KEYDIR --src /path/to/SunshineOS --packages /path/to/SunshineOS/repo \
  --statement-dir STATEMENT_DIR --out NEW_EMPTY_DIR
scripts/publish.sh NEW_EMPTY_DIR/repo-2026d
/path/to/SunshineOS/tools/publish-tools.sh --publish NEW_EMPTY_DIR/tools-2026d
```

Скрипти випуску читають адреси, піни та публічні ключі з checkout `sunshine-keyring`
(`SUNSHINE_KEYRING_SRC`, типово `../../newpkgs/sunshine-keyring`; для `check-channels.sh` також checkout `repo-keys`, `SUNSHINE_REPO_KEYS_SRC`, типово `../repo-keys`). `scripts/check-channels.sh` перевіряє, що
кілька файлів, які мусять повторювати ці значення, і далі узгоджені.

pacman слідує перенаправленням релізів, тож `pacman -Sy sunshine-base` працює так само, як із будь-яким іншим репозиторієм.

## Як система Arch стає Sunshine OS

`sunshine-doctor --fix` порівнює машину з бажаним станом і виправляє по одній речі. Кожен крок
ідемпотентний, тож запуск у циклі до коду завершення 0 приводить до збіжності будь-яку систему Arch, навіть зламану, що має лише
pacman (та сама ідея, що й у `garuda-health --fix`).

| Прохід | Що робить істинним | Потрібно |
|------|--------------------|-------|
| 1 | pacman працює: немає застарілого блокування, keyring ініціалізовано, дзеркала відповідають, немає незавершеного оновлення | pacman |
| 2 | спершу перевіряється ключ підпису, потім репозиторії впорядковуються в `pacman.conf`: core, extra, multilib, chaotic-aur, необов'язкові репозиторії, `[sunshine]` останнім (`sunshine-repo ensure`); якщо синхронізація бази даних зазнає невдачі, `pacman.conf` відновлюється | pacman |
| 3 | `sunshine-base` (і `sunshine-update`) встановлюються з `[sunshine]` як будь-який пакет | репозиторій із проходу 2 |
| 4 | конфігурації, хуки, скрипти та магазин на місці; служби ввімкнені; старі обгортки `sunshine-app-*` замінено (4b), необов'язкові репозиторії (4c) і сонце з його місяцями (4d) застосовано, коли про це просили | `sunshine-base` |
| 5 | ідентичність (`os-release`, `issue`, брендинг) відновлено; initramfs і меню GRUB перебудовано (включно із записом NixOS) | усе вище |

Правила: він ніколи не видаляє ваші пакети чи файли; не чіпає завантажувач чи розділи, якщо не задано
`--convert`; кожен прохід виводить, що змінив, а прохід, що нічого не змінює, означає «готово».

### Параметри

```sh
sunshine-converge --list-suns                         # сонця (видання) з їхніми місяцями та необов'язкові репозиторії
sunshine-converge --loop --sun betelgeuse --moons io,titan --repos cachyos
sunshine-converge --dry-run --sun capella             # лише повідомляє, що змінилося б
```

- `--sun NAME` і `--moons a,b,c`: після збіжності бази виконується `sunshine-flavor apply NAME --moons a,b,c --online` (за потреби спершу
  встановлюється `sunshine-starmap`). Місяці належать сонцю, тож `--moons` потребує `--sun`. Повторне застосування нічого не робить, коли вибір уже записано.
- `--repos cachyos,athena,garuda,steamos`: після встановлення бази — `sunshine-repos enable NAME` для кожного (типово: жодного). Інструмент перевіряє
  ключ репозиторію за закріпленим відбитком, перш ніж змінити `pacman.conf`; `[sunshine]` залишається останнім.
- Невідомі сонця, місяці чи назви репозиторіїв відхиляються з кодом завершення 2 до будь-яких змін (використовуються живі дані `sunshine-flavor` і
  `repos.toml`, якщо встановлено, інакше вбудований список; перевіряється ще раз перед застосуванням).
- Пакети-обгортки `sunshine-app-*`, що залишилися зі старіших систем, замінюються: upstream-пакети, від яких вони залежали, залишаються (позначені як явно
  встановлені), лише обгортка видаляється командою `pacman -Rdd`. Пакет, що не називається `sunshine-app-*` або містить власну програму, ніколи не чіпається.

Тести можуть спрямовувати конвертер на заглушки: `SUNSHINE_PACMAN_CONF`, `SUNSHINE_OS_RELEASE`, `SUNSHINE_STATE`, `SUNSHINE_REPO_TOOL`, `SUNSHINE_REPOS_TOOL`,
`SUNSHINE_FLAVOR_TOOL`, `SUNSHINE_REPOS_DATA`, `SUNSHINE_PACKAGE_LISTS`, `SUNSHINE_CONVERGE_TMP` (типові значення — справжні системні шляхи; `--root DIR` переносить їх під DIR).

З `--convert` він також вибирає тему входу Sunshine SDDM у `/etc/sddm.conf.d/zz-sunshine-theme.conf`. Цей drop-in
задає лише `[Theme] Current=sunshine`; автовхід, вибір сесій та інші ключі залишаються на місці. Іншу тему, яку
було обрано раніше, зберігають як `<file>.pre-sunshine`. Щоб повернути старий екран входу: `sudo sunshine-sddm-theme undo`.

## Структура

```
packages/      PKGBUILD усього, чого немає в офіційних репозиторіях (sunshine-base, sunshine-update, sunshine-store, ...)
package-list/  списки пакетів (робочий стіл, Hyprland)
scripts/       build-repo.sh (збирання), release-channels.sh (підпис), publish.sh (завантаження), перевірки та тести випуску
overlay/       файли, що постачаються sunshine-base, включно з sunshine-converge
tests/         тести (`python3 -m unittest discover tests`)
TODO.md        кроки та відкриті рішення
```

`sunshine-update` — окремий пакет, що володіє `/usr/bin/sunshine-update` і постачає
Evolution Engine; `sunshine-base` зберігає помічників оновлення/сповіщувач, але більше не встановлює цю
точку входу.

Див. [TODO.md](TODO.md).

## Ліцензія

Код: GPL-3.0-or-later, див. [LICENSE](LICENSE). Сторонні пакети зберігають власні ліцензії.
