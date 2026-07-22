# Changelog

Format : [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) · Versionnage : [SemVer](https://semver.org/lang/fr/)

## [1.3.2] - 2026-07-22

### Corrigé

- **La vérification d'empreinte rejetait toute mise à jour.** GitHub sert l'asset
  `.zip.sha256` en `application/octet-stream` : `Invoke-WebRequest` renvoie alors un
  `byte[]`, dont la conversion en chaîne produit la liste des valeurs décimales des
  octets. Comme ce sont des chiffres, le filtre hexadécimal ne les éliminait pas et
  l'empreinte comparée n'avait aucun sens. L'empreinte est désormais téléchargée dans
  un fichier puis extraite par expression régulière, ce qui accepte aussi bien une
  empreinte seule que le format `<hash>  <fichier>`.

  Défaut introduit en 1.3.1 : l'installation échouait de façon sûre (archive refusée),
  jamais en installant un contenu non vérifié.

## [1.3.1] - 2026-07-22

### Corrigé

- **Le dépôt était incompilable.** `NetSwitchPro.ps1` chargeait sept modules `lib\*.ps1`
  qui n'avaient jamais été publiés. Les modules sont désormais dans le dépôt, et le
  script affiche un message clair si l'un d'eux manque au lieu d'échouer en silence.
- **Le menu du system tray appliquait toujours le dernier profil.** Les gestionnaires
  de clic partageaient la variable de boucle, faute de `GetNewClosure()` : quelle que
  soit l'entrée choisie, c'était le dernier client de la liste qui était appliqué.
- **Le rollback figeait un bail DHCP en adresse statique.** La sauvegarde ne relevait
  pas le mode de la carte : restaurer une carte qui était en DHCP réappliquait l'adresse
  du bail en statique. Le mode DHCP et l'état IPv6 sont maintenant sauvegardés et restaurés.
- **La mise à jour automatique ne pouvait pas fonctionner.** Le chemin de l'exécutable
  était résolu via `$MyInvocation.MyCommand.Path` à l'intérieur d'une fonction, où il
  vaut toujours `$null` — le `robocopy` d'installation partait donc vers un dossier vide.
- **L'élévation UAC n'élevait rien** : le contrôle affichait une boîte de dialogue et
  quittait, en appelant `MessageBox` avant le chargement de `System.Windows.Forms`.
  Le script se relance désormais réellement en administrateur.
- **Masques de sous-réseau non contigus acceptés** (`255.0.255.0` était converti en `/16`),
  et repli silencieux sur `/24` quand la conversion échouait.
- **Passerelle hors sous-réseau acceptée** : la configuration s'appliquait sans erreur
  et ne routait rien. Adresse réseau et broadcast sont également refusées.
- **Le filtre de recherche cassait** sur les noms ressemblant au filigrane : celui-ci
  était retiré par `-replace`, donc par une expression régulière où `.` correspond à
  n'importe quel caractère. C'est maintenant un état, plus un contenu.
- Les adresses APIPA (`169.254.x.x`) ne sont plus prises pour une configuration valide.
- L'import JSON rejette les profils dont l'IP ou le masque sont invalides.
- Le bouton Rollback apparaît aussi après une application depuis le tray.

### Sécurité

- **La mise à jour automatique vérifie l'archive.** Le `.zip` téléchargé est comparé à
  l'empreinte SHA-256 publiée en asset séparé ; en cas d'écart, ou d'absence d'empreinte,
  l'installation est refusée et la page de release est ouverte à la place. Auparavant une
  archive arbitraire pouvait écraser le dossier d'installation dans un processus élevé.
- L'archive doit contenir `NetSwitchPro.*`, faute de quoi le remplacement est annulé.
- TLS 1.2 forcé sur les appels à l'API GitHub.

### Ajouté

- **Désactivation d'IPv6 devenue optionnelle**, par profil, via une case à cocher.
  Jusqu'ici IPv6 était désactivé à chaque application sans être jamais réactivé, y
  compris par le rollback. Les profils existants conservent ce comportement.
- `build/Build.ps1` : fusionne les modules, vérifie la syntaxe, compile via PS2EXE et
  produit l'archive et son empreinte prêtes à publier.
- Licence MIT, `.gitignore`, ce changelog.
- La barre d'info carte indique le mode courant (`[DHCP]` / `[Statique]`).

### Modifié

- L'exécutable n'est plus versionné dans git : il est publié en asset de release.
- La bascule DHCP passe par une fonction unique, partagée avec le rollback.

## [1.3.0] - 2026-05-11

- Persistance du rollback sur disque, timeout de 10 s sur l'application d'un profil,
  logs structurés, découpage en modules, désactivation systématique d'IPv6.

## [1.2.2] - 2026-05-07

- Groupes de profils, duplication, import/export JSON, icône de notification.

[1.3.2]: https://github.com/Nothinx-44/NetSwitch-Pro/releases/tag/1.3.2
[1.3.1]: https://github.com/Nothinx-44/NetSwitch-Pro/releases/tag/1.3.1
[1.3.0]: https://github.com/Nothinx-44/NetSwitch-Pro/releases/tag/1.3
[1.2.2]: https://github.com/Nothinx-44/NetSwitch-Pro/releases/tag/1.2.2
