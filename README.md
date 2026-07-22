# NetSwitch Pro

**Gestionnaire de profils rÃ©seau IP pour Windows**

Changez instantanÃ©ment de configuration IP (adresse statique, masque, passerelle, DNS) en un clic. IdÃ©al pour les techniciens IT, dÃ©veloppeurs et utilisateurs multi-rÃ©seaux.

![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D4?style=flat)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat)
![Admin requis](https://img.shields.io/badge/admin-requis-red?style=flat)
![Licence](https://img.shields.io/badge/licence-MIT-green?style=flat)

---

## FonctionnalitÃ©s

- **Profils rÃ©seau** â€” CrÃ©ez et gÃ©rez autant de profils IP statiques que nÃ©cessaire (IP, masque, passerelle, DNS primaire/secondaire)
- **Groupes** â€” Organisez vos profils en groupes, renommez-les, supprimez-les
- **Application en 1 clic** â€” Double-clic sur un profil pour l'appliquer immÃ©diatement
- **Bouton DHCP rapide** â€” Repassez en DHCP sur n'importe quelle carte rÃ©seau en un clic depuis la sidebar
- **Rollback automatique** â€” La configuration prÃ©cÃ©dente est sauvegardÃ©e avant chaque application ; un bouton `â†© Rollback` apparaÃ®t dans la barre de statut. Le mode d'origine (DHCP ou statique) et l'Ã©tat IPv6 sont restaurÃ©s Ã  l'identique
- **ContrÃ´le d'IPv6 par profil** â€” Case Ã  cocher optionnelle, dÃ©cochÃ©e IPv6 n'est pas touchÃ©
- **IcÃ´ne system tray** â€” Tourne en arriÃ¨re-plan, appliquez un profil sans ouvrir l'app
- **Historique** â€” Conserve les 20 derniers profils appliquÃ©s
- **Import / Export** â€” Partagez vos profils via JSON
- **Mise Ã  jour automatique** â€” VÃ©rifie les nouvelles versions sur GitHub et valide l'archive par son empreinte SHA-256 avant installation
- **ThÃ¨me sombre** â€” Interface personnalisÃ©e vert/noir

---

## Installation

1. TÃ©lÃ©chargez `NetSwitchPro-<version>.zip` depuis la page [Releases](https://github.com/Nothinx-44/NetSwitch-Pro/releases)
2. DÃ©compressez, puis double-cliquez sur **`NetSwitchPro.exe`**
3. Acceptez l'Ã©lÃ©vation UAC (droits administrateur requis)

> ExÃ©cutable autonome : ni installation, ni dÃ©pendance.

### VÃ©rifier le tÃ©lÃ©chargement (optionnel)

Chaque release publie l'empreinte de l'archive dans un fichier `.zip.sha256`. Pour la contrÃ´ler :

```powershell
Get-FileHash .\NetSwitchPro-1.3.2.zip -Algorithm SHA256
```

Le rÃ©sultat doit correspondre au contenu du fichier `.sha256`.

---

## Utilisation

| Action | Comment |
|--------|---------|
| CrÃ©er un profil | Clic sur **+ Nouveau client**, remplir les champs, **Enregistrer** |
| Appliquer un profil | Double-clic sur le client dans la liste, ou sÃ©lectionner + **Appliquer maintenant** |
| Importer la config actuelle | SÃ©lectionner la carte rÃ©seau, clic sur **Importer config actuelle** |
| Passer en DHCP | SÃ©lectionner la carte dans le dropdown sidebar, clic sur **â†’ DHCP** |
| Rollback | Clic sur **â†© Rollback** dans la barre de statut aprÃ¨s une application |
| Groupes | Clic sur **+ Groupe**, assigner un client via le champ Groupe du formulaire |
| Fermer | La fenÃªtre se minimise dans le tray â€” clic droit sur l'icÃ´ne pour quitter |

**Raccourcis :** `Ctrl+S` enregistre, `EntrÃ©e` applique.

### Ã€ propos d'IPv6

La case *Â« DÃ©sactiver IPv6 sur la carte lors de l'application Â»* est cochÃ©e par dÃ©faut, ce qui reproduit le comportement des versions prÃ©cÃ©dentes. DÃ©cochez-la pour que le profil laisse IPv6 intact. Dans tous les cas, le rollback rÃ©tablit l'Ã©tat IPv6 tel qu'il Ã©tait avant l'application.

---

## DonnÃ©es

Les profils sont stockÃ©s dans `%APPDATA%\NetSwitchPro\` :

| Fichier | Contenu |
|---|---|
| `clients.json` | profils rÃ©seau |
| `groups.json` | groupes |
| `history.json` | historique des 20 derniers applies |
| `last_config.json` | sauvegarde servant au rollback (survit Ã  un redÃ©marrage) |
| `debug.log` | journal (500 derniÃ¨res lignes) |

> Les donnÃ©es d'une version prÃ©cÃ©dente sont migrÃ©es automatiquement au premier lancement.

---

## PrÃ©requis

- Windows 10 / 11
- Droits administrateur
- PowerShell 5.1 (inclus dans Windows)

---

## Structure du projet

```
NetSwitchPro.ps1     point d'entrÃ©e : constantes, XAML, cÃ¢blage des Ã©vÃ©nements
lib/
  Logger.ps1         journalisation
  Helpers.ps1        validation IP/masque, conversions, boÃ®te de saisie
  Persistence.ps1    lecture/Ã©criture JSON, import/export
  Network.ps1        lecture des cartes, application des profils, rollback
  Tray.ps1           icÃ´ne de notification et son menu
  Updater.ps1        vÃ©rification et installation des mises Ã  jour
  UI.ps1             rendu de la liste, formulaire, groupes
build/Build.ps1      fusion des modules + compilation + archive + empreinte
```

## Compilation depuis les sources

```powershell
Install-Module -Name PS2EXE -Scope CurrentUser
.\build\Build.ps1
```

Le script lit la version dans la source, fusionne les modules en un fichier unique (PS2EXE n'embarque pas les fichiers chargÃ©s par dot-sourcing), vÃ©rifie la syntaxe, compile, puis produit dans `dist\` l'exÃ©cutable, l'archive `.zip` et son empreinte `.zip.sha256`.

Pour lancer sans compiler :

```powershell
powershell -ExecutionPolicy Bypass -File .\NetSwitchPro.ps1
```

> Le dossier `lib\` doit accompagner `NetSwitchPro.ps1`. L'exÃ©cutable compilÃ©, lui, est autonome.

---

## Licence

[MIT](LICENSE) â€” Â© 2026 Nothinx-44

## Auteur

**Nothinx-44** â€” [github.com/Nothinx-44/NetSwitch-Pro](https://github.com/Nothinx-44/NetSwitch-Pro)
