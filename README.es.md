[English](README.md) | [Українська](README.uk.md) | [Español](README.es.md) | [Français](README.fr.md)

# sunshineos-repo

El repositorio de pacman y el plan «convertir cualquier sistema Arch» para [Sunshine OS](https://github.com/tak0dan/SunshineOS).

El nuevo canal de paquetes es `repo-2026d`, firmado con 2026-D (`D529E172B85954614BE625CDA74372511A583EBA`). Su primera declaración de clave revoca la clave 2026-C perdida. La publicación anterior `repo-2026c` permanece sin cambios. `bootstrap.sh` confía en la nueva clave y añade el repositorio:

```ini
# /etc/pacman.conf
[sunshine]
SigLevel = PackageRequired DatabaseOptional
Server = https://github.com/tak0dan/sunshineos-repo/releases/download/repo-2026d
```

La publicación puede ser más antigua que las recetas de esta rama: un cambio de receta solo llega a los usuarios con la siguiente publicación.
`windfall` y `librepods` son opcionales y no están en la ISO de Sunshine OS; instálalos desde este repositorio.
`bootstrap.sh` descarga `sunshine-converge` de la rama `main`, de modo que el comando de una línea sigue el canal 2026 solo cuando
`main` incluye estas fuentes.

La publicación existente `repo-2026c` permanece sin cambios. Los sistemas que la usan no pueden pasar a `repo-2026d` mediante una actualización autenticada porque la frase de contraseña de firma de 2026-C no está disponible.

## Política de empaquetado

Upstream primero: los paquetes que existen en el upstream conservan sus nombres del upstream, `sunshine-*` es solo para herramientas específicas de Sunshine, y `[sunshine]`
es el último repositorio en `pacman.conf` (después de core, extra, multilib y chaotic-aur). Los antiguos paquetes envoltorio `sunshine-app-*` ya no existen:
una aplicación es su paquete del upstream (el catálogo de aplicaciones de SunshineOS indica cuál). Las ediciones y lunas (`sunshine-edition-*`, `sunshine-moon-*`),
el mapa estelar y los demás paquetes construidos por la compilación de la ISO (`SunshineOS/repo`) se añaden al repositorio con `scripts/build-repo.sh`.

## Publicación

El siguiente conjunto de paquetes usa el canal independiente `repo-2026d` y la clave 2026-D.
Mantén intactos los canales publicados `repo`, `repo-2026` y `repo-2026c`. Usa
`scripts/release-channels.sh` para firmar el conjunto completo de paquetes y el nuevo canal
de herramientas; la declaración 2026-D registra la revocación de 2026-C:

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

Los scripts de publicación leen direcciones, pines y claves públicas de un checkout de `sunshine-keyring`
(`SUNSHINE_KEYRING_SRC`, por defecto `../../newpkgs/sunshine-keyring`; para `check-channels.sh` también un checkout de `repo-keys`, `SUNSHINE_REPO_KEYS_SRC`, por defecto `../repo-keys`). `scripts/check-channels.sh` comprueba que los
pocos archivos que deben repetir esos valores sigan coincidiendo.

pacman sigue las redirecciones de las publicaciones, así que `pacman -Sy sunshine-base` funciona como con cualquier otro repositorio.

## Cómo un sistema Arch se convierte en Sunshine OS

`sunshine-doctor --fix` compara la máquina con un estado deseado y repara una cosa cada vez. Cada paso es
idempotente, de modo que ejecutarlo en bucle hasta que termine con 0 converge cualquier sistema Arch, incluso uno roto que solo tenga
pacman (la misma idea que `garuda-health --fix`).

| Paso | Qué hace cierto | Necesita |
|------|--------------------|-------|
| 1 | pacman funciona: sin bloqueo obsoleto, llavero de claves inicializado, los espejos responden, sin actualización a medias | pacman |
| 2 | primero se verifica la clave de firma y luego se ordenan los repositorios en `pacman.conf`: core, extra, multilib, chaotic-aur, repositorios opcionales, `[sunshine]` al final (`sunshine-repo ensure`); si falla la sincronización de la base de datos se restaura `pacman.conf` | pacman |
| 3 | `sunshine-base` (y `sunshine-update`) se instalan desde `[sunshine]` como cualquier paquete | el repositorio del paso 2 |
| 4 | configuraciones, hooks, scripts y la tienda en su sitio; servicios activados; antiguos envoltorios `sunshine-app-*` sustituidos (4b), repositorios opcionales (4c) y el sol con sus lunas (4d) aplicados cuando se piden | `sunshine-base` |
| 5 | identidad (`os-release`, `issue`, marca) restaurada; initramfs y menú de GRUB reconstruidos (incluida la entrada de NixOS) | todo lo anterior |

Reglas: nunca elimina tus paquetes ni tus archivos; no toca el cargador de arranque ni las particiones salvo que se indique
`--convert`; cada paso imprime lo que cambió, y un paso que no cambia nada significa «hecho».

### Opciones

```sh
sunshine-converge --list-suns                         # los soles (ediciones) con sus lunas, y los repositorios opcionales
sunshine-converge --loop --sun betelgeuse --moons io,titan --repos cachyos
sunshine-converge --dry-run --sun capella             # solo dice qué cambiaría
```

- `--sun NAME` y `--moons a,b,c`: una vez convergida la base, se ejecuta `sunshine-flavor apply NAME --moons a,b,c --online` (`sunshine-starmap`
  se instala antes si hace falta). Las lunas pertenecen a un sol, así que `--moons` necesita `--sun`. Aplicar de nuevo no hace nada cuando la elección ya está registrada.
- `--repos cachyos,athena,garuda,steamos`: tras instalar la base, `sunshine-repos enable NAME` para cada uno (por defecto: ninguno). La herramienta comprueba
  la clave del repositorio con una huella fijada antes de cambiar `pacman.conf`; `[sunshine]` sigue al final.
- Los soles, lunas o nombres de repositorios desconocidos se rechazan con estado de salida 2 antes de cambiar nada (se usan los datos vivos de `sunshine-flavor` y
  `repos.toml` cuando están instalados, y si no una lista integrada; se vuelve a comprobar antes de aplicar).
- Los paquetes envoltorio `sunshine-app-*` que quedan de sistemas antiguos se sustituyen: los paquetes del upstream de los que dependían se mantienen (marcados como instalados
  explícitamente), solo se elimina el envoltorio con `pacman -Rdd`. Un paquete que no se llame `sunshine-app-*`, o que incluya un programa propio, nunca se toca.

Las pruebas pueden apuntar el conversor a simulaciones: `SUNSHINE_PACMAN_CONF`, `SUNSHINE_OS_RELEASE`, `SUNSHINE_STATE`, `SUNSHINE_REPO_TOOL`, `SUNSHINE_REPOS_TOOL`,
`SUNSHINE_FLAVOR_TOOL`, `SUNSHINE_REPOS_DATA`, `SUNSHINE_PACKAGE_LISTS`, `SUNSHINE_CONVERGE_TMP` (los valores por defecto son las rutas reales del sistema; `--root DIR` las mueve bajo DIR).

Con `--convert` también selecciona el tema de inicio de sesión Sunshine de SDDM en `/etc/sddm.conf.d/zz-sunshine-theme.conf`. Ese drop-in
solo define `[Theme] Current=sunshine`; el inicio de sesión automático, las sesiones elegidas y otras claves se quedan donde están. Un tema distinto que
se hubiera elegido antes se respalda como `<file>.pre-sunshine`. Para recuperar la pantalla de inicio de sesión anterior: `sudo sunshine-sddm-theme undo`.

## Estructura

```
packages/      PKGBUILD de todo lo que no está en los repositorios oficiales (sunshine-base, sunshine-update, sunshine-store, ...)
package-list/  listas de paquetes (escritorio, Hyprland)
scripts/       build-repo.sh (compilación), release-channels.sh (firma), publish.sh (subida), comprobaciones y pruebas de publicación
overlay/       archivos que incluye sunshine-base, entre ellos sunshine-converge
tests/         pruebas (`python3 -m unittest discover tests`)
TODO.md        pasos y decisiones abiertas
```

`sunshine-update` es el paquete dedicado que posee `/usr/bin/sunshine-update` e incluye el
Evolution Engine; `sunshine-base` conserva los ayudantes de actualización/el notificador pero ya no instala ese
punto de entrada.

Véase [TODO.md](TODO.md).

## Licencia

Código: GPL-3.0-or-later, véase [LICENSE](LICENSE). Los paquetes de terceros conservan sus propias licencias.
