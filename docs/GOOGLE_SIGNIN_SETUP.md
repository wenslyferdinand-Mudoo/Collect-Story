# Google Sign-In — Setup & Troubleshooting

> Si vous voyez "Google Sign-In configuration error" ou "An unexpected error
> occurred" après avoir choisi un compte Google, **99 % du temps c'est un SHA-1
> manquant dans Firebase Console**, pas un bug code.

---

## 1. Récupérer les empreintes SHA-1 / SHA-256 du keystore debug

Depuis la racine du projet :

```powershell
cd android
.\gradlew signingReport
```

Cherchez la section :

```
Variant: debug
Config: debug
Store: C:\Users\<vous>\.android\debug.keystore
SHA1:  XX:XX:XX:...
SHA-256: YY:YY:YY:...
```

Notez les deux empreintes.

> Pour le release keystore, exécutez `signingReport` après avoir configuré
> `android/key.properties`. Les SHA de **release ET debug** doivent être
> ajoutées dans Firebase Console.

---

## 2. Enregistrer les empreintes dans Firebase Console

1. <https://console.firebase.google.com/> → projet `collect-story`.
2. ⚙️ **Project settings** → onglet **General**.
3. Section **Your apps** → app Android `com.wensly.collectstory`
   (ou le bon `applicationId` si différent).
4. **Add fingerprint** → coller SHA-1 → valider.
5. **Add fingerprint** → coller SHA-256 → valider.
6. Bouton **`google-services.json`** → télécharger.
7. Remplacer `android/app/google-services.json` par le nouveau fichier.

---

## 3. Activer Google comme fournisseur d'authentification

1. Firebase Console → **Authentication** → **Sign-in method**.
2. Activer **Google** si ce n'est pas déjà fait.
3. Project support email : votre adresse.
4. Sauvegarder.

---

## 4. Rebuild propre

```powershell
flutter clean
flutter pub get
flutter run
```

Le picker Google doit afficher la liste des comptes, et après sélection vous
arrivez directement sur l'écran d'accueil.

---

## 5. Si ça échoue encore

Lancez l'app avec `flutter run -v` et cherchez dans les logs :

| Pattern | Cause probable | Correction |
|---|---|---|
| `[Auth] Google idToken is NULL` | SHA-1 manquant | Étape 2 |
| `ApiException: 10` ou `DEVELOPER_ERROR` | Idem | Étape 2 |
| `network_error` / `7` | Pas d'internet, ou Google Play Services obsolète | Vérifier connexion + GMS |
| `12500` | Compte Google n'a pas de profil ou Play Services KO | Re-login compte Google sur l'émulateur |
| `12501` / `sign_in_canceled` | L'utilisateur a fermé le picker | Aucun, comportement normal |
| `signInWithCredential FirebaseAuthException: account-exists-with-different-credential` | Compte déjà créé via email | Lier les providers ou demander à l'user |

---

## 6. Vérifier le code (référence)

Le code Flutter est déjà résilient :
- `auth_repository_impl.dart::signInWithGoogle()` : log chaque étape, mappe
  `PlatformException` → `ApiException: 10` → message clair.
- `auth_provider.dart::signInWithGoogle()` : expose un message incluant
  `runtimeType` + indication SHA-1.

Aucune modification de code ne fixera un SHA-1 manquant côté Firebase.
