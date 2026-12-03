# Première soumission iOS de Noctis Chat

## Notes pour App Review

Copier le texte anglais ci-dessous dans les notes de vérification de la fiche Noctis Chat.

> Noctis Chat is a private, single-user AI assistant. No sign-in is required. There is one on-device model on iPhone and iPad and no bot directory, public feed or user-to-user messaging. For testing, use a physical device with Wi-Fi and enough free storage. On first launch, continue to model preparation and approve the approximately 1.9 GB download from Hugging Face. Keep the app open until it is ready, then start a conversation.
>
> To verify local generation, disconnect from the network after setup and ask “Suggest three names for a book club.” To check web access, reconnect and ask “Search the web for the latest Swift release.” The app previews each proposed query and asks permission to send it to search providers and consult the results. A message containing an HTTPS address also requires approval before the model may visit it.
>
> To report a finished reply, tap its flag or use its context menu. Choose a reason, optionally redact the question and reply excerpts (sharing starts off), and tap Send report. Cloud Firestore confirms receipt before the app displays the reference. Optional usage statistics and crash reporting can be disabled in Settings. The privacy policy is available during onboarding and in Settings → Privacy and iCloud. iCloud sync is optional. Conversation and profile deletion are available in Settings.

## Fiche App Store Connect

| Champ | Action avant envoi |
| --- | --- |
| Confidentialité | Publier les textes français et anglais disponibles dans le dossier de l’app. Vérifier les URL en navigation privée et les renseigner pour chaque langue. |
| Assistance | Fournir une page publique dédiée à Noctis Chat avec un moyen de contact fonctionnel. Vérifier la réception des signalements dans Firestore et celle des demandes de confidentialité à sebdgn@sebastiendaguin.com. |
| App Privacy | Examiner le rapport de confidentialité de l’archive signée et les pratiques des fournisseurs. Documenter séparément l’inférence locale, iCloud privé, le téléchargement, les recherches et les signalements volontaires. Brave déclare conserver les requêtes sous forme désidentifiée. Examiner en particulier la catégorie « Historique de recherche » avant de valider la fiche. Justifier chaque réponse selon les critères Apple de collecte et de déclaration facultative. |
| Classification d’âge | Évaluer les réponses du modèle en français et en anglais, les tentatives de contournement et les contenus Web accessibles. Utiliser la fréquence observée du contenu sensible pour le questionnaire. La fonction de communication entre utilisateurs est absente du MVP. |
| Territoires | Si la Chine continentale fait partie du lancement, examiner la déclaration de service IA et les justificatifs LLM ou algorithme demandés dans App Store Connect. |
| TestFlight | Valider une archive Release distribuée sur un iPhone et un iPad représentatifs, dont le matériel le moins puissant pris en charge. Tester installation neuve, reprise après téléchargement interrompu, premier message hors ligne, recherche acceptée et refusée, verrouillage, effacement local et iCloud de production. Vérifier aussi les deux langues, les contacts de support et la présence du manifeste de confidentialité. |

La guideline 4.7 concerne les apps qui proposent des logiciels en dehors du binaire, dont des chatbots. Les notes décrivent le modèle téléchargé et le moteur embarqué pour permettre à Apple d’apprécier ce périmètre. Si un catalogue de bots tiers ou des échanges entre utilisateurs sont ajoutés, réexaminer notamment le signalement, le blocage, les liens et les restrictions d’âge. Les consignes données au modèle et le niveau strict de recherche sont à vérifier sur appareil avec le modèle distribué.

## Références

- [App Review Guidelines, notamment 1.1, 1.5, 2.1, 4.2.3(ii), 4.7 et 5.1](https://developer.apple.com/app-store/review/guidelines/)
- [Classification d’âge des assistants IA et chatbots](https://developer.apple.com/news/?id=ks775ehf)
- [Pratiques de Brave Search pour les requêtes](https://search.brave.com/help/privacy-policy)
- [Déclarations App Privacy](https://developer.apple.com/app-store/app-privacy-details/)
- [Informations de conformité selon les territoires](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information)
