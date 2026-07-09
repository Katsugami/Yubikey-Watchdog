```markdown
# 🔐 **YubikeyWatchdog - Service de surveillance YubiKey**
*Un service Windows pour surveiller en continu la présence d'une YubiKey et déclencher des actions automatiques*

---

## 📌 **À propos**

Le **YubikeyWatchdog** est un **service Windows de sécurité** conçu pour :
✅ **Surveiller en permanence** le processus **YubiKey Removal Behavior**
✅ **Déclencher une déconnexion forcée** si ce processus est tué ou arrêté
✅ **Forcer les utilisateurs à se reconnecter** avec leur YubiKey
✅ **Empêcher la désactivation** par les utilisateurs standards (nécessite des droits admin)
✅ **Éviter les faux positifs** grâce à la vérification du **PID (Process ID)**

---

## 🎯 **Fonctionnement détaillé**

### 1. **YubiKey Removal Behavior**
- Application native Windows qui surveille la présence de la YubiKey
- Démarre automatiquement à chaque session utilisateur
- Déclenche un verrouillage ou une déconnexion si la clé est retirée

### 2. **YubikeyWatchdog (notre service)**
- Vérifie **toutes les 1 seconde** que YubiKey Removal Behavior fonctionne
- **Stocke le PID du processus** au démarrage
- **Compare le PID actuel** avec celui enregistré :
  - Si le PID a changé → **Redémarrage normal** (pas d'action)
  - Si le processus est absent → **Déconnexion forcée immédiate**
- **Seuls les administrateurs** peuvent :
  - Arrêter le service
  - Désactiver le démarrage automatique
  - Modifier la configuration

---

## 🔒 **Cas d'usage**

- **Sécurité renforcée** : Empêcher les utilisateurs de contourner la protection YubiKey
- **Environnements critiques** : Postes administratifs, salles serveurs
- **Contrôle strict** : Obliger les utilisateurs à garder leur YubiKey branchée

---

## ⚠️ **Dépendances**

- **YubiKey Removal Behavior** (fournis dans le dossier `scripts/`)
  - Application native Windows qui surveille la YubiKey
  - Doit être lancé au démarrage de chaque session
- **Une YubiKey branchée** :
  - Tous les modèles compatibles (YubiKey 5, Security Key, etc.)
  - Doit rester connectée pour éviter les déconnexions

---

## 📋 **Table des matières**

1. [Prérequis](#-prérequis)
2. [Installation](#-installation)
3. [Gestion du service](#-gestion-du-service)
4. [Lecture des logs](#-lecture-des-logs)
5. [Dépannage](#-dépannage)
6. [Désinstallation](#-désinstallation)

---

## ⚙️ **Prérequis**

- **Windows** (testé sur Windows 10/11 et Server 2019/2022)
- **YubiKey** (toute modèle compatible)
- **PowerShell 5.1+** (inclus par défaut)
- **NSSM** (fournis dans le dossier d'installation)
- **Droits administrateur** pour l'installation

---

## 🚀 **Installation**

### Étape 1 — Extraction des fichiers

1. **Télécharger** l'archive du YubikeyWatchdog
2. **Extraire** le contenu dans `C:\Program Files\Yubico\Yubikey Watchdog`
3. **Vérifier** que les fichiers suivants sont présents :
   - `nssm.exe`
   - `script\watchdog.ps1`

### Étape 2 — Ouvrir PowerShell en administrateur

1. Faire un **clic droit** sur le menu Démarrer
2. Sélectionner **"Terminal Windows (Admin)"** ou **"Windows PowerShell (Admin)"**
3. Si un contrôle UAC apparaît, cliquer sur **"Oui"**

### Étape 3 — Se déplacer dans le dossier d'installation

```powershell
cd "C:\Program Files\Yubico\Yubikey Watchdog"
```

### Étape 4 — Exécuter les commandes d'installation

```powershell
# 1. Créer le service
.\nssm.exe install "YubikeyWatchdog" powershell

