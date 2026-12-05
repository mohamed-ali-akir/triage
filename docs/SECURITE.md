# Sécurité

Ce document reprend l'audit de sécurité du 23 novembre 2026 : les 16 faiblesses trouvées, ce qui
a été corrigé, le fichier qui applique chaque correction et le test qui la vérifie. Il se
termine par ce qui reste une limite.

L'audit OWASP Top 10 (2025) du 5 décembre 2026, qui range ces protections par catégorie et
ajoute ses propres constats, est dans [OWASP.md](OWASP.md).

## Avant une mise en production

```bash
php artisan triage:check-deployment
```

La commande vérifie le mode débogage, HTTPS, le cookie de session, le compte de la base de
données, les comptes de démonstration restés avec leur mot de passe connu, la double
authentification du support et l'envoi réel des e-mails. Elle échoue tant qu'un point reste à
corriger.

Variables à renseigner dans `.env` :

| Variable | Valeur en production |
|---|---|
| `APP_ENV` | `production` |
| `APP_DEBUG` | `false` |
| `APP_URL` | une adresse en `https://` |
| `REQUIRE_2FA_FOR_STAFF` | `true` |
| `MAIL_MAILER` | un vrai service d'envoi (`smtp` par exemple), pas `log` |
| `TRUSTED_PROXIES` | l'adresse du proxy placé devant l'application, s'il y en a un |
| `DB_USERNAME`, `DB_PASSWORD` | un compte réservé à Triage, jamais `root` |

## Les 16 points de l'audit

### Gravité élevée

| N° | Faiblesse | Correction | Code | Test |
|---|---|---|---|---|
| 1 | Le masquage laissait passer des mots de passe (« mon mdp Azerty123 ne marche plus »), des IBAN, des numéros de carte, des identifiants, des adresses postales | Motifs élargis ; un mot de passe est en plus retiré du ticket avant d'être enregistré | `PiiMasker`, `CreateTicket`, `PostTicketMessage` | `PiiMaskerTest`, `HardeningTest` |
| 2 | Configuration par défaut dangereuse en production : débogage actif, comptes de démonstration créés hors production stricte | Commande de vérification ; les comptes de démonstration ne sont créés qu'en local et dans les tests | `CheckDeployment`, `DatabaseSeeder` | `DeploymentCheckTest` |

### Gravité moyenne

