# Application iOS : architecture et plan

> Statut : **validé** le 3 décembre 2026. Le plan d'exécution et son avancement sont dans
> `ios/SPEC.md`.

## 1. Ce qu'on construit

**Version 1 : la même application que sur Android, pour le technicien.** Connexion (avec le code
de double authentification), tickets assignés, détail et fil de discussion, changement de
statut, réponse et note interne, déconnexion. Elle utilise l'API `/api/v1` telle qu'elle existe
(`docs/API.md`) : **aucun changement côté serveur**.

**Ensuite, en option**, avec des changements côté serveur : photos jointes depuis l'iPhone, mode
salarié (déclarer un incident, centre d'aide, avis), notifications push.

## 2. Les contraintes qui décident de l'architecture

1. **Une application iOS ne se compile et ne se lance que sur macOS, avec Xcode.** Ni ce
   conteneur Linux ni un PC Windows ne peuvent lancer l'application. La vérification passe donc
   par la CI GitHub sur macOS, gratuite parce que le dépôt est public.
2. **Du Swift pur se compile et se teste sous Linux.** Tout ce qui ne dépend pas d'Apple
   (domaine, cas d'utilisation, client de l'API, logique des écrans) peut être testé sous Linux,
   vite et sans Mac. Seuls SwiftUI, le trousseau (Keychain) et l'appel réseau réel ont besoin de
   macOS.
3. **Le serveur reste l'autorité.** L'application ne recode pas la machine à états : elle
   affiche les statuts que le serveur lui propose (`allowed_statuses`) et laisse la Policy décider.
4. **Installer sur un vrai iPhone** demande un Mac et un identifiant Apple ; TestFlight demande
   l'abonnement développeur payant. Pour l'oral, le simulateur suffit : la CI produit les
   captures d'écran et une vidéo.

L'architecture hexagonale répond aux points 1 et 2 : **le cœur ne connaît ni SwiftUI, ni le
réseau, ni le trousseau**. Il se teste sous Linux à chaque commit ; ce qui touche Apple est mince
et vérifié sur macOS.

## 3. Architecture hexagonale

```mermaid
flowchart LR
    subgraph Entrants["Adaptateurs entrants"]
        UI["Écrans SwiftUI"]
        VM["Présentation : ViewModels"]
        E2E["Tests XCUITest"]
    end
    subgraph Coeur["Cœur de l'hexagone"]
        APP["Application : cas d'utilisation et ports"]
        DOM["Domaine : Ticket, Statut, Message, erreurs"]
    end
    subgraph Sortants["Adaptateurs sortants"]
        HTTP["TriageHTTP : client de l'API v1"]
        KC["Keychain : jeton"]
        URL["URLSession"]
    end
    UI --> VM --> APP --> DOM
    E2E --> UI
    HTTP -. "implémente un port" .-> APP
    KC -. "implémente un port" .-> APP
    HTTP --> URL
```

| Couche | Contenu | Dépend de | Se teste |
|---|---|---|---|
| **Domaine** | `Ticket`, `TicketStatus`, `Priority`, `Message`, `Technician`, erreurs métier (`SessionExpired`, `Forbidden`, `ValidationFailed`…) | Rien | Linux |
| **Application** | Cas d'utilisation (`LogIn`, `LogOut`, `RestoreSession`, `ListMyTickets`, `ShowTicket`, `ChangeStatus`, `PostMessage`) et **ports sortants** : `AuthGateway`, `TicketGateway`, `CredentialStore` | Domaine | Linux, avec des faux ports |
| **TriageHTTP** (sortant) | Implémente `AuthGateway` et `TicketGateway` : routes, JSON, traduction des codes HTTP en erreurs du domaine. Parle à un petit port interne `HTTPClient` | Application | Linux, avec un faux `HTTPClient` et les vraies réponses de l'API |
| **Présentation** (entrant) | ViewModels : un état immuable par écran, des actions. Ne connaît pas SwiftUI | Application | Linux |
| **App iOS** (entrant et sortant) | Vues SwiftUI, `KeychainCredentialStore`, `URLSessionHTTPClient`, composition (`AppContainer`) | Tout le reste | macOS |

**La règle de dépendance est imposée par le compilateur.** Chaque couche est une cible du
package Swift ; une cible ne voit que celles qu'elle déclare. Si le domaine importait le réseau,
le projet ne compilerait plus. À l'oral : « l'architecture n'est pas une convention, c'est le
build qui la garantit ».

### Arborescence

```
ios/
├── project.yml                  # XcodeGen : le projet Xcode est généré, jamais commité
├── TriageApp/                   # cible iOS
│   ├── App/                     # point d'entrée, AppContainer (composition)
│   ├── Views/                   # Login, Tickets, Ticket
│   ├── Adapters/                # KeychainCredentialStore, URLSessionHTTPClient
│   └── Resources/               # Localizable.xcstrings, PrivacyInfo.xcprivacy
├── TriageAppTests/              # tests des adaptateurs Apple (macOS)
├── TriageAppUITests/            # parcours de bout en bout sur simulateur
└── TriageKit/                   # package Swift, testable sous Linux
    ├── Package.swift
    ├── Sources/TriageDomain, TriageApplication, TriageHTTP, TriagePresentation
    └── Tests/…
contracts/api-v1/*.json          # réponses réelles de l'API, produites par les tests Laravel
```

## 4. Stack

| Besoin | Choix | Pourquoi |
|---|---|---|
| Langage | **Swift 6**, concurrence stricte | Les erreurs de concurrence deviennent des erreurs de compilation |
| Interface | **SwiftUI** | Standard actuel d'Apple ; aperçus sans lancer l'application |
| État des écrans | **Observation** (`@Observable`) | Fourni par Swift, sans bibliothèque |
| Version minimale | **iOS 17** | Nécessaire pour `@Observable` ; couvre la quasi-totalité des iPhone en service |
| Réseau | **URLSession** + `Codable`, `async`/`await` | Suffisant pour 6 routes ; aucune dépendance |
| Jeton | **Keychain**, `WhenUnlockedThisDeviceOnly` | Chiffré par l'appareil, jamais sauvegardé ailleurs |
| Tests | **Swift Testing** (cœur), **XCUITest** (parcours) | Fournis avec la chaîne Swift et Xcode |
| Style | **swift-format** | Fourni avec la chaîne Swift : rien à installer |
| Projet Xcode | **XcodeGen** (bien plus de 1 000 étoiles) | Un fichier `project.yml` lisible au lieu d'un `.xcodeproj` illisible ; indispensable sans Mac |
| CI | GitHub Actions : **Linux** (image Docker officielle `swift`) et **macOS** (Xcode, simulateur) | Le cœur est testé en une minute sous Linux ; macOS seulement pour ce qui en a besoin |

**Aucune dépendance tierce dans l'application.** Les outils (XcodeGen, swift-format) ne servent
qu'à construire.

### Alternatives écartées

| Alternative | Pourquoi non |
|---|---|
| **Kotlin Multiplatform** (réutiliser `mobile/core`) | Retrofit et OkHttp n'existent que sur la JVM : il faudrait réécrire `core` avec Ktor et ajouter Gradle à la chaîne iOS. Pour 6 routes, dupliquer le client coûte peu, et les contrats partagés (section 5) évitent les divergences |
| **Flutter, React Native** | Une troisième technologie, alors que l'application Android native existe |
| **Alamofire** | `URLSession` avec `async`/`await` fait déjà tout ce qu'il faut |
| **The Composable Architecture** | Puissante mais lourde, et elle remplace l'hexagonale demandée par son propre modèle |
| **UIKit** | SwiftUI est le standard pour une nouvelle application |

## 5. Un contrat d'API partagé

Le risque d'avoir deux clients (Android et iOS) est qu'ils divergent du serveur sans que
personne ne le voie. Réponse : **les réponses réelles de l'API deviennent des fichiers du dépôt**.

1. Un test Pest appelle chaque route sur des données fixes (dates figées, identifiants connus)
   et compare la réponse au fichier `contracts/api-v1/<route>.json`.
2. Si l'API change, ce test échoue : on régénère les fichiers (`UPDATE_CONTRACTS=1`) dans la
   même pull request.
3. Les tests Swift de `TriageHTTP` décodent ces mêmes fichiers. Un champ renommé côté Laravel
   fait donc échouer les tests iOS dans la même pull request.
4. En bonus, les tests Kotlin de `mobile/core` peuvent lire les mêmes fichiers : Android est
   protégé de la même façon.

## 6. Sécurité

| Risque | Réponse |
|---|---|
| Vol du jeton | Keychain, accessible seulement appareil déverrouillé et non migrable ; jamais dans `UserDefaults` ni dans un journal |
| Trafic intercepté | HTTPS imposé (App Transport Security) ; exception `NSAllowsLocalNetworking` en configuration Debug seulement, pour le serveur local |
| Proxy d'interception | Pas d'épinglage de certificat dans la version 1 (décision D99 : pas encore de serveur réel dont épingler la clé) ; il est exigé par la version publiée sur Android |
| Téléphone prêté ou posé | Verrouillage Face ID facultatif au retour dans l'application ; contenu masqué dans le sélecteur d'applications |
| Session expirée ou révoquée | 401 : jeton effacé, retour à l'écran de connexion |
| Compte à sécuriser | 403 « mot de passe provisoire » ou « double authentification obligatoire » : message clair, renvoi vers le site |
| Trop de requêtes | 429 : message et attente, pas de nouvel essai en boucle |
| Données personnelles dans les journaux | `OSLog` avec `privacy: .private` ; aucune réponse d'API journalisée |
| Exigence Apple | Fichier `PrivacyInfo.xcprivacy` : ce que l'application collecte (rien) et les API sensibles utilisées |

## 7. Jalons et décisions

Les jalons, leurs critères de « terminé » et leur avancement sont dans `ios/SPEC.md`.

Décisions de cadrage, prises avec l'utilisateur le 3 décembre 2026 :

| Question | Décision |
|---|---|
| Périmètre de la V1 | Technicien seul, sans changement de l'API |
| Mac | Aucun : l'application est compilée et testée par la CI macOS |
| Compte développeur Apple | Aucun : pas de TestFlight, pas de notifications push, pas d'iPhone réel |
| Version minimale | iOS 17 |
| Photos jointes, mode salarié, notifications push | Exclus de la V1 |