# 2. Configurer les paramètres
.\nssm.exe set "YubikeyWatchdog" AppParameters "-ExecutionPolicy Bypass -File `"C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1`""

# 3. Configurer le démarrage automatique
.\nssm.exe set "YubikeyWatchdog" Start SERVICE_AUTO_START

# 4. Redémarrage automatique en cas d'erreur
.\nssm.exe set "YubikeyWatchdog" AppExit Default Restart
```

### Étape 5 — Vérifier le chemin (si nécessaire)

Si le chemin contient des espaces :

```powershell
.\nssm edit YubikeyWatchdog
```

> **Dans la fenêtre nssm :**
> - Aller dans le champ **"Path"** ou **"Arguments"**
> - **Ajouter des guillemets autour du chemin** :
>   ```
>   "C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1"
>   ```
> - Cliquer sur **"Install service"** pour sauvegarder

### Étape 6 — Démarrer le service

```powershell
.\nssm.exe start "YubikeyWatchdog"
```

---

## 🛠️ **Gestion du service**

### Commandes principales

```powershell
# ▶️ Démarrer le service
.\nssm.exe start "YubikeyWatchdog"

# ⏹️ Arrêter le service
.\nssm.exe stop "YubikeyWatchdog"

# 🔄 Redémarrer le service
.\nssm.exe restart "YubikeyWatchdog"

# 📊 Vérifier le statut du service
.\nssm.exe status "YubikeyWatchdog"

# ⚙️ Éditer la configuration
.\nssm edit YubikeyWatchdog

# 🗑️ Supprimer le service (avec confirmation)
.\nssm.exe remove "YubikeyWatchdog" confirm
```

### Chemin de l'exécutable PowerShell

```
C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe
```

---

## 📖 **Lecture des logs**

### Lire les logs en temps réel

```powershell
Get-Content "C:\ProgramData\YubikeyWatchdog\watchdog.log" -Wait -Tail 50
```

### Emplacement des logs

```
C:\ProgramData\YubikeyWatchdog\watchdog.log
```

---

## 🔍 **Dépannage**

### Erreurs courantes et solutions

| Erreur | Cause probable | Solution |
|--------|---------------|----------|
| **Service ne démarre pas** | Chemin incorrect ou guillemets manquants | Vérifier le chemin dans `nssm edit` et ajouter `" "` |
| **Fichier introuvable** | Le script n'est pas dans `script\` | Vérifier la structure des dossiers |
| **Erreur PowerShell** | Stratégie d'exécution bloquante | Vérifier `-ExecutionPolicy Bypass` |
| **Service s'arrête immédiatement** | Erreur dans le script | Consulter les logs |
| **Permission refusée** | PowerShell non en admin | Relancer PowerShell en admin |

### Vérifier le statut du service

```powershell
.\nssm.exe status "YubikeyWatchdog"
```

---

## 🗑️ **Désinstallation**

1. Arrêter le service :
   ```powershell
   .\nssm.exe stop "YubikeyWatchdog"
   ```

2. Supprimer le service :
   ```powershell
   .\nssm.exe remove "YubikeyWatchdog" confirm
   ```

3. Supprimer le dossier d'installation :
   ```powershell
   Remove-Item -Recurse -Force "C:\Program Files\Yubico\Yubikey Watchdog"
   ```

4. Supprimer les logs :
   ```powershell
   Remove-Item -Recurse -Force "C:\ProgramData\YubikeyWatchdog"
   ```

---

## 📌 **Notes importantes**

> **⚠️** Toujours lancer PowerShell en tant qu'administrateur

> **💡** Le service démarre **automatiquement** avec Windows

> **🔄** Le service redémarre automatiquement en cas d'erreur

> **🔍** Le service vérifie le **PID** pour éviter les faux positifs

---
*Document généré pour Notepad++ — Version 2.0 — Juillet 2026*
```

Ce README est :
- **Complet** avec toutes les sections nécessaires
- **Clair** avec des explications détaillées
- **Pratique** avec des commandes prêtes à l'emploi
- **Optimisé** pour Notepad++ (formatage markdown simple)
- **À jour** avec la vérification du PID