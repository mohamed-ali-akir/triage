# Triage Mobile — application Android du technicien

Application Android (Kotlin, Jetpack Compose, Retrofit) qui utilise l'API REST décrite dans
[`docs/API.md`](../docs/API.md). Elle permet à un technicien de :

- se connecter (avec le code de double authentification si son compte l'exige) ;
- voir les tickets qui lui sont assignés, du plus urgent au moins urgent ;
- ouvrir un ticket et lire le fil de discussion, notes internes comprises ;
- changer le statut du ticket ;
- répondre au demandeur ou écrire une note interne.

| Connexion | Mes tickets | Détail du ticket | Ticket résolu |
|---|---|---|---|
| ![Connexion](../docs/captures/mobile-connexion.png) | ![Mes tickets](../docs/captures/mobile-mes-tickets.png) | ![Détail du ticket](../docs/captures/mobile-detail-du-ticket.png) | ![Ticket résolu](../docs/captures/mobile-ticket-resolu.png) |

Ces captures viennent du test automatique sur émulateur (voir plus bas), pas d'un montage.

## Organisation

| Module | Contenu | Dépend d'Android ? |
|---|---|---|
| `core` | Le client de l'API : interface Retrofit, objets JSON, `AuthRepository`, `TicketRepository`, traduction des erreurs | Non : Kotlin pur, testé sur la JVM |
| `app` | L'application : écrans Compose, ViewModels, navigation, stockage du jeton | Oui |

Ce découpage a une raison pratique : tout ce qui parle au serveur est dans `core` et se teste en
quelques secondes, sans émulateur.

```
app/src/main/java/fr/triage/mobile/
├── MainActivity.kt, TriageApplication.kt, AppContainer.kt
├── data/KeystoreTokenStore.kt     le jeton, chiffré par le Keystore Android
└── ui/
    ├── Navigation.kt          les trois écrans et leurs enchaînements
    ├── login/                 écran de connexion
    ├── tickets/               liste des tickets assignés
    └── ticket/                détail, statut, discussion, réponse

app/src/main/res/values/strings.xml   les textes des écrans (les messages d'erreur de l'API sont dans
                                      core/…/ApiResult.kt : core est un module JVM, sans ressources Android)
```

Chaque écran suit le même schéma : un `ViewModel` expose un état immuable (`StateFlow`), l'écran
Compose l'affiche et renvoie les actions de l'utilisateur au `ViewModel`.

## Ouvrir et lancer l'application

1. Installer [Android Studio](https://developer.android.com/studio).
2. Ouvrir le dossier `mobile/` (et non la racine du dépôt).
3. Laisser Android Studio synchroniser le projet Gradle.
4. Lancer le serveur Laravel : `php artisan migrate:fresh --seed && php artisan serve`.
5. Lancer l'application sur un émulateur.
6. Se connecter avec un compte technicien de démonstration : `tech1@triage.test` / `password`.

L'émulateur joint l'ordinateur à l'adresse `10.0.2.2` : c'est l'adresse par défaut de l'API
(`http://10.0.2.2:8000/api/v1/`).

### Sur un vrai téléphone

Le téléphone et l'ordinateur doivent être sur le même réseau.

```bash
php artisan serve --host=0.0.0.0            # écouter sur le réseau local
./gradlew :app:installDebug -Ptriage.apiBaseUrl=http://192.168.1.20:8000/api/v1/
```

Remplacez `192.168.1.20` par l'adresse de votre ordinateur. L'adresse doit finir par `/`.

Le HTTP non chiffré n'est accepté que dans la version de débogage
(`app/src/debug/res/xml/network_security_config.xml`). La version publiée le refuse
(`app/src/main/res/xml/network_security_config.xml`).

### Version publiée : HTTPS et épinglage obligatoires

La version publiée (`assembleRelease`, `bundleRelease`) refuse de se compiler sans une adresse
en `https://` et sans empreinte du certificat du serveur : l'adresse par défaut, en HTTP, ne
sert qu'à l'émulateur. Avec l'épinglage, l'application n'accepte que le certificat du serveur
Triage, même si le téléphone en approuve d'autres (réseau wifi piégé, proxy d'interception).

```bash
./gradlew :app:assembleRelease \
  -Ptriage.apiBaseUrl=https://support.exemple.test/api/v1/ \
  -Ptriage.certificatePins=sha256/AAAA...=,sha256/BBBB...=
```

L'empreinte d'un certificat se calcule à partir de sa clé publique :

```bash
openssl s_client -connect support.exemple.test:443 -servername support.exemple.test < /dev/null 2> /dev/null \
  | openssl x509 -pubkey -noout \
  | openssl pkey -pubin -outform der \
  | openssl dgst -sha256 -binary \
  | openssl base64
```

Donnez deux empreintes : celle du certificat actuel et celle d'une clé de secours (ou de
l'autorité intermédiaire). Si le certificat change sans que l'application connaisse la
nouvelle empreinte, elle ne peut plus se connecter.

La version publiée est aussi réduite par R8 (code inutilisé retiré, noms raccourcis). Les
bibliothèques apportent leurs propres règles ; `app/proguard-rules.pro` garde ce que Retrofit
et kotlinx.serialization lisent par réflexion (l'interface de l'API et les objets JSON).

## Tests

```bash
./gradlew :core:test :app:testDebugUnitTest
```

Les tests de `core` utilisent un faux serveur (MockWebServer) : requêtes envoyées, lecture des
réponses, traduction de chaque erreur (401, 403, 404, 422, 429, panne réseau).

Ceux de `app` vérifient les trois `ViewModel` sur la JVM, sans émulateur, avec une fausse API :
champs manquants, code de double authentification, double appui, pages suivantes de la liste,
changement de statut, envoi d'une note interne, session expirée. Ils vérifient aussi que les
erreurs du Keystore (clé invalidée, erreur matérielle, valeur abîmée) sont traitées comme « pas de
jeton », ce qui ramène à l'écran de connexion au lieu de faire planter l'application ; une autre
exception, signe d'un bug, n'est pas cachée. Lancez `testDebugUnitTest` et non `test` : la variante release refuse de se compiler sans adresse HTTPS (voir plus haut).

Un test supplémentaire fait un parcours complet contre un **vrai** serveur Triage, pour vérifier
que le Kotlin et le Laravel s'accordent. Il est ignoré tant que l'adresse n'est pas donnée :

```bash
php artisan migrate:fresh --seed && php artisan serve
TRIAGE_API_URL=http://127.0.0.1:8000/api/v1/ ./gradlew :core:test
```

La CI le lance à chaque poussée, dans le job de l'émulateur, contre le serveur de démonstration,
et échoue si le rapport le montre ignoré.

### Test sur émulateur

`app/src/androidTest` contient un test qui pilote la vraie application : le technicien se
connecte, ouvre un ticket et le marque comme résolu, contre un vrai serveur Triage.

```bash
php artisan migrate:fresh --seed && php artisan serve    # dans un premier terminal
./gradlew :app:connectedDebugAndroidTest                  # émulateur démarré
```

La CI exécute ce test à chaque pull request, sur un émulateur Android 14 : elle démarre un
serveur Triage avec les données de démonstration, puis lance l'application.

Le test enregistre une capture d'écran à chaque étape. La CI les publie dans l'artefact
`captures-application-mobile`, téléchargeable depuis la page de l'exécution sur GitHub. Si le
test attend un texte en vain, le message d'échec liste aussi les textes affichés à ce moment.

### Version publiée sur émulateur

R8 retire et renomme du code : une règle manquante ne se voit qu'à l'exécution. La CI compile
donc la version publiée, l'installe sur un second émulateur, la démarre et appuie sur « Se
connecter » (`scripts/smoke-test-release.sh`). L'adresse `https://triage.invalid/` ne répond
jamais : l'application doit afficher « Impossible de joindre le serveur » sans planter, ce qui
prouve que Retrofit et kotlinx.serialization ont construit la requête.

## Choix techniques

- **Le serveur décide de ce qui est permis.** Le détail d'un ticket contient `allowed_statuses` ;
  l'application affiche un bouton par entrée. La machine à états n'est pas recopiée en Kotlin.
- **Seul le jeton est stocké**, jamais le mot de passe : il est chiffré par une clé du Keystore
  Android (`KeystoreTokenStore`), puis rangé dans le stockage privé de l'application. La sauvegarde automatique Android est désactivée pour cette application, comme le transfert vers un nouveau téléphone (`data_extraction_rules.xml`).
- **Les erreurs ne font jamais planter l'application.** Chaque appel renvoie un `ApiResult` :
  une valeur, ou une erreur avec un message à afficher. Un jeton refusé ramène à l'écran de connexion.
- **Pas de bibliothèque d'injection de dépendances.** `AppContainer` crée les trois objets
  partagés ; c'est suffisant et lisible.

## Versions

Les versions sont dans `gradle/libs.versions.toml`. Elles ont été mises à niveau ensemble fin
2026 (Gradle 9.9, plugin Android 9.5, Kotlin 2.5, Compose BOM 2026.12, `compileSdk` 37.1) : les
nouvelles versions de Compose, des coroutines et d'OkHttp ne s'installent pas une à une (voir
D104). Dependabot propose les nouvelles versions chaque mois (`.github/dependabot.yml`).

## Limites connues

- Pas de mode hors connexion : sans réseau, l'application affiche une erreur.
- La liste lit les tickets par pages de 20 : le bouton en bas de liste charge les suivants.
- Le parcours complet sur émulateur utilise la version de débogage, qui accepte le HTTP du
  serveur de test. La version publiée (réduite par R8) est seulement démarrée par la CI, jusqu'à
  sa première requête : la lecture des réponses du serveur n'y est pas essayée.
- Le jeton est chiffré par une clé du Keystore Android, mais il reste utilisable par quiconque
  déverrouille le téléphone : il expire au bout de 7 jours et un changement de mot de passe le révoque.
- Pas de notifications push.
- L'application n'a été vue que sur l'émulateur de la CI, un petit écran de 320 dp de large,
  où le titre « Mes tickets » passe sur deux lignes. Elle n'a pas été essayée sur un vrai
  téléphone.
