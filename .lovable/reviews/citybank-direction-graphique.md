# CITYBANK — Phase 2 : proposition graphique

## Ce qui est soumis à validation

Une direction **institutionnelle, claire et premium**, appliquée aux écrans et fonctions réellement présents dans ValtisBank, sans création implicite de modules bancaires.

Trois planches accompagnent cette proposition :
1. Identité, palette, typographie, boutons, champs et statuts.
2. Organisation du tableau de bord desktop, avec navigation latérale.
3. Adaptation mobile, présentation du virement et connexion.

**Ce sont des maquettes statiques de conception : elles ne constituent pas une application opérationnelle.** Les montants sont volontairement remplacés par des tirets, aucun nom de client ou donnée financière n’est inventé. Aucun fichier applicatif, service, connexion, schéma ou donnée n’est modifié.

## 1. Identité CITYBANK

- Nom provisoire **CITYBANK**, lisible dès l’en-tête.
- Symbole proposé : trois piliers géométriques de hauteurs différentes, évoquant structure et stabilité.
- Wordmark en capitales, sans arc rouge, logo ni élément propriétaire Citibank.
- Pas de dégradé, halo, effet métallique ou ombre spectaculaire.
- L’identité sera ensuite centralisée pour permettre le changement de nom, logo, favicon, couleurs et coordonnées sans nouvelle refonte.

Le symbole est une proposition de création, pas une vérification juridique de disponibilité de marque.

## 2. Palette et utilisation

| Rôle | Couleur | Usage proposé |
|---|---|---|
| Bleu principal | #056DAE | Actions principales, sélection, repères interactifs |
| Marine | #003B70 | Titres et identité |
| Bleu profond | #002B50 | Accents institutionnels ponctuels |
| Blanc | #FFFFFF | Surface dominante, formulaires et comptes |
| Fond | #F2F5F8 | Arrière-plan des espaces de travail |
| Bordure | #DCE3EA | Séparateurs et limites discrètes |
| Texte | #172B3A | Lecture principale et valeurs financières |
| Positif | #16A36A | Indicateurs positifs, accompagnés d’un libellé |
| Négatif | #D64545 | Indicateurs négatifs, accompagnés d’un libellé |

Nuances auxiliaires proposées : bleu de sélection #E8F2F9 et texte secondaire #526575. Elles seront centralisées, pas dispersées dans les écrans.

Le bleu n’occupe pas toutes les surfaces : le blanc domine ; les statuts ajoutent des accents verts et rouges limités. Les petits textes de statut gardent une couleur de lecture sombre ; leur sens ne dépend jamais de la couleur seule. Les contrastes seront mesurés dans l’application avant livraison.

## 3. Typographie et rythme

- **Source Sans 3**, seule famille principale proposée ; elle est utilisée dans les planches.
- Graisses 400 et 600 ; chiffres tabulaires pour les montants et colonnes financières.
- Titres 32/24 px, texte 16/14 px, libellés secondaires 12 px ; taille adaptée à la hiérarchie, pas proportionnelle à la largeur de l’écran.
- Espacements de référence : 4, 8, 16, 24 et 32 px.
- Champs et commandes principales : 44 px minimum pour les interactions mobiles.
- Coins : 4 à 8 px ; bordures fines ; ombres réservées aux fenêtres et menus si nécessaires.
- Montants alignés, devise explicite, masquage des soldes conservé.

## 4. Navigation et organisation

### Desktop

Navigation latérale stable :
- Vue d’ensemble → `/dashboard`.
- Comptes → `/wallets`.
- Cartes → `/cards`, puis détail existant.
- Moyens de paiement → `/settings`.
- Administration → `/admin`, uniquement pour les utilisateurs autorisés.

Le support reste une **action ouvrant le widget existant**, pas une fausse nouvelle page. Les notifications restent accessibles depuis l’en-tête. Les langues FR/EN, la déconnexion et le masquage des soldes sont conservés ; les planches simplifient certains détails pour montrer la composition.

### Mobile et tablette

Menu compact ouvrant un panneau ; mêmes destinations et droits. Comptes empilés, actions larges, formulaires lisibles, fenêtres transformées en parcours adapté lorsque nécessaire. Aucun tableau ne doit provoquer un débordement horizontal de toute la page ; une zone de défilement locale pourra être employée lorsque la comparaison de colonnes l’exige.

