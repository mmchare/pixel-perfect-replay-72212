# CITYBANK — feuille de route

- [x] Phase 1 : inspecter la copie GitHub, cartographier fonctionnalités, routes, données, sécurité et dépendances ; livrer le rapport.
- [x] Validation du rapport — audit approuvé ; seule la proposition graphique est autorisée.
- [x] Phase 2 : préparer les trois planches graphiques et la proposition de design system CITYBANK ; vérifier visuellement chaque page.
- [x] Seconde validation : direction graphique approuvée.
- [x] Environnement choisi : copie isolée de démonstration, écrans ValtisBank installés et connexion e-mail activée.
- [x] Phases 3–5 : appliquer CITYBANK, Source Sans 3, palette validée, navigation latérale et navigation compacte mobile aux écrans existants.
- [x] Phase 6 : navigation et écran Cartes vérifiés à 375, 390, 768, 1024 et 1440 px ; tableau de bord vérifié à 1280 px.
- [x] Phase 7 : tests ciblés KYC, cartes, administration, transferts fictifs et droits exécutés ; limites consignées dans le bilan.
- [x] Phase 8 : documenter les tests, limites et nettoyage des comptes temporaires.

- [x] Renforcer et tester les contrôles de débit final : annulation, solde, destinataire identifié et absence de double débit.

- [ ] Connexion e-mail réussie de bout en bout et réception de confirmation : attend un compte confirmé avec mot de passe ; les comptes temporaires sans mot de passe ne permettent pas de terminer ce test.

- [x] Ajouter les justificatifs PDF privés pour tous les statuts enregistrés (virement et destinataire, refus avant création inclus) et vérifier leur génération.
- [ ] Conserver les tentatives refusées avant création, après autorisation reçue ; aucun débit et accès privé au destinataire identifié.
