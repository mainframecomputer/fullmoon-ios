<!-- Created by Sébastien DAGUIN -->

# Signalement par e-mail

Les réponses terminées de l’assistant proposent un vote, un drapeau et une commande de signalement dans leur menu contextuel. Un vote négatif ouvre le formulaire. Le vote est modifiable et local au message SwiftData. Une régénération le réinitialise. Le format de synchronisation iCloud exclut le vote.

Le formulaire reste en mémoire. L’utilisateur choisit un des douze motifs et peut ajouter un commentaire de 1 000 caractères. Le partage de contenu est désactivé à chaque ouverture. L’activation copie jusqu’à 2 000 caractères par extrait. La question est recherchée dans la même discussion par son identifiant d’origine. Lorsque la question est absente, l’utilisateur peut remplir le champ lui-même. Désactiver le partage efface les deux extraits du formulaire. L’aperçu rassemble le texte exact du corps de l’e-mail.

La référence aléatoire identifie ce brouillon pendant toute sa durée de vie. Le message indique le motif, la date, la langue et les métadonnées disponibles lors de la génération. Seuls les noms connus des outils sont repris. Le numéro de révision du modèle et les versions du moteur et du prompt ne sont pas exposés par le parcours actuel.

Sur iOS avec Mail configuré, le composeur natif donne la main à l’utilisateur pour l’envoi. Sur Mac ou lorsque ce composeur est indisponible, l’app demande à la messagerie par défaut d’ouvrir un brouillon. Une commande de copie explicite et l’adresse d’assistance sont disponibles depuis l’aperçu. Distinguer une remise à Mail de la réception effective dans la boîte d’assistance. Mail peut mettre en attente un message envoyé hors ligne. Les brouillons externes sont ensuite gérés par la messagerie.

## Exploitation

- Restreindre l’accès à la boîte d’assistance aux personnes habilitées et activer l’authentification multifacteur. Vérifier la réception auprès de chaque client mail pris en charge avant diffusion.
- Relever les nouveaux signalements chaque jour ouvré. Prioriser les motifs de danger, discrimination et confidentialité. Affecter un responsable et appliquer des libellés de boîte « en attente », « en cours », « résolu » ou « classé ».
- Regrouper les doublons par référence. Pour les récurrences, compter les motifs par modèle et version disponibles. Conserver les extraits dans la boîte d’assistance et utiliser des données fictives pour reproduire les problèmes.
- Traiter les demandes d’accès ou d’effacement à l’adresse d’assistance avec la référence. Vérifier l’expéditeur avant de communiquer des données. Rechercher aussi les réponses, transferts autorisés et éléments supprimés.
- Valider une rétention initiale de 90 jours avec le responsable de la boîte, configurer sa politique de purge (corbeille et sauvegardes comprises) et publier la durée retenue. La conservation des copies de l’expéditeur dépend de sa messagerie. Les rapports sont destinés à l’examen humain, aucune réutilisation pour l’entraînement n’est prévue.
- Documenter le fournisseur de messagerie, ses sous-traitants, la région de traitement, les transferts éventuels et la base juridique avant publication. Le parcours n’ajoute aucun service Firebase facturable.

## Soumission Apple

La section 1.2 vise explicitement les apps de création de contenu par IA. Expliquer à App Review le fonctionnement mono-utilisateur, l’absence de fil public, le moyen de signalement, la réponse aux demandes et le contact publié. Les sections 5.1.1 et 5.1.2 concernent la collecte et l’usage des données envoyées. Publier la politique dans les langues de l’app et vérifier son URL depuis la fiche. [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

Pour App Store Connect, examiner l’adresse e-mail, les données d’assistance, les contenus volontairement joints et leur association possible à l’expéditeur. Vérifier tous les critères de déclaration facultative avant de revendiquer une exception. Contrôler le rapport des manifestes de confidentialité de l’archive signée et les pratiques réelles de la boîte. [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)

## Vérification

Exécuter les scripts existants `scripts/test-identity.sh` (votes, persistance, composition, consentement et migration) et `scripts/test-response-activity.sh` (activité de génération). Pour le contrôle sur appareil, utiliser une conversation fictive. Vérifier VoiceOver, la taille du texte, les deux apparences, l’ouverture depuis le menu et le pouce négatif, l’annulation du composeur, le mode avion et un appareil sans compte Mail. Pour un essai de distribution, utiliser une boîte de recette autorisée.
