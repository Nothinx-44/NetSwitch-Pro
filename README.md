# NetSwitch Pro

**Gestionnaire de profils réseau IP pour Windows**

Changez instantanément de configuration IP (adresse statique, masque, passerelle, DNS) en un clic. Idéal pour les techniciens IT, développeurs et utilisateurs multi-réseaux.

![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D4?style=flat)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat)
![Admin requis](https://img.shields.io/badge/admin-requis-red?style=flat)
![Licence](https://img.shields.io/badge/licence-MIT-green?style=flat)

---

## Fonctionnalités

- **Profils réseau** — Créez et gérez autant de profils IP statiques que nécessaire (IP, masque, passerelle, DNS primaire/secondaire)
- **Groupes** — Organisez vos profils en groupes, renommez-les, supprimez-les
- **Application en 1 clic** — Double-clic sur un profil pour l'appliquer immédiatement
- **Bouton DHCP rapide** — Repassez en DHCP sur n'importe quelle carte réseau en un clic depuis la sidebar
- **Rollback automatique** — La configuration précédente est sauvegardée avant chaque application ; un bouton `↩ Rollback` apparaît dans la barre de statut. Le mode d'origine (DHCP ou statique) et l'état IPv6 sont restaurés à l'identique
- **Contrôle d'IPv6 par profil** — Case à cocher optionnelle, décochée IPv6 n'est pas touché
- **Icône system tray** — Tourne en arrière-plan, appliquez un profil sans ouvrir l'app
- **Historique** — Conserve les 20 derniers profils appliqués
- **Import / Export** — Partagez vos profils via JSON
- **Mise à jour automatique** — Vérifie les nouvelles versions sur GitHub et valide l'archive par son empreinte SHA-256 avant installation
- **Thème sombre** — Interface personnalisée vert/noir

---

## Installation

1. Téléchargez `NetSwitchPro-<version>.zip` depuis la page [Releases](https://github.com/Nothinx-44/NetSwitch-Pro/releases)
2. Décompressez, puis double-cliquez sur **`NetSwitchPro.exe`**
3. Acceptez l'élévation UAC (droits administrateur requis)

> Exécutable autonome : ni installation, ni dépendance.

### Vérifier le téléchargement (optionnel)

Chaque release publie l'empreinte de l'archive dans un fichier `.zip.sha256`. Pour la contrôler :

```powershell
Get-FileHash .\NetSwitchPro-1.3.2.zip -Algorithm SHA256
```

Le résultat doit correspondre au contenu du fichier `.sha256`.

---

## Utilisation

| Action | Comment |
|--------|---------|
| Créer un profil | Clic sur **+ Nouveau client**, remplir les champs, **Enregistrer** |
| Appliquer un profil | Double-clic sur le client dans la liste, ou sélectionner + **Appliquer maintenant** |
| Importer la config actuelle | Sélectionner la carte réseau, clic sur **Importer config actuelle** |
| Passer en DHCP | Sélectionner la carte dans le dropdown sidebar, clic sur **→ DHCP** |
| Rollback | Clic sur **↩ Rollback** dans la barre de statut après une application |
| Groupes | Clic sur **+ Groupe**, assigner un client via le champ Groupe du formulaire |
| Fermer | La fenêtre se minimise dans le tray — clic droit sur l'icône pour quitter |

**Raccourcis :** `Ctrl+S` enregistre, `Entrée` applique.

### À propos d'IPv6

La case *« Désactiver IPv6 sur la carte lors de l'application »* est cochée par défaut, ce qui reproduit le comportement des versions précédentes. Décochez-la pour que le profil laisse IPv6 intact. Dans tous les cas, le rollback rétablit l'état IPv6 tel qu'il était avant l'application.

---

## Données

Les profils sont stockés dans `%APPDATA%\NetSwitchPro\` :

| Fichier | Contenu |
|---|---|
| `clients.json` | profils réseau |
| `groups.json` | groupes |
| `history.json` | historique des 20 derniers applies |
| `last_config.json` | sauvegarde servant au rollback (survit à un redémarrage) |
| `debug.log` | journal (500 dernières lignes) |

> Les données d'une version précédente sont migrées automatiquement au premier lancement.

---

## Prérequis

- Windows 10 / 11
- Droits administrateur
- PowerShell 5.1 (inclus dans Windows)

---

## Structure du projet

```
NetSwitchPro.ps1     point d'entrée : constantes, XAML, câblage des événements
lib/
  Logger.ps1         journalisation
  Helpers.ps1        validation IP/masque, conversions, boîte de saisie
  Persistence.ps1    lecture/écriture JSON, import/export
  Network.ps1        lecture des cartes, application des profils, rollback
  Tray.ps1           icône de notification et son menu
  Updater.ps1        vérification et installation des mises à jour
  UI.ps1             rendu de la liste, formulaire, groupes
build/Build.ps1      fusion des modules + compilation + archive + empreinte
```

## Compilation depuis les sources

```powershell
Install-Module -Name PS2EXE -Scope CurrentUser
.\build\Build.ps1
```

Le script lit la version dans la source, fusionne les modules en un fichier unique (PS2EXE n'embarque pas les fichiers chargés par dot-sourcing), vérifie la syntaxe, compile, puis produit dans `dist\` l'exécutable, l'archive `.zip` et son empreinte `.zip.sha256`.

Pour lancer sans compiler :

```powershell
powershell -ExecutionPolicy Bypass -File .\NetSwitchPro.ps1
```

> Le dossier `lib\` doit accompagner `NetSwitchPro.ps1`. L'exécutable compilé, lui, est autonome.

---

## Licence

[MIT](LICENSE) — © 2026 Nothinx-44

## Auteur

**Nothinx-44** — [github.com/Nothinx-44/NetSwitch-Pro](https://github.com/Nothinx-44/NetSwitch-Pro)
