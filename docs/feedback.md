<!-- Created by Sébastien DAGUIN -->

# Signalement des réponses dans Noctis Chat

## Parcours utilisateur

Un vote est associé au message SwiftData de l’assistant sur l’appareil. Un second appui sur le même pouce le retire. Le pouce négatif, le drapeau et le menu contextuel ouvrent le formulaire après la génération. Une régénération réinitialise le vote. La synchronisation iCloud exclut le vote.

L’envoi est indépendant des trois choix facultatifs de diagnostic dans Confidentialité et iCloud. Le formulaire propose douze motifs, un commentaire facultatif (1 000 caractères Unicode) et deux extraits modifiables (2 000 chacun). Le partage de contenu démarre désactivé. L’app recherche la question d’origine dans la même discussion par son UUID. Une ancienne réponse peut avoir un champ question vide. Retirer le partage efface les deux extraits du formulaire. L’aperçu permet de vérifier les valeurs avant envoi.

Le rapport v1 contient une référence UUID aléatoire propre au brouillon, le motif, la langue, le choix de partage, les champs de texte sélectionnés et les métadonnées de génération disponibles. L’app peut fournir le modèle, la version de l’app, le build et les noms d’outils connus. Les versions du moteur, de la révision du modèle et du prompt système restent absentes tant que le moteur ne les expose pas de manière fiable.

## Écriture Firestore

Le client Swift lance une transaction en ligne sur la base Firestore native par défaut du projet configuré. Le cache de l’instance de signalement est en mémoire. Aucun compte n’est requis. La transaction consulte uniquement le reçu correspondant à un UUID v4 imprévisible. Si le reçu existe déjà, elle confirme la soumission d’origine. Sinon elle écrit atomiquement trois documents.

| Chemin | Usage |
| --- | --- |
| `feedback_reports/{id}` | Rapport privé créé avec le statut `pending`. Les clients ne peuvent ni le lire ni le modifier ni le supprimer. |
| `feedback_receipts/{id}` | Deux dates, consultation individuelle par référence, listes interdites. Sert à récupérer un accusé après une perte réseau. |
| `feedback_limits/intake` | Dernière admission, privée. Les règles imposent deux secondes entre deux nouveaux rapports pour tout le projet. Un utilisateur peut subir cette limite à cause d’un autre. |

Les règles vérifient la forme et les tailles, les collections associées et les horodatages serveur. L’échéance proposée est de 90 jours avec une tolérance d’un jour pour l’horloge de l’appareil. Une horloge fortement décalée peut entraîner un refus. Le limiteur ne bloque pas la facturation de toutes les requêtes refusées et ne garantit pas la disponibilité sous forte charge.

La transaction est limitée à une tentative SDK. Une erreur conserve le brouillon en mémoire et permet de réessayer avec la même référence. Le reçu ou la validation du commit par Firestore est nécessaire à la confirmation. Si la première écriture a abouti malgré une erreur réseau, le rapport d’origine est conservé. Une opération déjà reçue par le serveur peut aboutir si l’app se ferme.

## Mise en service par le responsable Firebase