Vérifications prévues à 375, 390, 768, 1024 et 1440 px lors de l’implémentation. Les planches ne constituent pas une preuve de test sur ces tailles.

## 5. Tableau de bord

Ordre de lecture proposé :
1. Identité et accès aux notifications.
2. Accueil de l’utilisateur et synthèse des soldes.
3. Actions de virement et réception.
4. Portefeuilles CAD/EUR et autres devises réellement disponibles.
5. KYC et pièces requises selon l’état du dossier.
6. Suivi des virements entrants et support existants.

La conversion globale reste signalée comme indicative si les taux fixes de l’application sont conservés. Aucun graphique n’est proposé sans données réelles et définition claire de la période. L’activité récente fictive n’est pas remplacée par un tableau inventé ; son branchement réel demanderait de valider le périmètre prévu dans l’audit.

Le bouton KYC de la planche illustre l’emplacement d’une action : son libellé et sa présence seront adaptés au statut et aux actions effectivement disponibles. L’accueil nominatif, les langues et les contrôles de confidentialité sont à conserver dans l’écran final.

## 6. Formulaires et parcours existants

### Virements

Compte source, destinataire, montant, référence, motif et détail éventuel restent des champs distincts. La planche est volontairement condensée : elle ne remplace pas le formulaire complet ni ses règles.

Les étapes réelles, erreurs, justificatifs émetteur/destinataire, annulation et résultat sont conservés. Une seule soumission active est présentée ; cela ne remplace pas les garanties serveur identifiées comme insuffisantes dans l’audit. Aucun contrôle AML, routage SWIFT ou succès bancaire réel n’est certifié par la présentation.

### Connexion

Formulaire sobre sur une surface claire, identité CITYBANK, e-mail et mot de passe, chargement et erreurs. Inscription, confirmation e-mail, renvoi et retour sont conservés.

Un bouton de révélation du mot de passe peut être ajouté en présentation. **Le mot de passe oublié n’est pas ajouté implicitement : ce parcours est absent de la source et nécessite une validation de périmètre.** Aucune nouvelle authentification parallèle n’est proposée.

### Cartes et documents

Présentation de carte à dimensions stables, chiffres masqués, statut et gamme lisibles. Les cartes SQL et représentations MT103 ne seront pas présentées comme émises par un prestataire ou transmises à un réseau bancaire réel. Les justificatifs KYC restent des pièces du parcours existant, pas un module de relevés inventé.

## 7. Système de composants proposé

Réutiliser les composants Radix/shadcn existants, puis harmoniser les variantes :
- Boutons principal, secondaire, tertiaire et action destructive avec confirmation.
- Champs, sélecteurs, recherche, cases, onglets et interrupteurs quand le parcours existant les utilise.
- Badges de statut, notifications visuelles, messages d’erreur et d’attente.
- Menus, infobulles, fenêtres, panneau mobile, chargements et états vides.
- Présentation de portefeuille, montant, carte, virement, document KYC et ligne administrative.

Les éléments comme sélecteur de date ou pagination seront harmonisés seulement là où ils ont une fonction réelle. Aucun composant de bénéficiaire ou relevé n’est créé pour simuler un module absent.

## 8. Frontière de cette validation

**Valider cette proposition signifie valider le look, la typographie, le symbole provisoire et l’organisation des écrans.** Cela n’autorise pas une modification du schéma, des droits, de l’authentification, des services externes ou une publication.

Avant une refonte fonctionnelle connectée : il reste à décider explicitement de l’environnement isolé et du maintien des identités, et à obtenir les définitions SQL manquantes. Les corrections financières et de sécurité feront l’objet de décisions séparées. Aucun test n’utilisera la production.

## 9. Contrôle qualité de cette phase

- Trois pages PDF produites et rendues en images pour inspection visuelle.
- Lisibilité, marges, alignements, absence de chevauchement et textes français inspectés sur chaque page.
- Amélioration après inspection : textes des statuts rendus sombres avec indicateurs colorés ; montant et motif séparés dans la planche de virement.
- Fichiers applicatifs modifiés : **aucun** ; données et backend modifiés : **aucun**.
- Pas de tests fonctionnels ni d’implémentation prétendus : il s’agit d’un document de conception.
- Suite immédiate : votre seconde validation, ou vos corrections sur ces planches.