| N° | Faiblesse | Correction | Code | Test |
|---|---|---|---|---|
| 3 | Changer de mot de passe ne déconnectait personne | Les autres sessions sont fermées et les jetons mobiles révoqués, aussi quand le rôle change | `bootstrap/app.php`, `User::booted()` | `AccountProtectionTest` |
| 4 | « Mot de passe oublié » révélait quelles adresses ont un compte | Même réponse et même travail dans tous les cas (un hachage, e-mail envoyé par la file d'attente), 5 demandes par minute ; la connexion vérifie toujours un hachage | `PasswordResetLinkRequested`, `ResetPasswordNotification`, `CredentialChecker` | `AccountProtectionTest` |
| 5 | Aucune limite de débit une fois connecté | 20 tickets par heure, 10 messages par minute (sur le site comme dans l'API mobile), 120 appels d'API par minute, par compte | `AppServiceProvider`, `TicketThread`, `routes/api.php`, `config/security.php` | `HardeningTest` |
| 6 | Aucun en-tête de sécurité HTTP | `X-Frame-Options`, `Content-Security-Policy`, `nosniff`, HSTS en HTTPS ; cookie de session réservé à HTTPS en production | `AddSecurityHeaders`, `config/session.php` | `HardeningTest` |
| 7 | Injection de prompt partiellement bloquée | Plus aucun chevron dans un ticket ; variables du prompt remplacées en une passe ; le prompt interdit de recopier un secret d'un article | `TicketPromptFormatter`, `PromptRepository`, `reply-system.md` | `PromptInjectionTest`, `PromptRepositoryTest` |
| 8 | Double authentification facultative ; tentatives limitées par adresse IP seulement | Double authentification imposable au support ; 20 tentatives par quart d'heure et par compte, quelle que soit l'adresse IP ; proxy de confiance configurable | `EnsureAccountIsSecured`, `FortifyServiceProvider` | `AccountProtectionTest` |

### Gravité faible

| N° | Faiblesse | Correction | Code | Test |
|---|---|---|---|---|
| 9 | Un jeton mobile ouvrait tous les tickets | L'API n'ouvre que les tickets assignés au technicien | `TicketPolicy::accessFromMobile`, `routes/api.php` | `TicketApiTest` |
| 10 | `role` et `is_active` assignables en masse | Retirés des champs assignables ; l'administration les affecte explicitement | `User`, `Admin/UserController` | `AccountProtectionTest` |
| 11 | Jeton mobile en clair, valable 30 jours, jamais purgé | Chiffré par le Keystore Android, 7 jours, purge quotidienne des jetons expirés, épinglage de certificat exigé par la version publiée | `KeystoreTokenStore`, `ApiFactory`, `routes/console.php`, `mobile/app/build.gradle.kts` | `CertificatePinningTest`, test sur émulateur, étape « La version publiée refuse le HTTP » de la CI |
| 12 | La purge RGPD oubliait les tickets résolus jamais clos, et le nom d'une personne effacée restait dans les tickets des autres | Les tickets résolus sont purgés ; le nom et l'adresse sont retirés partout | `PurgeOldTickets`, `TicketAnonymizer` | `RetentionTest` |
| 13 | Le fil de discussion ne revérifiait pas le droit de lecture | Vérifié à chaque rafraîchissement | `TicketThread::render()` | `HardeningTest` |
| 14 | Pas de journal d'audit ; mot de passe choisi par l'administrateur sans changement forcé | Journal de sécurité ; un mot de passe provisoire doit être remplacé à la première connexion | `Audit`, `EnsureAccountIsSecured` | `HardeningTest`, `AccountProtectionTest` |
| 15 | Actions GitHub référencées par étiquette | Chaque action est épinglée sur un commit ; Dependabot propose les mises à jour | `.github/workflows/ci.yml` | La CI elle-même |
| 16 | Ollama en HTTP par défaut | HTTP refusé vers une autre machine, sauf `OLLAMA_ALLOW_INSECURE=true` | `OllamaProvider` | `DeploymentCheckTest` |

## Les fonctions ajoutées ensuite

Le centre d'aide, les pièces jointes, l'avis du demandeur, l'affectation et l'export CSV sont
arrivés après l'audit. Chacun a été écrit avec son risque propre en tête.

| Fonction | Risque | Protection | Test |
|---|---|---|---|
| Centre d'aide | Une procédure interne lue par un salarié | Article interne par défaut ; recherche et suggestions limitées aux articles publics ; même 404 pour un article caché | `HelpCenterTest` |
| Pièces jointes | Dépôt d'un script, d'une page HTML, d'une image SVG piégée | Types lus dans le contenu ; l'extension doit correspondre ; 5 Mo, 3 fichiers par envoi, 10 par ticket | `TicketAttachmentTest` |
| Pièces jointes | Lecture par quelqu'un qui n'a pas accès au ticket | Disque privé sans route publique ; téléchargement par un contrôleur qui applique la Policy ; pièce liée au ticket de l'adresse | `TicketAttachmentTest` |
| Pièces jointes | Fichier affiché ou exécuté par le navigateur | Toujours envoyé en téléchargement, avec `nosniff` ; nom de stockage aléatoire | `TicketAttachmentTest` |
| Export CSV | Formule exécutée dans le tableur de l'administrateur | Cellules commençant par `=`, `+`, `-`, `@` neutralisées ; export réservé à l'administrateur, limité et journalisé | `TicketExportTest` |
| Avis du demandeur | Mot de passe ou donnée personnelle dans le commentaire | Mot de passe retiré à l'enregistrement ; commentaire effacé par la purge | `TicketSatisfactionTest` |
| Affectation | Ticket donné à un compte qui ne devrait pas le traiter | Seulement à un technicien actif ; réservé au support ; auteur de la décision dans l'historique | `TicketAssignmentTest` |

Deux limites : les pièces jointes ne passent pas par un antivirus (elles ne sont jamais exécutées
par l'application, mais un technicien peut ouvrir un PDF piégé sur son poste), et elles ne sont
pas accessibles depuis l'application mobile.

## La relecture du 29 novembre 2026

Une seconde relecture du code, après l'audit, a trouvé des protections annoncées mais
incomplètes. Chacune a maintenant son test.

| Faiblesse | Correction | Code | Test |
|---|---|---|---|
| La limite de 10 messages par minute ne couvrait pas l'API mobile | Même limite sur `POST /api/v1/tickets/{id}/messages` | `routes/api.php`, `AppServiceProvider` | `HardeningTest` |
| Deux techniciens pouvaient prendre le même ticket au même instant ; un statut était validé sur une copie ancienne du ticket | La ligne du ticket est verrouillée, son état relu avant toute décision | `TicketWorkflow`, `TicketAttachmentController` | `TicketAssignmentTest` |
| La file des tickets ne revérifiait pas le droit d'accès | Vérifié à chaque rafraîchissement | `TicketQueue::render()` | `TicketQueueTest` |
| Le jeton mobile portait tous les droits | Un seul droit, vérifié par la porte de l'API | `AuthController`, `AppServiceProvider` | `AuthApiTest` |
| Confirmation, changement et réinitialisation du mot de passe sans limite d'essais | 5 essais par minute | `FortifyServiceProvider` | `AccountProtectionTest` |
| L'API répondait `Access-Control-Allow-Origin: *` | Aucun chemin ouvert aux autres sites | `config/cors.php` | `HardeningTest` |
| `db:seed --class=DemoSeeder` créait les comptes de démonstration en production | Le seeder vérifie lui-même l'environnement | `DemoSeeder` | `DeploymentCheckTest` |
| Recherches et champs de connexion de taille illimitée | 150 caractères pour une recherche, 255 pour l'e-mail et le mot de passe (site et API) | `TicketQueue`, `KbController`, `Api/LoginRequest`, `FortifyServiceProvider` | `TicketQueueTest`, `AuthApiTest`, `HardeningTest` |
| Les codes de secours de la double authentification s'affichaient sur le profil à toute session ouverte | Affichés seulement après avoir retapé le mot de passe (3 h) | `ProfileController`, `routes/web.php` | `TwoFactorAuthenticationTest` |
| Ouvrir une notification par un lien (GET) la marquait comme lue | La route est en POST | `routes/web.php`, `NotificationController` | `TicketNotificationTest` |
| Un article de la base de connaissances partait tel quel dans le prompt | Balises neutralisées, mots de passe retirés | `ReplySuggester` | `ReplySuggestionTest` |
| `MAIL_MAILER=log` en production : aucun e-mail ne part | `triage:check-deployment` le signale | `CheckDeployment` | `DeploymentCheckTest` |
| `robots.txt` autorisait l'indexation | Tout est interdit aux robots | `public/robots.txt` | — |

## L'audit OWASP du 5 décembre 2026

Détail dans [OWASP.md](OWASP.md) : 19 constats, dont un seul de gravité élevée, corrigé.

| Faiblesse | Correction | Code | Test |
|---|---|---|---|
| Les codes de double authentification se tentaient sans plafond dans la durée (environ 9 000 par jour entre le site et l'API), et les refus du site n'étaient pas journalisés | 10 codes refusés par compte, site et API ensemble, bloquent le second facteur 24 heures au plus ; un bon code remet le compteur à zéro ; refus et blocage journalisés | `TwoFactorAttempts`, `EnforceTwoFactorLockout`, `Api\V1\AuthController`, `FortifyServiceProvider` | `TwoFactorLockoutTest` |

## Le journal de sécurité

`storage/logs/audit-AAAA-MM-JJ.log`, conservé 180 jours. Il reçoit :

- les connexions réussies et les déconnexions (identifiant du compte) ;
- les tentatives échouées (adresse e-mail essayée, jamais le mot de passe) ;
- les connexions de l'application mobile et les codes de double authentification refusés, sur
  le site comme dans l'API, et le blocage du compte après trop de codes refusés ;
- les réinitialisations de mot de passe ;
- les comptes créés ou modifiés par un administrateur : qui, quel compte, quels champs ;
- les exports CSV des tickets : qui, combien de tickets.

Chaque ligne porte l'adresse IP. Le journal n'a pas d'écran dans l'application : il se lit sur
le serveur.

## L'application iOS

Elle applique les mêmes règles que l'application Android, avec les moyens d'iOS. Chaque ligne a
son test ou sa vérification de CI.

| Risque | Réponse | Preuve |
|---|---|---|
| Vol du jeton | Trousseau, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` : lisible téléphone déverrouillé, absent des sauvegardes et d'un nouvel iPhone. Le mot de passe n'est jamais stocké, et il est effacé du ViewModel après la connexion | `KeychainCredentialStoreTests.accessibility` (simulateur), `LoginViewModelTests.success` |
| Session révoquée | 401 : session effacée de l'appareil, retour à la connexion avec « session expirée ». Le 401 d'un ancien jeton n'efface pas la session ouverte depuis | `TicketUseCaseTests`, `SessionKeeperTests`, `AppContainerTests.expiredSession` |
| Trafic intercepté | App Transport Security : HTTPS imposé. Exception limitée aux adresses locales et à la configuration Debug (serveur de développement) | Étape « Version Release, HTTPS seulement » du job `ios-app`, `DebugTransportSecurityTests` |
| Jeton dans un journal | `AccessToken`, `Credentials` et `HTTPRequest` masquent le jeton, le mot de passe et le code dans leur description et dans `dump`. Journaux OSLog : adresse privée, ni en-tête ni corps ; `print` interdit | `DomainTests.dumpIsRedacted`, `requestIsRedacted`, `ios/scripts/check-logs.py` |
| Téléphone prêté ou posé | Verrouillage Face ID facultatif (code de l'iPhone en secours) ; tickets masqués dans le sélecteur d'applications et cachés à VoiceOver derrière le verrou | `AppLockTests`, `CoverTests` |
| Trop de requêtes | 429 : message, pas de nouvel essai en boucle | `refusedLogin`, `TicketListViewModelTests.failure` |
| Exigence d'Apple | `PrivacyInfo.xcprivacy` : ni suivi ni donnée collectée ; seule API sensible, `UserDefaults` pour le réglage Face ID | `PrivacyTests`, étape Release du job `ios-app` |

Non fait : l'épinglage de certificat (D99), et rien n'a été vérifié sur un vrai iPhone.

## Ce qui reste une limite

- **Le masquage n'est pas une garantie.** Il repose sur des motifs. Le nom d'une personne
  inconnue de l'application et écrit sans civilité (« Lucas Fontaine arrive lundi ») n'est pas
  reconnu, pas plus qu'un mot de passe uniquement en lettres écrit sans mot-clé. Un modèle
  local (Ollama) reste la seule façon de ne rien envoyer du tout.
- **Une injection de prompt peut encore influencer une suggestion.** Un texte bien tourné peut
  pousser le modèle vers une priorité ou un score de confiance. C'est pour cela que rien n'est
  appliqué sans un technicien, et que la réponse du modèle est validée comme une saisie.
- **Pas de restriction des scripts dans la `Content-Security-Policy`.** Livewire a besoin de
  scripts en ligne. La protection contre le XSS repose sur l'échappement systématique de Blade
  et sur le Markdown sans HTML.
- **Un technicien lit tous les tickets sur le site web** et peut reprendre celui d'un collègue :
  la file commune en a besoin (absences, entraide). La reprise est écrite dans l'historique du
  ticket. Seule l'application mobile est restreinte aux tickets assignés.
- **Le jeton mobile reste utilisable par qui déverrouille le téléphone.** Le chiffrement protège
  d'une copie du stockage, pas d'un téléphone déverrouillé. D'où les 7 jours et la révocation
  au changement de mot de passe.
- **L'épinglage de certificat se donne à la compilation**, pas dans le code : il faut connaître
  l'empreinte du certificat du serveur. La version publiée refuse de se compiler sans elle ; la
  version de débogage s'en passe, pour parler au serveur de développement.
- **Le temps de réponse est égalisé, pas identique.** « Mot de passe oublié » et la connexion font
  le même travail coûteux pour un compte connu ou inconnu, mais quelques écritures en base
  diffèrent encore. L'écart est de l'ordre de la milliseconde, noyé dans celui du réseau.
- **La limite par compte permet de gêner quelqu'un** : 20 mauvaises tentatives bloquent la
  connexion à ce compte pendant un quart d'heure. C'est le prix d'une protection contre une
  attaque répartie sur plusieurs machines.
