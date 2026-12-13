# API REST de l'application mobile

Cette API sert les applications Android et iOS du technicien. Elle réutilise les mêmes règles que le
site web : mêmes Policies, même machine à états, mêmes notifications.

- **Adresse de base** : `https://votre-serveur/api/v1`
- **Format** : JSON en entrée et en sortie. Envoyez l'en-tête `Accept: application/json`.
- **Dates** : ISO 8601, par exemple `2026-11-23T12:19:50+01:00`.
- **Réservée aux techniciens** : un compte utilisateur ou administrateur reçoit une erreur 403.

## Authentification

L'API utilise des jetons Laravel Sanctum. L'application échange une fois l'adresse e-mail et le
mot de passe contre un jeton, puis l'envoie avec chaque requête :

```
Authorization: Bearer 12|k3Jd...
```

Le mot de passe n'est jamais stocké sur le téléphone : seul le jeton l'est. Un jeton expire au
bout de 7 jours (`SANCTUM_TOKEN_EXPIRATION`) et est révoqué à la déconnexion. Tous les jetons d'un
compte sont révoqués quand son mot de passe ou son rôle change, ou quand il est désactivé.

## Résumé des routes

| Méthode | Route | Rôle |
|---|---|---|
| POST | `/login` | Obtenir un jeton |
| POST | `/logout` | Révoquer le jeton utilisé |
| GET | `/me` | Profil du technicien connecté |
| GET | `/tickets` | Tickets assignés au technicien |
| GET | `/tickets/{id}` | Détail d'un ticket et fil de discussion |
| PATCH | `/tickets/{id}/status` | Changer le statut |
| POST | `/tickets/{id}/messages` | Répondre ou écrire une note interne |

Toutes les routes sauf `/login` exigent un jeton. Elles sont limitées à 120 appels par minute et par compte
(code 429 au-delà).

## POST /login

Limitée à 5 tentatives par minute pour une adresse e-mail depuis une adresse IP, et à 20 tentatives
par quart d'heure pour une adresse e-mail quelle que soit l'adresse IP. Au-delà : code 429.

| Champ | Obligatoire | Description |
|---|---|---|
| `email` | oui | Adresse e-mail du compte |
| `password` | oui | Mot de passe |
| `device_name` | oui | Nom de l'appareil, affiché dans la liste des jetons |
| `code` | selon le compte | Code à 6 chiffres, si la double authentification est activée |

```bash
curl -X POST https://votre-serveur/api/v1/login \
  -H "Accept: application/json" -H "Content-Type: application/json" \
  -d '{"email":"tech1@triage.test","password":"password","device_name":"Pixel 8"}'
```

Réponse `200` :

```json
{
    "token": "12|k3JdQ0...",
    "expires_at": "2026-12-23T12:19:48+01:00",
    "user": { "id": 2, "name": "Thomas Bernard", "email": "tech1@triage.test", "role": "technician" }
}
```

| Code | Cas |
|---|---|
| 422 | Identifiants refusés. Le message est le même pour une adresse inconnue, un mauvais mot de passe et un compte désactivé, pour ne pas révéler quels comptes existent. |
| 422 | Code de double authentification manquant ou invalide (champ `code`). |
| 403 | Le compte n'est pas un technicien, ou il doit d'abord se sécuriser sur le site (mot de passe provisoire à remplacer, double authentification à activer). |
| 429 | Trop de tentatives. |

## POST /logout

Révoque le jeton utilisé pour cette requête. Les autres appareils du technicien restent connectés.

Réponse `204`, sans contenu.

## GET /me

Réponse `200` :

```json
{ "user": { "id": 2, "name": "Thomas Bernard", "email": "tech1@triage.test", "role": "technician" } }
```

## GET /tickets

Les tickets assignés au technicien connecté, du plus urgent au moins urgent, par pages de 20.
Les tickets clos sont exclus, sauf si on les demande.

