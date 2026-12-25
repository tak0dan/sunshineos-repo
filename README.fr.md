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
une application est son paquet amont (le catalogue d'applications de SunshineOS dit lequel). Les éditions et Moons (`sunshine-edition-*`, `sunshine-moon-*`),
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

```sh
curl -fsSL https://raw.githubusercontent.com/tak0dan/sunshineos-repo/main/bootstrap.sh | sudo sh -s -- --loop --convert
```

`sunshine-converge` compare la machine à un état souhaité et répare une chose à la fois. Chaque étape est idempotente, donc l'exécuter en boucle
jusqu'à la sortie 0 fait converger tout système Arch pris en charge, même cassé, qui n'a que pacman (même idée que `garuda-health --fix`).
Il prend tout dans les paquets signés (`sunshine-base` et les paquets dont il dépend) ; les seuls fichiers qui lui sont propres sont le convertisseur, l'applicateur
de contenu, l'assistant SDDM et la migration des enveloppes, que `sunshine-base` fournit aussi. `SUNSHINE_CONVERGE_REF=<étiquette ou commit> sh bootstrap.sh`
épingle le convertisseur lui-même.

| Passe | Ce qu'elle rend vrai | Nécessite |
|------|--------------------|-------|
| 0 (`--convert`) | le système est pris en charge, 5 GiB sont libres, le chargeur d'amorçage est reconnu ; l'état avant le premier changement est enregistré dans `/var/lib/sunshine/pre-conversion` | |
| 1 | pacman fonctionne : pas de verrou périmé, trousseau de clés et sa clé de signature locale initialisés, les miroirs répondent | pacman |
| 2 | le canal est choisi, la clé de signature épinglée est vérifiée et approuvée, puis `[sunshine]` est placé en dernier dans `pacman.conf` (`PackageRequired DatabaseOptional`, comme l'ISO) ; si la synchronisation de la base échoue, `pacman.conf` est restauré | réseau |
| 3 | le système est mis à niveau (jamais une mise à niveau partielle), `sunshine-base` est installé | le dépôt de la passe 2 |
| 4 | les listes de paquets (`/usr/share/sunshine/package-lists`, de `sunshine-base`), le contenu Hyprland, anciennes enveloppes `sunshine-app-*` remplacées, dépôts facultatifs, le Sun et les Moons ; 4e : le cadre de soin (ci-dessous) | `sunshine-base` |
| 5-7 (`--convert`) | identité (`os-release`, `issue`), services et minuteurs, le thème de connexion Sunshine pour SDDM, le menu GRUB | tout ce qui précède |

### Systèmes pris en charge

| Système | Résultat |
|---|---|
| Arch Linux, EndeavourOS, CachyOS | converti |
| Garuda et autres systèmes `ID_LIKE=arch` | seulement avec `--force-derivative` (leurs dépôts peuvent entrer en conflit avec ceux de Sunshine) |
| Manjaro (et BigLinux), SteamOS, Artix et autres systèmes sans systemd, tout ce qui n'est pas basé sur Arch | refusé avec la raison ; rien n'est modifié |
| GRUB | le menu est reconstruit : nouveau menu fait dans un fichier temporaire, `grub-script-check`, sauvegarde `grub.cfg.pre-sunshine` ; si le nouveau menu perdait des entrées d'autres systèmes (Windows, autre Linux ; os-prober) il n'est pas installé et on vous dit quoi activer |
| systemd-boot, rEFInd, chargeurs inconnus | laissés tels quels, avec une note (les entrées propres au menu de démarrage de Sunshine n'existent que pour GRUB) ; `--no-boot` fait la même chose sur GRUB |
| Secure Boot | non touché : le noyau, le chargeur d'amorçage et leurs signatures restent les vôtres |
| racine btrfs | les minuteurs de maintenance btrfs sont activés (l'ISO fait de même) ; ext4 et les autres n'ont besoin de rien |

### Le canal et la clé

Les canaux signés sont `repo-2026d` (paquets) et `tools-2026d` (outils), clé `D529E172B85954614BE625CDA74372511A583EBA` (2026-D).
Le convertisseur n'épingle que cette empreinte. L'adresse est choisie dans cet ordre : `--repo-url`, le `channels.conf` installé de `sunshine-keyring`,
la publication `repo-YYYYx` la plus récente de ce dépôt, `SUNSHINE_REPO_MIRRORS`, la valeur par défaut épinglée ; la première qui répond et dont le
fichier de clé publié contient la clé épinglée l'emporte (les autres sont ignorées avec un message). Il n'existe pas encore de second miroir public. Les paquets sont toujours vérifiés
(`PackageRequired`) ; la clé n'est jamais approuvée sans l'empreinte.

### Avant le premier changement, et annulation

Avant tout changement, `/var/lib/sunshine/pre-conversion` reçoit `os-release`, `pacman.conf`, la liste des miroirs, `/etc/default/grub`, `grub.cfg`,
`fstab`, les drop-ins SDDM, les listes de paquets, le lien du gestionnaire de connexion et (quand snapper est configuré pour `/`) un instantané de la racine. `sudo sunshine-converge --undo`
remet les fichiers en place (le menu GRUB seulement s'il passe `grub-script-check`), annule le thème de connexion et désactive les unités que converge a activées.
Il ne supprime aucun paquet ni aucun de vos fichiers.

### Le cadre de soin (étape 4e)

Quand les paquets installés le fournissent : `sunshine-care` est installé, `sunshine-selfheal verify` doit sortir avec 0 (sinon `repair` s'exécute, puis
verify de nouveau), `sunshine-care check` doit être propre, et avec `--convert` les unités de soin, de santé et de notification des mises à jour sont activées. Ce que les paquets
installés ne fournissent pas encore est signalé (lignes `·`), jamais simulé.

Règles : il ne supprime jamais vos paquets ni vos fichiers ; il ne touche ni au chargeur d'amorçage ni aux partitions sauf si `--convert` est donné ; chaque passe affiche
ce qu'elle a changé, et une passe qui ne change rien signifie « terminé ». État de sortie : 0 terminé, 1 quelque chose a changé, 2 quelque chose a besoin de vous.

### Vérifié, et non

Voir [TODO.md](TODO.md) (section « Verification status »).

### Options

```sh
sunshine-converge --list-suns                         # les Suns (éditions) avec leurs Moons, et les dépôts facultatifs
sunshine-converge --loop --sun betelgeuse --moons io,titan --repos cachyos
sunshine-converge --dry-run --sun capella             # indique seulement ce qui changerait
```

- `--sun NAME` et `--moons a,b,c` : une fois la base convergée, `sunshine-flavor apply NAME --moons a,b,c --online` est exécuté (`sunshine-starmap`
  est d'abord installé si nécessaire). Les Moons appartiennent à un Sun, donc `--moons` nécessite `--sun`. Réappliquer ne fait rien lorsque le choix est déjà enregistré.
- `--repos cachyos,athena,garuda,steamos` : une fois la base installée, `sunshine-repos enable NAME` pour chacun (par défaut : aucun). L'outil vérifie
  la clé du dépôt par rapport à une empreinte épinglée avant de modifier `pacman.conf` ; `[sunshine]` reste en dernier.
- Les Suns, Moons ou noms de dépôts inconnus sont refusés avec le code de sortie 2 avant tout changement (les données vivantes de `sunshine-flavor` et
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
