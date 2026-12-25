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

```sh
curl -fsSL https://raw.githubusercontent.com/tak0dan/sunshineos-repo/main/bootstrap.sh | sudo sh -s -- --loop --convert
```

`sunshine-converge` порівнює машину з бажаним станом і виправляє по одній речі. Кожен крок ідемпотентний, тож запуск у циклі
до коду завершення 0 приводить до збіжності будь-яку підтримувану систему Arch, навіть зламану, що має лише pacman (та сама ідея, що й у `garuda-health --fix`).
Він бере все з підписаних пакетів (`sunshine-base` і пакети, від яких він залежить); власні файли є лише в конвертера, засобу застосування
вмісту, помічника SDDM і міграції обгорток, які `sunshine-base` теж постачає. `SUNSHINE_CONVERGE_REF=<тег або коміт> sh bootstrap.sh`
фіксує сам конвертер.

| Прохід | Що робить істинним | Потрібно |
|------|--------------------|-------|
| 0 (`--convert`) | система підтримується, вільно 5 GiB, завантажувач розпізнано; стан до першої зміни записується в `/var/lib/sunshine/pre-conversion` | |
| 1 | pacman працює: немає застарілого блокування, keyring і його локальний ключ підпису ініціалізовано, дзеркала відповідають | pacman |
| 2 | обирається канал, закріплений ключ підпису перевіряється й довіряється, потім `[sunshine]` ставиться останнім у `pacman.conf` (`PackageRequired DatabaseOptional`, як в ISO); якщо синхронізація бази даних зазнає невдачі, `pacman.conf` відновлюється | мережа |
| 3 | система оновлюється (ніколи не часткове оновлення), встановлюється `sunshine-base` | репозиторій із проходу 2 |
| 4 | списки пакетів (`/usr/share/sunshine/package-lists`, із `sunshine-base`), вміст Hyprland, старі обгортки `sunshine-app-*` замінено, необов'язкові репозиторії, сонце і місяці; 4e: каркас догляду (нижче) | `sunshine-base` |
| 5-7 (`--convert`) | ідентичність (`os-release`, `issue`), служби й таймери, тема входу Sunshine для SDDM, меню GRUB | усе вище |

### Підтримувані системи

| Система | Результат |
|---|---|
| Arch Linux, EndeavourOS, CachyOS | конвертується |
| Garuda та інші системи з `ID_LIKE=arch` | лише з `--force-derivative` (їхні репозиторії можуть конфліктувати з репозиторіями Sunshine) |
| Manjaro (і BigLinux), SteamOS, Artix та інші системи без systemd, будь-що не на основі Arch | відмова з поясненням причини; нічого не змінюється |
| GRUB | меню перебудовується: нове меню створюється в тимчасовому файлі, `grub-script-check`, резервна копія `grub.cfg.pre-sunshine`; якщо нове меню втратило б записи інших систем (Windows, інший Linux; os-prober), воно не встановлюється, і вам кажуть, що ввімкнути |
| systemd-boot, rEFInd, невідомі завантажувачі | не чіпаються, із приміткою (власні записи завантажувального меню Sunshine існують лише для GRUB); `--no-boot` робить те саме на GRUB |
| Secure Boot | не чіпається: ядро, завантажувач і їхні підписи залишаються вашими |
| корінь btrfs | вмикаються таймери обслуговування btrfs (ISO робить те саме); ext4 та інші нічого не потребують |

### Канал і ключ

Підписані канали: `repo-2026d` (пакети) і `tools-2026d` (інструменти), ключ `D529E172B85954614BE625CDA74372511A583EBA` (2026-D).
Конвертер закріплює лише цей відбиток. Адреса обирається в такому порядку: `--repo-url`, встановлений `channels.conf` із `sunshine-keyring`,
найновіший реліз `repo-YYYYx` цього репозиторію, `SUNSHINE_REPO_MIRRORS`, закріплена типова; перша, що відповідає і чий опублікований
файл ключа містить закріплений ключ, перемагає (решта пропускаються з повідомленням). Другого публічного дзеркала ще немає. Пакети перевіряються завжди
(`PackageRequired`); ключу ніколи не довіряють без відбитка.

### Перед першою зміною та скасування

Перш ніж щось змінюється, у `/var/lib/sunshine/pre-conversion` потрапляють `os-release`, `pacman.conf`, mirrorlist, `/etc/default/grub`, `grub.cfg`,
`fstab`, drop-in-файли SDDM, списки пакетів, посилання на менеджер входу та (коли для `/` налаштовано snapper) знімок кореня. `sudo sunshine-converge --undo`
повертає файли на місце (меню GRUB лише якщо воно проходить `grub-script-check`), скасовує тему входу і вимикає юніти, які converge увімкнув.
Він не видаляє жодного пакета й жодного вашого файла.

### Каркас догляду (крок 4e)

Коли встановлені пакети його містять: встановлюється `sunshine-care`, `sunshine-selfheal verify` має завершитися з 0 (інакше виконується `repair`, потім
verify знову), `sunshine-care check` має бути чистим, а з `--convert` вмикаються юніти догляду, здоров'я та сповіщувача оновлень. Те, чого встановлені
пакети ще не постачають, повідомляється (рядки `·`), але ніколи не імітується.

Правила: він ніколи не видаляє ваші пакети чи файли; не чіпає завантажувач чи розділи, якщо не задано `--convert`; кожен прохід виводить,
що змінив, а прохід, що нічого не змінює, означає «готово». Код завершення: 0 готово, 1 щось змінено, 2 щось потребує вас.

### Перевірено і ні

Див. [TODO.md](TODO.md) (розділ «Verification status»).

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