| Paramètre | Description |
|---|---|
| `status` | Ne garder qu'un statut : `assigned`, `in_progress`, `waiting_user`, `resolved`, `closed`. Une valeur inconnue est ignorée. |
| `page` | Numéro de page (1 par défaut) |

Réponse `200` :

```json
{
    "data": [
        {
            "id": 7,
            "title": "Impossible de se connecter au VPN depuis mon domicile",
            "status": { "value": "in_progress", "label": "En cours" },
            "priority": { "value": "high", "label": "Haute" },
            "category": { "id": 2, "name": "Réseau" },
            "requester": { "id": 5, "name": "Karim Benali" },
            "assignee": { "id": 2, "name": "Thomas Bernard" },
            "is_late": true,
            "resolve_deadline": "2026-11-21T14:08:00+01:00",
            "created_at": "2026-11-21T06:08:00+01:00",
            "updated_at": "2026-11-21T08:29:00+01:00"
        }
    ],
    "links": { "first": "...", "last": "...", "prev": null, "next": null },
    "meta": { "current_page": 1, "last_page": 1, "per_page": 20, "total": 4 }
}
```

La liste ne contient ni description ni messages : ils ne sont chargés que dans le détail.

## GET /tickets/{id}

Le détail ajoute la description, le fil de discussion (notes internes comprises), et **ce que le
technicien a le droit de faire** : l'application affiche un bouton par statut de
`allowed_statuses`, sans connaître elle-même la machine à états.

Comme la page web à son ouverture, le fil ne contient que les 50 derniers messages, du plus ancien
au plus récent ; `earlier_messages_count` donne le nombre de messages plus anciens laissés de côté
(lisibles sur le site).

Réponse `200` :

```json
{
    "data": {
        "id": 10,
        "title": "Mot de passe Windows oublié après mes congés",
        "status": { "value": "assigned", "label": "Assigné" },
        "priority": { "value": "high", "label": "Haute" },
        "category": { "id": 3, "name": "Accès et comptes" },
        "requester": { "id": 7, "name": "Marc Dubois" },
        "assignee": { "id": 2, "name": "Thomas Bernard" },
        "is_late": true,
        "resolve_deadline": "2026-11-22T14:08:00+01:00",
        "created_at": "2026-11-22T06:08:00+01:00",
        "updated_at": "2026-11-22T07:42:00+01:00",
        "description": "De retour de congés, je ne me souviens plus de mon mot de passe...",
        "messages": [
            {
                "id": 15,
                "body": "Je déverrouille votre compte.",
                "is_internal": false,
                "author": { "id": 2, "name": "Thomas Bernard" },
                "created_at": "2026-11-23T12:19:50+01:00"
            }
        ],
        "earlier_messages_count": 0,
        "allowed_statuses": [ { "value": "in_progress", "label": "En cours" } ],
        "can_reply": true
    }
}
```

L'application mobile n'ouvre que les tickets assignés à son technicien : le ticket d'un collègue
ou un ticket non assigné renvoie une erreur 403, pour qu'un téléphone perdu n'ouvre pas toute la file.

| Code | Cas |
|---|---|
| 404 | Le ticket n'existe pas : `{"message": "Ressource introuvable."}`. |

## PATCH /tickets/{id}/status

| Champ | Obligatoire | Description |
|---|---|---|
| `status` | oui | Le statut visé, pris dans `allowed_statuses` |

```bash
curl -X PATCH https://votre-serveur/api/v1/tickets/10/status \
  -H "Accept: application/json" -H "Content-Type: application/json" \
  -H "Authorization: Bearer 12|k3JdQ0..." \
  -d '{"status":"in_progress"}'
```

Réponse `200` : le ticket mis à jour, au format de la liste.

Le changement est écrit dans l'historique du ticket et le demandeur est prévenu, exactement
comme depuis le site web.

| Code | Cas |
|---|---|
| 403 | Le ticket n'est pas assigné à ce technicien. |
| 422 | Statut inconnu (erreur de validation sur `status`). |
| 422 | Transition interdite par la machine à états. Exemple : `{"message": "Transition interdite : « Assigné » vers « Résolu »."}` |

