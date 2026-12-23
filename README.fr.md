[English](README.md) | [Українська](README.uk.md) | [Español](README.es.md) | [Français](README.fr.md)

# sunshineos-repo

Le dépôt pacman et le plan « convertir n'importe quel système Arch » pour [Sunshine OS](https://github.com/tak0dan/SunshineOS).

Le nouveau canal de paquets est `repo-2026d`, signé par 2026-D (`D529E172B85954614BE625CDA74372511A583EBA`). Sa première déclaration de clé révoque la clé 2026-C perdue. La publication précédente `repo-2026c` reste inchangée. `bootstrap.sh` fait confiance à la nouvelle clé et ajoute le dépôt :

```ini
# /etc/pacman.conf
[sunshine]
SigLevel = PackageRequired DatabaseOptional
Server = https://github.com/tak0dan/sunshineos-repo/releases/download/repo-2026d
```

La publication peut être plus ancienne que les recettes de cette branche : un changement de recette n'atteint les utilisateurs qu'avec la prochaine publication.
`windfall` et `librepods` sont facultatifs et ne figurent pas sur l'ISO de Sunshine OS ; installez-les depuis ce dépôt.
`bootstrap.sh` télécharge `sunshine-converge` depuis la branche `main`, donc la commande en une ligne ne suit le canal 2026 que lorsque
`main` contient ces sources.

La publication existante `repo-2026c` reste inchangée. Les systèmes qui l'utilisent ne peuvent pas passer à `repo-2026d` par une mise à jour authentifiée, car la phrase secrète de signature de 2026-C n'est pas disponible.

## Politique d'empaquetage

