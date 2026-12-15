# CITYBANK — bilan de vérification du 15 décembre 2026

## Périmètre

Tests sur la copie isolée de démonstration avec deux comptes temporaires autorisés. Aucun transfert bancaire réel. Les pièces KYC portent explicitement « DEMONSTRATION — DOCUMENT FICTIF NON VALIDE ». Aucun compte du propriétaire n’a été utilisé.

## Vérifié dans le navigateur

- Accès aux pages connectées avec sessions temporaires.
- Refus d’un mot de passe e-mail incorrect depuis le formulaire réel.
- Dépôt d’une pièce KYC fictive pour chacun des deux comptes ; passage en révision.
- Déverrouillage administrateur avec le secret choisi et rôle administrateur temporaire.
- Approbation des deux dossiers KYC ; carte standard active.
- Crédit administratif fictif de 100 CAD.
- Virement interne fictif de 25 CAD, avec soldes 75 CAD émetteur / 25 CAD destinataire ; un autre virement de 25 CAD passe après les corrections finales.
- Refus d’un virement supérieur au solde depuis le formulaire.
- Blocage et réactivation de la carte du destinataire.
- Ouverture du détail de carte corrigée : le parent /cards absorbait auparavant le détail.
- Annulation pendant la vérification, avec réponse serveur d’annulation confirmée après correction de la course avec la création du virement.
- Un client sans rôle administrateur ne peut pas afficher le panneau, même en connaissant le mot de passe supplémentaire ; appel direct admin_list_clients également refusé.

## Tests conservés

Huit tests exécutés avec succès : trois tests du flux e-mail, deux tests de résolution des pages, trois tests d’intégration des virements sur les comptes temporaires. Les tests d’intégration sont opt-in et nécessitent un environnement de test explicite ; ils sont ignorés par défaut sans identifiants de comptes temporaires.

Les contrôles finaux côté serveur refusent les virements annulés, les destinataires non identifiés, les soldes devenus insuffisants et les comptes/devises incohérents. Une demande de confirmation répétée ne débite pas deux fois. Les comptes sont verrouillés pendant le débit/crédit. La progression ne modifie pas les virements annulés.

## Limites non validées

- Connexion réussie par e-mail/mot de passe : branche applicative testée avec simulation, mais pas validée de bout en bout avec une vraie paire e-mail/mot de passe. Les comptes temporaires fournis sont sans mot de passe ; leur initialisation a échoué côté service de connexion (500 pour la modification utilisateur, puis 401 pour l’accès administratif). Ne pas présenter ce test comme réussi en conditions réelles.
- Réception de l’e-mail de confirmation non testée ; confirmation e-mail laissée active, pas de contournement.
- Pas de certification des règles AML/EDD, du moteur IA ni de l’ensemble des modules administratifs. Aucun prestataire bancaire ou émetteur réel de carte n’est confirmé.
- Les risques historiques du dépôt qui dépassent les contrôles autorisés ici restent décrits dans l’audit. Ne pas publier comme banque opérationnelle.
- Le mot de passe administrateur choisi est enregistré uniquement dans les secrets. Il ne remplace pas le rôle administrateur. Les comptes temporaires et leur rôle sont retirés après les tests ; aucun administrateur permanent n’a été créé.

## Nettoyage

Les deux documents KYC fictifs et toutes les données applicatives des deux comptes temporaires (virements, notifications, audits, conversations, cartes, soldes, rôles, profils) ont été supprimés. Les comptes de test de connexion sont gérés par le mécanisme temporaire de Lovable.