## POST /tickets/{id}/messages

| Champ | Obligatoire | Description |
|---|---|---|
| `body` | oui | Le texte, de 2 à 5000 caractères |
| `is_internal` | non | `true` pour une note interne, invisible du demandeur (`false` par défaut) |

Réponse `201` :

```json
{
    "data": {
        "id": 15,
        "body": "Je déverrouille votre compte.",
        "is_internal": false,
        "author": { "id": 2, "name": "Thomas Bernard" },
        "created_at": "2026-11-23T12:19:50+01:00"
    }
}
```

Une réponse publique prévient le demandeur ; une note interne ne prévient personne.

Comme sur le site, un compte envoie au plus 10 messages par minute (`LIMIT_MESSAGES_PER_MINUTE`).

| Code | Cas |
|---|---|
| 403 | Le ticket est clos : `{"message": "Ce ticket est clos : la discussion est fermée."}`. |
| 422 | Message vide ou trop long. |
| 429 | Plus de 10 messages en une minute. |

## Erreurs

Les messages d'erreur sont en français et ne nomment jamais une classe interne. Un refus d'une
Policy donne sa raison quand il en a une (ticket clos, ticket d'un autre technicien).

Toutes les erreurs sont en JSON, avec au minimum un champ `message`.

| Code | Signification |
|---|---|
| 401 | Jeton absent, révoqué ou expiré : l'application renvoie à l'écran de connexion. |
| 403 | Action interdite pour ce compte ou ce ticket. |
| 404 | Ressource introuvable. |
| 422 | Données invalides (champ `errors` détaillé par champ) ou règle métier refusée. |
| 429 | Trop de requêtes. |

Exemple d'erreur de validation :

```json
{
    "message": "Le champ message est obligatoire.",
    "errors": { "body": ["Le champ message est obligatoire."] }
}
```

## Contrat de l'API

Le dossier `contracts/api-v1/` contient une réponse réelle de l'API par cas : connexion réussie
ou refusée, profil, liste, détail, changement de statut, message, erreurs 401, 403, 404, 422 et
429, déconnexion. Chaque fichier a la forme suivante :

```json
{ "status": 429, "headers": { "retry-after": "60" }, "body": { "message": "Trop de requêtes. Réessayez dans un instant." } }
```

- `status` : le code HTTP ;
- `headers` : seulement les en-têtes que l'application lit (aujourd'hui `retry-after`) ;
- `body` : le corps JSON, ou `null` quand la réponse est vide (déconnexion, code 204).

Ces fichiers sont écrits par le test Pest `tests/Feature/Api/ApiContractTest.php`, à partir de
données fixes : date du jour figée au 23 novembre 2026 à 10 h (heure de Paris), comptes et tickets
créés un par un, toujours dans le même ordre. Seul le jeton de la connexion, tiré au hasard, est
remplacé par `1|contract-token`. Les tests de l'application iOS décodent ces mêmes fichiers : si
l'API change, le test Laravel échoue en nommant le fichier concerné, et on vérifie les
applications mobiles avant d'accepter le changement.

Après un changement voulu de l'API, régénérer les fichiers puis relire le diff :

```bash
UPDATE_CONTRACTS=1 php artisan test --filter=ApiContract
```

Ne jamais modifier ces fichiers à la main. Le test ne tourne que sur SQLite (il est ignoré sur
MySQL) : sur MySQL, les identifiants auto-incrémentés ne reviennent pas en arrière avec la
transaction de chaque test, donc les `id` des réponses changeraient d'une exécution à l'autre.

## Données exposées

L'API ne renvoie que ce que l'application affiche. Pour les autres personnes (demandeur, auteur
d'un message), seuls l'identifiant et le nom sont transmis : jamais l'adresse e-mail. L'adresse
du technicien connecté n'apparaît que dans son propre profil.