Amont d'abord : les paquets qui existent en amont gardent leurs noms amont, `sunshine-*` n'est que pour les outils propres à Sunshine, et `[sunshine]`
est le dernier dépôt dans `pacman.conf` (après core, extra, multilib et chaotic-aur). Les anciens paquets enveloppes `sunshine-app-*` ont disparu :
une application est son paquet amont (le catalogue d'applications de SunshineOS dit lequel). Les éditions et lunes (`sunshine-edition-*`, `sunshine-moon-*`),
la carte stellaire et les autres paquets construits par la construction de l'ISO (`SunshineOS/repo`) sont ajoutés au dépôt par `scripts/build-repo.sh`.

## Publication

Le prochain ensemble de paquets utilise le canal séparé `repo-2026d` et la clé 2026-D.
Laissez intacts les canaux publiés `repo`, `repo-2026` et `repo-2026c`. Utilisez
`scripts/release-channels.sh` pour signer l'ensemble complet de paquets et le nouveau canal
d'outils ; la déclaration 2026-D consigne la révocation de 2026-C :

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

Les scripts de publication lisent les adresses, les épingles et les clés publiques depuis un checkout de `sunshine-keyring`
(`SUNSHINE_KEYRING_SRC`, par défaut `../../newpkgs/sunshine-keyring` ; pour `check-channels.sh` aussi un checkout de `repo-keys`, `SUNSHINE_REPO_KEYS_SRC`, par défaut `../repo-keys`). `scripts/check-channels.sh` vérifie que les
quelques fichiers qui doivent répéter ces valeurs concordent toujours.

pacman suit les redirections des publications, donc `pacman -Sy sunshine-base` fonctionne comme avec n'importe quel autre dépôt.

## Comment un système Arch devient Sunshine OS

`sunshine-doctor --fix` compare la machine à un état souhaité et répare une chose à la fois. Chaque étape est
idempotente, donc l'exécuter en boucle jusqu'à la sortie 0 fait converger tout système Arch, même cassé, qui n'a que
pacman (même idée que `garuda-health --fix`).

| Passe | Ce qu'elle rend vrai | Nécessite |
|------|--------------------|-------|
| 1 | pacman fonctionne : pas de verrou périmé, trousseau de clés initialisé, les miroirs répondent, pas de mise à niveau inachevée | pacman |
| 2 | la clé de signature est d'abord vérifiée, puis les dépôts sont ordonnés dans `pacman.conf` : core, extra, multilib, chaotic-aur, dépôts facultatifs, `[sunshine]` en dernier (`sunshine-repo ensure`) ; si la synchronisation de la base échoue, `pacman.conf` est restauré | pacman |
| 3 | `sunshine-base` (et `sunshine-update`) sont installés depuis `[sunshine]` comme n'importe quel paquet | le dépôt de la passe 2 |
| 4 | configurations, hooks, scripts et la boutique en place ; services activés ; anciens enveloppes `sunshine-app-*` remplacées (4b), dépôts facultatifs (4c) et le soleil avec ses lunes (4d) appliqués sur demande | `sunshine-base` |
| 5 | identité (`os-release`, `issue`, marque) restaurée ; initramfs et menu GRUB reconstruits (y compris l'entrée NixOS) | tout ce qui précède |

Règles : il ne supprime jamais vos paquets ni vos fichiers ; il ne touche ni au chargeur d'amorçage ni aux partitions sauf si
`--convert` est donné ; chaque passe affiche ce qu'elle a changé, et une passe qui ne change rien signifie « terminé ».

### Options

```sh
sunshine-converge --list-suns                         # les soleils (éditions) avec leurs lunes, et les dépôts facultatifs
sunshine-converge --loop --sun betelgeuse --moons io,titan --repos cachyos
sunshine-converge --dry-run --sun capella             # indique seulement ce qui changerait
```

- `--sun NAME` et `--moons a,b,c` : une fois la base convergée, `sunshine-flavor apply NAME --moons a,b,c --online` est exécuté (`sunshine-starmap`
  est d'abord installé si nécessaire). Les lunes appartiennent à un soleil, donc `--moons` nécessite `--sun`. Réappliquer ne fait rien lorsque le choix est déjà enregistré.
- `--repos cachyos,athena,garuda,steamos` : une fois la base installée, `sunshine-repos enable NAME` pour chacun (par défaut : aucun). L'outil vérifie
  la clé du dépôt par rapport à une empreinte épinglée avant de modifier `pacman.conf` ; `[sunshine]` reste en dernier.
- Les soleils, lunes ou noms de dépôts inconnus sont refusés avec le code de sortie 2 avant tout changement (les données vivantes de `sunshine-flavor` et
  `repos.toml` sont utilisées lorsqu'ils sont installés, sinon une liste intégrée ; elle est revérifiée avant l'application).
- Les paquets enveloppes `sunshine-app-*` restés d'anciens systèmes sont remplacés : les paquets amont dont ils dépendaient restent (marqués comme installés
  explicitement), seule l'enveloppe est supprimée avec `pacman -Rdd`. Un paquet qui ne s'appelle pas `sunshine-app-*`, ou qui fournit un programme propre, n'est jamais touché.

Les tests peuvent diriger le convertisseur vers des simulations : `SUNSHINE_PACMAN_CONF`, `SUNSHINE_OS_RELEASE`, `SUNSHINE_STATE`, `SUNSHINE_REPO_TOOL`, `SUNSHINE_REPOS_TOOL`,
`SUNSHINE_FLAVOR_TOOL`, `SUNSHINE_REPOS_DATA`, `SUNSHINE_PACKAGE_LISTS`, `SUNSHINE_CONVERGE_TMP` (les valeurs par défaut sont les vrais chemins du système ; `--root DIR` les déplace sous DIR).

Avec `--convert`, il sélectionne aussi le thème de connexion Sunshine de SDDM dans `/etc/sddm.conf.d/zz-sunshine-theme.conf`. Ce drop-in
ne définit que `[Theme] Current=sunshine` ; la connexion automatique, les choix de session et les autres clés restent où ils sont. Un thème différent qui avait
été choisi auparavant est sauvegardé sous `<file>.pre-sunshine`. Pour remettre l'ancien écran de connexion : `sudo sunshine-sddm-theme undo`.

## Organisation

```
packages/      PKGBUILD de tout ce qui n'est pas dans les dépôts officiels (sunshine-base, sunshine-update, sunshine-store, ...)
package-list/  listes de paquets (bureau, Hyprland)
scripts/       build-repo.sh (construction), release-channels.sh (signature), publish.sh (téléversement), vérifications et tests de publication
overlay/       fichiers fournis par sunshine-base, dont sunshine-converge
tests/         tests (`python3 -m unittest discover tests`)
TODO.md        étapes et décisions ouvertes
```

`sunshine-update` est le paquet dédié qui possède `/usr/bin/sunshine-update` et fournit
l'Evolution Engine ; `sunshine-base` garde les assistants de mise à jour/le notificateur mais n'installe plus ce
point d'entrée.

Voir [TODO.md](TODO.md).

## Licence

Code : GPL-3.0-or-later, voir [LICENSE](LICENSE). Les paquets tiers conservent leurs propres licences.
