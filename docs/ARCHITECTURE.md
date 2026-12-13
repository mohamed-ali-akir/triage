# Architecture et conventions

## Le trajet d'un ticket

1. Un salarié crée un ticket (`CreateTicket`). Un mot de passe écrit par erreur est retiré avant
   l'enregistrement.
2. Les traitements longs partent en file d'attente (`app/Jobs`) : la recherche de doublons
   toujours, la classification si l'IA est activée, puis la réponse suggérée quand la
   classification a réussi. Le texte est anonymisé avant tout envoi à l'IA (`PiiMasker`). Sans
   IA, le ticket part directement en tri manuel.
3. Le ticket attend dans la file des techniciens. Un technicien accepte, corrige ou rejette la
   suggestion, puis prend le ticket.
4. Chaque changement d'état passe par `TicketWorkflow`, qui vérifie la machine à états
   (`TicketStatus`), verrouille la ligne du ticket, écrit l'historique et prévient les personnes
   concernées.
5. Le ticket est résolu, noté par le demandeur, clos, puis son contenu est effacé au bout de la
   durée de conservation.

Le modèle de données et ses diagrammes sont dans [MODELE_DONNEES.md](MODELE_DONNEES.md), les
choix techniques dans [DECISIONS.md](DECISIONS.md).

## Organisation du code

| Dossier | Contenu |
|---|---|
| `app/Enums` | Rôles, statuts, priorités. La machine à états est dans `TicketStatus` |
| `app/Services/Tickets` | `TicketWorkflow` (seul point d'entrée pour modifier un ticket) et `TicketNotifier` |
| `app/Services/Ai` | `AiProvider` et ses fournisseurs, `TicketClassifier`, `SuggestionReviewer`, journal des appels |
| `app/Services/Privacy` | `PiiMasker` (anonymisation avant envoi à l'IA) et `TicketAnonymizer` (purge RGPD) |
| `app/Services/Evaluation` | Jeu de test, méthode de référence, calcul des mesures, rapport |
| `app/Services/Dashboard` | Statistiques du tableau de bord |
| `app/Services/Kb` | Recherche dans la base de connaissances (plein texte MySQL, repli par mots-clés) |
| `app/Jobs` | Les trois traitements en file d'attente : classification, réponse suggérée, doublons |
| `resources/prompts` | Les prompts envoyés à l'IA |
| `app/Actions` | Opérations partagées entre le site et l'API mobile (créer un ticket, publier un message) |
| `app/Policies` | Règles d'accès à un ticket |
| `app/Livewire` | File du technicien, fil de discussion, champ titre qui suggère des articles du centre d'aide |
| `app/Http` | Contrôleurs, Form Requests, middleware |
| `database/seeders` | Données de référence et données de démonstration |
| `tests` | Tests de fonctionnalité (`Feature`) et unitaires (`Unit`) |
| `mobile` | Application Android du technicien (voir [mobile/README.md](../mobile/README.md)) |
| `ios` | Application iOS du technicien (voir [ios/README.md](../ios/README.md)) |
| `contracts/api-v1` | Réponses réelles de l'API, relues par les tests du serveur et de l'application iOS |

## Convention de langue

Le projet suit une seule règle, pour que personne n'ait à se demander dans quelle langue écrire :

| Quoi | Langue | Pourquoi |
|---|---|---|
| Code : classes, méthodes, variables, noms des tests | Anglais | C'est la langue de Laravel, de PHP et de leur documentation |
| Commentaires dans le code | Anglais | Ils se lisent avec le code qu'ils expliquent |
| Tout ce que lit un utilisateur : vues Blade, messages affichés après une action, erreurs métier (`TicketWorkflowException`), sorties des commandes `triage:*` | Français | L'application s'adresse aux salariés d'une PME française |
| Prompts envoyés à l'IA (`resources/prompts`) | Français | Les tickets et les réponses attendues sont en français |
| Documentation, messages de commit, pull requests | Français | Ce sont les documents du projet d'études |

Les textes français de l'interface sont écrits directement dans les vues et les contrôleurs,
sans passer par la fonction de traduction `__()`. C'est un choix : l'application n'a qu'une
langue, et un fichier de traduction avec une seule langue ajouterait un détour sans rien
apporter. Le dossier `lang/fr` ne contient que les messages du framework (validation,
authentification, pagination), comme l'explique la décision D17. Si une deuxième langue devenait
nécessaire, ces textes passeraient alors dans `lang/`.

L'application Android suit la convention d'Android : les textes de ses écrans sont dans
`mobile/app/src/main/res/values/strings.xml`, ce qui permettrait d'ajouter une langue par un
simple dossier `values-en`. Les messages d'erreur de l'API viennent du module `core`, en Kotlin
pur sans ressources Android, et restent écrits dans `ApiResult.kt`.