1. Vérifier l’association du bundle iOS/macOS au projet, la présence du fichier de configuration dans l’archive et dans le checkout Xcode Cloud, et le rapprochement des dSYM de chaque archive avec Crashlytics. Le fichier fourni localement doit être disponible sur le runner. Pour les dSYM manquants, utiliser l’outil officiel `upload-symbols` avec le fichier de configuration et les dSYM de l’archive autorisée.
2. Choisir une région européenne compatible pour une nouvelle base. Pour une base existante, vérifier sa localisation effective, les conditions Google, le traitement des IP et des identifiants d’installation ainsi que les éventuels transferts. Les services de diagnostic ont leurs propres conditions de conservation.
3. Fusionner les blocs de `firebase/firestore.rules` avec les règles en vigueur et tester l’ensemble en recette. Une autorisation globale couvrant ces chemins contournerait les restrictions. Les règles Admin SDK et IAM sont indépendantes des règles mobiles. [Règles Firestore](https://firebase.google.com/docs/firestore/security/rules-conditions)
4. Activer la capacité App Attest sur l’identifiant Apple et régénérer les profils de signature. Enregistrer App Attest dans App Check et DeviceCheck pour les appareils de repli. Utiliser uniquement des jetons debug enregistrés sur le projet de développement pour les simulateurs Debug. Vérifier sur appareil signé les métriques de jetons pour toutes les apps utilisant Firestore. Activer ensuite, sur autorisation, l’application obligatoire d’App Check pour Firestore. [App Attest](https://firebase.google.com/docs/app-check/ios/app-attest-provider)
5. Valider la rétention de 90 jours. Activer une politique TTL sur `expiresAt` pour **chacun** des groupes `feedback_reports` et `feedback_receipts`. Surveiller les suppressions, les sauvegardes et les restaurations. Une date d’expiration seule ne supprime rien. Firestore effectue les suppressions de façon asynchrone. [TTL](https://firebase.google.com/docs/firestore/ttl)
6. Vérifier réception et réessai dans un projet de recette. Budgéter les lectures, trois écritures par admission, le stockage, les index, le trafic et les suppressions TTL. Les lectures des règles peuvent être facturées. Désactiver l’indexation des champs de texte libre qui ne servent pas à la recherche. Configurer des alertes de budget. [Tarifs Firestore](https://firebase.google.com/docs/firestore/pricing)

## Traitement et suppression

Limiter les accès par IAM, comptes individuels et MFA. Dans Firestore Console, ouvrir `feedback_reports` et trier les rapports `pending` par date. Contrôler quotidiennement les nouveaux signalements et traiter en priorité danger, discrimination et confidentialité. Le responsable habilité peut passer à `in_review`, puis à `resolved` ou `dismissed`. Renseigner un horodatage de traitement lors du changement de statut dans l’outil administratif, idéalement avec un timestamp serveur. Pour examiner les récurrences, regrouper les motifs par modèle et version, en gardant les textes dans l’espace d’assistance.

Pour l’accès ou l’effacement, l’utilisateur peut contacter sebdgn@sebastiendaguin.com avec sa référence. Vérifier la demande avant toute communication de contenu, sans demander systématiquement de pièce d’identité. Effacer le rapport, son reçu, et traiter les éventuelles copies opérationnelles conformément à la politique retenue. La référence du dernier rapport peut subsister dans le limiteur jusqu’à la prochaine admission. Traiter ce document avec l’administrateur lors d’un effacement. Aucun usage d’entraînement n’est prévu.

## Consentements et App Store

Analytics utilise le produit Core sans prise en charge publicitaire et des événements prédéfinis dépourvus de texte et d’identifiant de rapport. Crashlytics collecte les diagnostics techniques sur autorisation, avec changement de collecte automatique au lancement suivant. Sur iOS, Performance chronomètre la soumission sur autorisation. L’instrumentation réseau automatique est désactivée. Les réglages sont désactivés à l’installation. Une erreur réseau avec corps de requête n’est jamais fournie à Crashlytics par le module.

La section 1.2 vise aussi les apps de création de contenu par IA. Décrire le fonctionnement privé mono-utilisateur, le contact public, le signalement et la procédure de réponse rapide. Expliquer à App Review comment les exigences de filtrage des publications et de blocage des utilisateurs s’appliquent à un chat privé qui ne publie aucun contenu entre utilisateurs. Le formulaire couvre le signalement. Apple apprécie aussi les autres protections et le traitement effectif des demandes. Les sections 5.1.1 et 5.1.2 s’appliquent à l’information, au consentement et aux usages. Publier la politique en français et anglais et vérifier les liens de support et de confidentialité. [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [HIG Privacy](https://developer.apple.com/design/human-interface-guidelines/privacy)

Dans App Store Connect, examiner les données d’assistance, le contenu utilisateur, les interactions, les crashs, les performances, les identifiants d’installation et les informations géographiques éventuellement dérivées des IP par les SDK. Le manifeste de l’app déclare le contenu d’assistance comme potentiellement lié, car un utilisateur peut s’identifier dans le texte libre. Vérifier le rapport agrégé d’une archive signée et les paramètres réels du projet. Ne retenir l’exception de déclaration facultative que si tous ses critères sont satisfaits. Valider les finalités, la base juridique, les sous-traitants, les délais de suppression et les droits des personnes avant distribution. [Déclarations Apple](https://developer.apple.com/app-store/app-privacy-details/) · [Divulgations des SDK Firebase](https://firebase.google.com/docs/ios/app-store-data-collection)

## Tests locaux

- `scripts/test-identity.sh` couvre le vote, la migration SwiftData, les champs du rapport, le retrait du partage, les doubles appuis, l’échec hors ligne, l’annulation et les choix d’Analytics.
- Démarrer l’émulateur Firestore officiel avec `--host 127.0.0.1 --port 18641 --project_id demo-noctis-feedback --rules firebase/firestore.rules`, puis exécuter `scripts/test-firestore.sh`. Le script vérifie les règles via REST puis construit le client de test macOS avec la version verrouillée du SDK Apple et contrôle les deux accusés (création et réessai), puis coupe et réactive le réseau du SDK pour vérifier l’absence de soumission différée. Les deux tests ciblent uniquement cette adresse locale.
- Le scénario Debug `feedback` de `scripts/capture-ios-interface.sh` injecte un récepteur simulé. Avec `NOCTIS_CAPTURE_FEEDBACK_ONLY=1`, le script vérifie les captures sur iPhone et iPad, en clair à taille standard et en sombre avec le texte agrandi. Vérifier aussi le parcours réel sur appareil avec un projet de recette, VoiceOver, Dynamic Type, le mode avion, la signature App Attest et l’absence de trafic Analytics/diagnostics avant consentement.
