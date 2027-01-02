# Contrat serveur de collection et progression — lot A

**Statut : candidat isolé.** Ce document décrit le comportement du backend
dans ce lot. Il ne certifie ni un déploiement, ni une intégration Android Native.

## Décisions métier

- Le backend FastAPI est seul auteur de la collection et des récompenses.
  Les clients envoient des intentions, pas des montants d'XP.
- Un item explicitement à voir (`watchlist: true`) ne déclenche aucun XP,
  compteur de visionnage, bonus de métadonnées, streak ou badge par la route
  collection. Une valeur absente ou ambiguë dans un ancien document n'est
  pas interprétée comme un visionnage.
- Le premier visionnage confirmé (`watchlist: false` persisté) vaut 10 XP
  pour film, série (`tv`) et comic, 12 pour anime et manga, avant le plafond
  XP quotidien existant. Les bonus historiques d'avis, tags et badges sont
  distincts du barème de base et ne sont pas attribués sur la wishlist.
- Les anciennes récompenses existantes ne sont ni annulées ni recalculées.
  Un marqueur historique de bonus sans événement ne donne pas lieu à une
  récompense automatique. La réconciliation des comptes historiques est
  un lot séparé nécessitant une décision et des preuves de conservation.

## Contrat API existant, conservé

Auth : Firebase ID token vérifié ; UID dérivé exclusivement de la session.
Chemin canonique : `users/{uid}/collection/{contentType}_{contentId}`.
Les identifiants de catalogue sont vérifiés par le cache serveur ou le
fournisseur ; aucun accès au fournisseur pour une simple mise à jour.

| Opération | Résultat |
|---|---|
| POST /api/v1/collections/items avec watchlist=true | Persiste l'item ; gamification=null, new_badges=[], aucun XP. |
| POST avec watchlist=false | Persiste puis demande la récompense de premier visionnage. |
| POST répété sur un item existant | Retourne l'état enregistré ; aucune modification implicite des champs demandés. Répare un événement manquant si l'état enregistré est vu. |
| PUT /api/v1/collections/items/{id}, watchlist=false | Transition explicite ; même clé d'événement que le premier ajout vu. |
| PUT vers watchlist=true | Pas de nouveau bonus. Préserve la progression historique. |
| PUT partiel sans watchlist | Préserve le statut ; ne transforme pas une wishlist en visionnage. watchlist=null explicite est rejeté par 422. |

`contentId` et `contentType` déterminent l'identité; `memoryTag` canonique est
une chaîne facultative. À la création, l'ancien format liste est accepté et
le premier tag est conservé, conformément au stockage existant. Les dates de
création/mise à jour proviennent du serveur; `watchedDate` reste la date
déclarée (contrat de fuseau/temps à finaliser). Ne jamais utiliser une
récompense comme preuve de persistance de l'objet lorsque la réponse échoue.

### Invariants transactionnels

Avant toute nouvelle récompense collection, la transaction relit le document
canonique et vérifie l'UID, l'identité du contenu, l'état vu explicite et
l'absence de tombstone. Le montant est dérivé du type enregistré. Les
événements `collection_item`, `collection_review` et
`collection_memory_tag` utilisent chacun la clé existante
`sha256(source + ":" + itemId)` dans `users/{uid}/xpHistory`.
L'écriture d'un événement et des compteurs de profil est atomique; le
marqueur de bonus correspondant est écrit dans la même transaction.
Un retry, un changement À voir ↔ Vu ou une suppression/réaddition ne
réinitialise pas la clé. L'enregistrement de collection et l'attribution
restent deux opérations idempotentes; en cas d'interruption, un retry répare
l'événement manquant pour un item encore vu. Les droits d'écriture clients de
production doivent être alignés avant activation.

## Dépendances de convergence Android

Le projet candidat canonique est `collect-story`, base nommée `default`.
La configuration déployée et l'application Native doivent encore être
réconciliées. Les flux Android Native (écritures directes Firestore et
progression_events) ne sont pas modifiés dans ce lot. Une livraison d'outbox
ne constitue pas une preuve de récompense. Le contrat de date, rewatch,
abandonné, ID application, confidentialité et rollback requiert les lots
suivants; les actions de rewatch existantes de #34 ne sont pas modifiées ici.

## Preuves exigées

- Tests HTTP isolés : 0/10/12, transition et retry, données persistées,
  absence de récompense sur statut à voir, compatibilité memoryTag,
  état historique et garde transactionnelle.
- Émulateur Firestore avec projet demo explicite, hôte boucle locale et
  credentials anonymes : concurrence et garde d'état; aucun compte réel.
- Intégration multi-appareils, Firebase Auth réel et règle publiée :
  **non validés**. Aucune activation de ces modifications sans autorisation.
