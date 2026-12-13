# Apprendre avec l'application iOS

Pour chaque jalon : les choix importants et ce qu'on a écarté, un exercice à coder toi-même
avec le test qui le valide, et deux questions qu'on pourrait te poser à l'oral.

Sans Mac, tu peux quand même compiler et tester le cœur (`ios/TriageKit`) : la chaîne Swift
existe pour Windows et pour Linux (swift.org). Dans `ios/TriageKit`, lance `swift test`. Les
écrans et le parcours sur simulateur, eux, ne tournent que sur la CI macOS.

## J1 — Socle et outillage

### Choix

- **Un package Swift pour le cœur, séparé de l'application.** Chaque couche est une cible du
  package. Un import à rebours ne compile pas, et le script `ios/scripts/check-architecture.swift`
  refuse un import transitif non déclaré, que le compilateur laissait passer (vérifié : l'option
  `--explicit-target-dependency-import-check` ne l'attrape pas avec Swift 6.4). Écarté : un seul
  module avec des dossiers, où rien n'empêche le domaine d'importer le réseau.
- **XcodeGen plutôt qu'un `.xcodeproj` commité.** Le projet Xcode est un gros fichier illisible,
  qui change à chaque clic dans Xcode. `project.yml` fait 80 lignes, se relit dans une pull
  request, et la CI régénère le projet. Écarté : Tuist, plus puissant mais plus lourd pour une
  seule application.
- **Deux jobs de CI.** Le cœur est testé sous Linux, dans l'image officielle `swift` : rapide et
  sans Mac. Seul ce qui demande Xcode (application, simulateur) tourne sur macOS.

### Exercice

Dans `ios/TriageKit/Tests/TriageDomainTests/ToolchainTests.swift`, ajoute un test qui vérifie
qu'une date de l'API sans fuseau (`2026-11-23T12:19:50`) est **refusée** par
`Date(_:strategy: .iso8601)`. Le test passe quand l'appel lève une erreur :
`#expect(throws: (any Error).self) { try Date("2026-11-23T12:19:50", strategy: .iso8601) }`.
Pourquoi c'est important : une date sans fuseau serait interprétée différemment selon le pays
du téléphone.

### Questions d'oral

1. Comment prouvez-vous que votre domaine ne dépend pas du réseau ou de l'interface ?
2. Vous n'avez pas de Mac : comment savez-vous que votre application iOS compile et fonctionne ?

## J2 — Domaine et cas d'utilisation

### Choix

- **Le serveur décide, l'application affiche.** `TicketStatus` n'est pas une énumération des
  statuts : c'est un code et un libellé, tels que le serveur les envoie. L'application ne sait
  pas quelle transition est permise ; elle propose ce que le serveur liste dans
  `allowedStatuses`. Écarté : recopier la machine à états de Laravel en Swift, avec le risque que
  les deux divergent.
- **Un seul endroit oublie la session morte.** `SessionKeeper` donne le jeton aux cas
  d'utilisation et efface la session dès qu'elle a expiré ou que le serveur répond 401. Aucun
  écran ne peut l'oublier. Écarté : traiter le 401 dans chaque écran.
- **Le jeton ne s'affiche jamais.** `AccessToken` et `Credentials` redéfinissent leur
  description : un `print` ou un journal montre « ••• ». Le test `tokenIsRedacted` le vérifie.
- **La déconnexion oublie d'abord, prévient ensuite.** `LogOut` efface la session de l'appareil
  avant d'appeler le serveur : même sans réseau, le téléphone ne garde rien.

### Exercice

Ajoute à `MessageRules` une règle : un message ne peut pas contenir uniquement des chiffres
(par exemple « 1234 »). Écris d'abord le test dans
`ios/TriageKit/Tests/TriageDomainTests/DomainTests.swift` :
`#expect(throws: TriageError.self) { try MessageRules.normalized("1234") }`, puis la règle
(un nouveau cas `ValidationIssue.messageOnlyDigits`). Demande-toi ensuite pourquoi il faudrait
aussi l'ajouter côté Laravel.

### Questions d'oral

1. Pourquoi l'application ne connaît-elle pas la machine à états des tickets ?
2. Que se passe-t-il si le jeton expire pendant que le technicien consulte un ticket ?

## J3 — Contrat d'API côté Laravel

### Choix

- **Les vraies réponses deviennent des fichiers.** `ApiContractTest` appelle chaque route sur des
  données fixes et compare la réponse à `contracts/api-v1/<nom>.json`. Les tests Swift décodent
  les mêmes fichiers : un champ renommé côté Laravel casse les deux côtés dans la même pull
  request. Écarté : des exemples JSON recopiés à la main, qui finissent par mentir.
- **Seulement sur SQLite.** Sur MySQL, un identifiant consommé dans une transaction annulée ne
  revient pas : les identifiants changeraient d'un lancement à l'autre. Le test est donc ignoré
  sur MySQL, et dit pourquoi.
- **Le contrat a trouvé des défauts.** Un 401 répondait « Unauthenticated. » en anglais et un 404
  nommait une classe interne. Les réponses de `/api/*` sont maintenant en français, sans détail
  interne (D96).

### Exercice

Renomme `is_late` en `late` dans `app/Http/Resources/TicketResource.php`, puis lance
`php artisan test --filter=ApiContract` : quels tests échouent, et pourquoi ceux-là ? Annule le
changement (`git checkout app/Http/Resources/TicketResource.php`) et vérifie que les 18 tests
repassent.

### Questions d'oral

1. Comment savez-vous que l'application iOS et l'API ne divergent pas ?
2. Pourquoi ne pas lancer ce test sur MySQL, alors que la production utilise MySQL ?

## J4 — Adaptateurs sortants : API et trousseau

### Choix

- **Un port de plus, tout petit.** `TriageAPIClient` ne connaît pas `URLSession` : il passe par
  `HTTPClient`, une seule méthode `send`. Sous Linux, un faux client répond avec les fichiers du
  contrat ; dans l'application, `URLSessionHTTPClient` envoie la vraie requête. Écarté :
  simuler le réseau avec `URLProtocol` partout, qui n'existe pas pareil sous Linux.
- **Chaque code HTTP a un sens.** 401 donne `sessionExpired` (le jeton est effacé), 403 garde le
  message du serveur, 422 garde les erreurs par champ (dont `code` pour la double
  authentification), 429 lit `Retry-After`, 5xx donne `server`, l'absence de réponse donne
  `offline`. Une annulation reste une annulation : ce n'est pas une panne.
- **Le trousseau, attaché à l'appareil.** `WhenUnlockedThisDeviceOnly` : lisible téléphone
  déverrouillé, jamais copié dans une sauvegarde. Écarté : `UserDefaults`, lisible en clair dans
  une sauvegarde.

### Exercice

Ajoute la route `GET /me` au client : une méthode `profile(token:) async throws -> Technician`.
Écris d'abord le test dans `ios/TriageKit/Tests/TriageHTTPTests/APIClientTests.swift` avec
`client(answering: "me")`, en vérifiant l'adresse appelée et le technicien décodé.

### Questions d'oral

1. Comment testez-vous le client de l'API sans serveur ?
2. Pourquoi la session éphémère, et pourquoi pas de cookie ?

## J5 — Présentation : les ViewModels

### Choix

- **Un ViewModel par écran, `@MainActor @Observable`.** L'état (`phase`, `tickets`, `draft`…) ne
  change que sur le fil principal : la vue SwiftUI le lit sans verrou, et le compilateur refuse
  toute écriture depuis un autre fil. Les cas d'utilisation, eux, sont des structures `Sendable`
  appelées avec `await` : la requête part ailleurs, le résultat revient sur le fil principal.
  Écarté : `ObservableObject` et `@Published` (Combine), qui n'existe pas sous Linux et
  redessine la vue à chaque changement, même d'une propriété qu'elle n'affiche pas.
- **Les erreurs sont des cas, pas des phrases.** `ScreenError` dit *ce qui* s'est passé
  (`offline`, `forbidden(message:)`…) ; la vue choisit la phrase dans le catalogue de chaînes
  (J6). Un message du serveur, déjà en français, passe tel quel. Écarté : écrire les phrases dans
  le package, impossibles à traduire et à vérifier hors de l'interface.
- **La session expirée n'est pas une erreur d'écran.** Chaque ViewModel reçoit une fermeture
  `onSessionExpired` ; elle prévient `SessionModel`, qui ramène à l'écran de connexion avec
  `didExpire`. Écarté : un cas `sessionExpired` que chaque écran devrait penser à traiter.
- **Une action à la fois.** `isSubmitting`, `isSending`, `isLoadingNextPage` passent à vrai
  *avant* le premier `await` : un deuxième appui pendant la requête est ignoré. Comme tout se
  passe sur le fil principal, aucun verrou n'est nécessaire.
- **Une réponse périmée est jetée.** Un compteur (`generation`) augmente à chaque chargement de
  la première page : si le filtre change pendant une requête, l'ancienne réponse ne remplace pas
  la nouvelle liste. Écarté : annuler la tâche, que le ViewModel ne possède pas (c'est la vue
  qui lance les tâches avec `.task`).
- **Le mot de passe ne reste pas en mémoire.** Après une connexion réussie, `password` et `code`
  sont vidés : le test `success` de `LoginViewModelTests` le vérifie.
- **Tester une requête en cours.** `CallGate` (dans `TriageTestSupport`) retient les appels d'un
  faux port : le test regarde l'écran pendant la requête (rafraîchissement, double envoi), puis
  ouvre la porte.

### Exercice

Ajoute à `TicketDetailViewModel` une propriété calculée `canSend` : vraie quand le technicien
peut répondre, que le brouillon n'est pas vide une fois les espaces retirés, et qu'aucun envoi
n'est en cours. Écris d'abord le test dans
`ios/TriageKit/Tests/TriagePresentationTests/TicketDetailViewModelTests.swift` :

```swift
@Test("The send button is enabled only with some text")
func canSend() async {
    let context = TicketContext()
    let model = await loadedModel(context, Samples.detail())

    model.draft = "   "
    #expect(!model.canSend)

    model.draft = "Je regarde."
    #expect(model.canSend)
}
```

Puis demande-toi pourquoi `send()` doit quand même appliquer `MessageRules` : le bouton n'est
qu'un confort, la règle est dans le cas d'utilisation.

### Questions d'oral

1. Pourquoi vos ViewModels sont-ils isolés sur le fil principal, et qu'est-ce qui empêche deux
   envois du même message ?
2. Comment testez-vous l'écran de connexion sans interface, sans réseau et sans iPhone ?

## J6 — Écrans SwiftUI et composition

### Choix

- **Un seul endroit relie tout.** `AppContainer` crée le client de l'API, le trousseau, les cas
  d'utilisation et les ViewModels. Les écrans ne savent pas quel adaptateur se cache derrière un
  port. Écarté : un conteneur d'injection de dépendances, inutile pour une dizaine d'objets.
- **Un écran par session.** `RootView` donne à la liste l'identité du jeton (`.id(token)`) :
  après une nouvelle connexion, rien de l'ancienne session ne reste à l'écran.
- **Les phrases dans un catalogue.** Les clés de `Localizable.xcstrings` sont les phrases
  françaises elles-mêmes ; `check-strings.py` empêche d'en oublier une. Écarté : des clés
  techniques (`login.submit`), moins lisibles dans le code et sans gain pour une seule langue.

### Exercice

Ajoute sous chaque ticket de la liste sa catégorie (`ticket.category?.name`). Lance
`python3 ios/scripts/check-strings.py` : faut-il toucher au catalogue ? Pourquoi ?

### Questions d'oral

1. Où sont créés les objets de l'application, et pourquoi à un seul endroit ?
2. Comment vérifiez-vous qu'aucune phrase de l'interface n'est écrite en dur ?

## J7 — Parcours de bout en bout sur simulateur

### Choix

- **Un vrai serveur, pas une maquette.** Le job `ios-e2e` démarre Laravel avec les données de
  démonstration sur le runner macOS. Le test touche l'application comme un technicien : il tape
  l'adresse, ouvre le ticket VPN, choisit « Résolu » et vérifie que « Clos » est proposé.
- **Les éléments trouvés par identifiant.** `accessibilityIdentifier("login.email")` ne change pas
  quand une phrase change. Écarté : chercher les boutons par leur texte, fragile.
- **Une capture par étape**, gardée même après un échec : la dernière montre où le parcours s'est
  arrêté.

### Exercice

Ajoute à `TechnicianJourneyTests` une étape : écrire « Je regarde. » dans le champ
`ticket.draft`, appuyer sur `ticket.send`, puis attendre que le message apparaisse dans le fil.

### Questions d'oral

1. Pourquoi un seul test de bout en bout, et tout le reste en tests unitaires ?
2. Comment l'application de test parle-t-elle en HTTP au serveur local, alors que HTTPS est imposé ?

## J8 — Sécurité et finition

### Choix

- **Le code de l'iPhone en secours de Face ID** (`.deviceOwnerAuthentication`) : un visage mal
  reconnu ne bloque jamais le technicien.
- **L'écran masqué hors du premier plan** : iOS photographie l'application pour le sélecteur ;
  la photo montre le logo, pas un ticket.
- **Vérifier la version Release, pas la promettre.** La CI compile la Release et refuse toute
  exception ATS, une adresse en HTTP, ou l'absence du manifeste de confidentialité.
- **Les journaux disent leur confidentialité.** `check-logs.py` interdit `print` et exige
  `privacy:` sur chaque valeur d'un journal OSLog.

### Exercice

Ajoute un délai au verrouillage : ne verrouiller que si l'application est restée plus de
30 secondes en arrière-plan. Écris d'abord le test dans `ios/TriageAppTests/SecurityTests.swift`
(passe une horloge à `AppLock`, comme `SessionKeeper` reçoit `now`).

### Questions d'oral

1. Où est rangé le jeton, et que se passe-t-il si l'iPhone est sauvegardé puis restauré sur un autre ?
2. Comment prouvez-vous que la version publiée n'accepte que HTTPS ?
