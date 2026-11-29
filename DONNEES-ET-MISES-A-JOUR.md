# Données et mises à jour

Les événements, réservations, plans et logos personnels sont conservés dans
`%APPDATA%\Tableo\tableo.sqlite`, séparément du dossier du logiciel. Une nouvelle
version ouvre cette même base ; elle ne fournit aucune base à remplacer.
Le stockage refuse de retomber dans le dossier du logiciel si le dossier personnel
Windows ne peut pas être trouvé. Le nettoyage des livraisons ne touche pas ce dossier.

## Copies de secours et récupération

Avant certaines modifications, Sallunio conserve automatiquement l'état précédent
de l'événement dans la même base locale : au plus une copie toutes les quinze minutes,
jusqu'à cinq par événement et cinquante au total. La suppression d'un événement
conserve aussi une dernière copie. Dans **Fichiers → Récupérer une version précédente**,
choisir une date crée un événement séparé, sans remplacer les événements actuels.
Ce menu permet également de supprimer définitivement les copies de secours.

Ces copies contiennent les mêmes informations personnelles que les événements et
ne sont pas envoyées sur Internet. Elles ne remplacent pas une sauvegarde exportée
sur un autre support en cas de panne du disque. Si un événement devient illisible,
ses données restent conservées et les autres événements peuvent encore être ouverts.

Si un enregistrement échoue, une alerte reste visible : **Réessayer** ou
**Sauvegarder une copie** permet de protéger les dernières modifications. La fermeture
normale attend la fin des écritures en cours. Les exports JSON, CSV et PDF remplacent
l'ancien fichier seulement après écriture complète de leur remplacement.

Le bouton **Aide** ouvre le [wiki utilisateur Sallunio](https://github.com/LC-Soft-Workshop/Sallunio/wiki).

## Installer une mise à jour

Pour mettre à jour, décompresser la nouvelle livraison dans son propre dossier
`Sallunio-numéro-de-version`, fermer l'ancienne application et lancer la nouvelle.
Ne jamais décompresser un logiciel dans le dossier des données personnelles.
La vérification de version ne télécharge ni n'installe automatiquement de logiciel.

La seule requête de vérification consulte la dernière version publique de GitHub.
Elle transmet le numéro de version du logiciel dans son en-tête ; aucun événement,
nom, réservation, plan ou logo ne lui est fourni. GitHub reçoit les informations
habituelles d'une connexion Internet, dont l'adresse IP. Sans connexion, Sallunio
reste utilisable. Le menu du numéro de version permet une vérification manuelle
et l'ouverture de l'historique français.

## Publication du projet

`python tools/publication_files.py` liste les fichiers candidats autorisés.
Avant publication, leur contenu doit être relu : une liste de chemins protège des
exports accidentels, mais ne détecte pas une donnée personnelle écrite dans du code.
Ne pas employer `git add .` ni copier un dossier de données utilisateur.
`python tools/publication_files.py --tracked` refuse les fichiers suivis hors liste.
Les tests et l'exemple CSV utilisent uniquement des données fictives.

Le paquet Windows est construit à partir d'une liste fermée de fichiers compilés,
de documentation publique et d'un seul exemple fictif. Tout fichier supplémentaire
dans le dossier compilé bloque sa fabrication. Une livraison existante n'est jamais
écrasée. Une empreinte SHA-256 accompagne le ZIP.

Les futures migrations de données devront rester non destructives et être testées
sur une copie fictive d'une base existante avant livraison. La version 1.0.31 ne
modifie pas le schéma ni le contenu des événements existants.
