# Vision (tenue par le producteur)

Ce document appartient à Gérald. Le studio peut proposer des modifications par PR,
mais ne les merge qu'avec son accord.

> **Statut : brouillon v0 proposé par le studio.** Les passages marqués _(hypothèse)_ sont des
> propositions du studio, pas des décisions. Les choix qui reviennent au producteur sont listés
> en fin de document, chacun avec une recommandation.

## Pitch
Dans une cité minière murée, empoisonnée par la pierre qui luit, une poignée de survivants doit tenir jusqu'à l'aube
du dernier jour. L'un d'eux porte la Mue : le jour il ment, la nuit il chasse. Un jeu de
déduction sociale en 3D où l'on enquête avec ses yeux autant qu'avec sa langue.

Nom de travail du monde : **Vaudrecôte** _(hypothèse, nom inventé)_. Le titre du jeu reste U237 tant
que le producteur n'en a pas choisi un.

## Piliers
Chaque fonctionnalité doit servir au moins l'un d'eux, sinon elle sort du scope.

1. **Personne n'est sûr.** La méfiance naît de ce qu'on a vu (ou pas vu) dans le monde 3D :
   une silhouette dans une ruelle, une porte ouverte, une trace de griffes, un alibi qui ne colle pas.
2. **La nuit appartient au monstre.** Le cycle jour/nuit (hérité du Loup-garou) structure la partie :
   le jour on coopère et on se surveille, la nuit on survit. La peur doit être physique, pas seulement verbale.
3. **Parties courtes, tables bavardes.** 10 à 15 min par partie, entre amis, jouable sur téléphone.
   Le jeu fournit les preuves et les prétextes, les joueurs fournissent le drame.

## Univers (original)
_(hypothèse, à valider ou remplacer par le producteur)_

- **Le lieu** : Vaudrecôte, cité minière et marchande bâtie sur un fleuve. Ses mineurs ont percé un filon
  de **pechblende**, le minerai d'uranium, que les habitants appellent la **Lueur** : une pierre noire
  veinée d'un éclat bleu pâle, chaude au toucher, qui se vend à prix d'or comme remède et talisman.
  Puis le mal est venu : peau qui pèle, cheveux qui tombent, fièvres, et d'étranges mues. Le roi a fait
  murer la ville. Les quartiers sont à moitié effondrés, inondés par endroits,
  envahis de rats et de brouillard. Les cloches du beffroi sonnent encore, personne ne sait qui les tire.
- **La Lueur** : c'est notre équivalent de la malepierre, en version « réelle » : une richesse qui ronge.
  Tout le monde en veut (elle achète une place dans le convoi de sortie, elle trahit qui l'a touchée),
  mais s'en approcher expose. Le monstre est plus fort près des filons. Elle éclaire faiblement la nuit,
  ce qui en fait aussi un repère et un piège. _(hypothèse : son rôle exact dans la boucle est à prototyper)_
- **Les joueurs** : des survivants retranchés dans un quartier (pilleurs, prêtre défroqué, soldat déserteur,
  apothicaire...). Ils doivent rallumer les feux de garde, trouver vivres et remèdes, et tenir trois nuits
  jusqu'à l'ouverture des portes.
- **Le traître** : un ou deux d'entre eux portent la **Mue**, une mutation née de la Lueur.
  Humain le jour, il se transforme la nuit en **Rongeur** _(nom provisoire)_ : une bête grande et voûtée,
  à la peau grise et pelée, aux yeux laiteux, qui se déplace à quatre pattes sur les toits et dans les égouts.
  Transformé, il est plus fort et plus rapide, mais il laisse des traces (sang, boue, griffures)
  et doit reprendre forme humaine avant l'aube.
- **Ton** : sombre, sale, fataliste, avec une pointe d'humour noir dans les rôles et les morts.
  On s'inspire de références historiques et folkloriques (pestes médiévales, loups-garous,
  médecins à bec, cités murées, mines de pechblende de Bohême et « mal des mineurs ») qui sont du domaine public.

### Note sur la propriété intellectuelle
Warhammer, Mordheim, les Skavens et le rat-ogre sont des marques et créations de Games Workshop.
Un jeu qui reprend leurs noms, factions, lieux ou designs reconnaissables nécessite une licence
de Games Workshop, qui accorde ses licences jeu vidéo à des studios sous contrat et encadre de
près les créations de fans depuis la mise à jour de sa politique IP en 2021.
Le studio propose donc de garder le **ton** (cité en ruine maudite, guerre de bandes, monstre parmi
les joueurs), qui n'appartient à personne, et d'inventer tout le reste : pas d'hommes-rats organisés en clans, ni de brute-rat cousue de métal.
Une pierre qui corrompt est un motif générique (on le retrouve dans beaucoup de fictions) : on le garde
avec la Lueur, mais sans le nom « malepierre », sans comète tombée du ciel et sans éclat vert. La Lueur
sort d'une mine et brille bleu pâle. Le monstre s'inspire du loup-garou et de l'irradiation plutôt que
d'un design existant.

## Boucle de jeu
_(hypothèse : recommandation du studio, fondée sur les jeux qui ont fait leurs preuves)_

Choix du producteur : **enquête plutôt que tâches**, avec des **rôles à pouvoirs** hérités du Loup-garou.

Patterns éprouvés repris :
- **Loup-garou / Mafia** : alternance jour (débat, vote) / nuit (le traître agit), élimination par vote,
  rôles secrets à pouvoirs distribués au hasard.
- **Among Us** : réunion d'urgence et signalement de cadavre ; délai entre deux meurtres.
- **Jeux d'enquête à indices physiques (Murder Mystery de Roblox, Deceit, Trouble in Terrorist Town)** :
  les preuves sont des objets du monde qu'on examine ; le pouvoir d'un rôle donne une information
  que les autres doivent croire ou non.
- **Jeux à voix de proximité (Lockdown Protocol...)** : on n'entend que ceux qui sont près de soi,
  ce qui rend les rencontres en 3D décisives.

**Nombre de joueurs variable** (demande du producteur) : une partie se lance de 4 à 10 joueurs.
Comme dans Among Us, l'hôte règle le salon (rôles actifs compris) et le jeu propose des valeurs par défaut :

| Joueurs | Porteurs de la Mue | Rôles spéciaux villageois | Durée visée |
|---|---|---|---|
| 4 à 6 | 1 | 2 | ~10 min |
| 7 à 10 | 2 | 3 à 4 | ~15 min |

Ce qui doit s'adapter au nombre _(hypothèse, à régler en playtest)_ : nombre d'indices posés, délai entre
deux attaques, durée du jour et du conseil, taille du quartier ouvert (on ferme des rues à petit effectif).

### L'enquête
_(hypothèse)_ Le jour, il n'y a pas de tâches à faire : on fouille le quartier. Chaque attaque nocturne et chaque
déplacement du monstre laisse des **indices physiques** que n'importe qui peut trouver et examiner :
- le corps (heure de la mort, blessures) et ce qu'il tenait ;
- des traces (boue, sang, griffures) qui mènent vers un lieu ;
- les portes forcées, les objets déplacés, les lampes éteintes ;
- la poussière de Lueur : le porteur de la Mue en garde sur lui après sa transformation.

Un indice dit **où** et **quand**, rarement **qui** : le « qui » vient des alibis, des pouvoirs et du débat.
Les indices dispersent les joueurs comme le font les tâches d'Among Us, et la dispersion donne au monstre
ses occasions.

### Rôles
Proposés par le producteur, en version temps réel 3D :
- **La Petite Fille** : peut se cacher (tonneaux, recoins, sous les étals) et espionner la nuit sans être vue.
  Si un monstre la trouve, elle meurt. Elle voit des choses, mais ne peut rien prouver.
- **La Voyante** : une fois par nuit, regarde un joueur et apprend s'il porte la Mue.
- **Le Chasseur** : voit les traces fraîches du monstre (lisibles par lui seul) et possède une arme
  à un coup, qui ne peut viser qu'un monstre transformé. Il ne peut donc jamais tuer un innocent ;
  le défi est de trouver le Rongeur la nuit et de toucher.

Idées du studio _(hypothèses, à trier par le producteur)_ :
- **L'Apothicaire** (la Sorcière du Loup-garou) : une potion qui sauve une victime, un poison qui tue. Une fois chacun.
- **Le Médecin à bec** : autopsie un corps : heure exacte de la mort et cause (griffes du Rongeur,
  poison, balle du Chasseur). Croisée avec les alibis, l'heure dit qui ne pouvait pas être là.
- **Le Sonneur** : depuis le beffroi, voit les torches allumées dans le quartier la nuit, donc qui est dehors.
- **Le Mineur** : sait mesurer la Lueur ; il peut dire qui en porte des traces, sans savoir si c'est
  par la Mue ou parce qu'il a fouillé près d'un filon.
- **Le Garde** (le Salvateur) : porte une lanterne bénite. La nuit, un joueur qui reste dans son halo
  ne peut pas être attaqué. Le Garde peut se tromper de protégé (s'il escorte un porteur, celui-ci a un alibi).
- **Le Fossoyeur** (le Chaman) : peut entendre un mort une fois ; le mort peut lui dire un seul mot.
- **Le Vieux Soldat** (l'Ancien) : survit à la première attaque et blesse le Rongeur. La blessure reste
  sur la forme humaine du porteur le lendemain (il boite). Pour que ce soit un indice et pas une preuve,
  d'autres joueurs doivent pouvoir boiter aussi : la ville en ruine blesse (plancher pourri qui cède,
  éboulis, morsure de rats), et une blessure se soigne chez l'Apothicaire _(hypothèse)_.

Côté monstre :
- **Le Porteur de la Mue** : humain le jour, Rongeur la nuit. Transformé, il est **impossible à identifier** :
  tous les Rongeurs se ressemblent, rien ne trahit qui est dessous (règle du producteur).
  Les indices viennent de ce qu'il fait et de quand il disparaît, pas de son apparence.
  La mutation et le retour à la forme humaine prennent quelques secondes pendant lesquelles il est vulnérable
  et visible : il doit se cacher pour muer (règle du producteur). Être surpris en train de muer le démasque.
  C'est le moment de tension clé, et c'est ce qui donne de la valeur à la Petite Fille et au Sonneur.
- **Le Contaminé** _(idée)_ : humain qui sert le monstre sans se transformer ; il peut effacer des indices
  ou en poser de faux. Il apparaît humain à la Voyante.

Rôle neutre :
- **Le Pilleur** _(idée)_ : gagne seul s'il quitte la ville avec assez de Lueur, quel que soit le camp vainqueur.

### Déroulé d'une partie
Exemple à 8 joueurs, 2 porteurs de la Mue, 3 cycles :
1. **Jour (3 min)** : on fouille le quartier, on examine les indices de la nuit, on se croise et on parle
   (voix de proximité). Les porteurs de la Mue jouent les enquêteurs et peuvent brouiller les pistes.
2. **Nuit (2 min)** : brouillard, lumière réduite aux torches. Les porteurs peuvent se transformer et tuer,
   avec un délai entre deux attaques. Les rôles de nuit agissent (Voyante, Petite Fille, Garde...).
   Les autres restent près des feux et des groupes.
3. **Conseil au beffroi (2 min)** : à l'aube, ou à tout moment quand on découvre un corps et sonne la cloche.
   Débat, puis vote pour envoyer quelqu'un au bûcher (ou personne). Le rôle du brûlé est révélé _(hypothèse)_.
4. **Fin** : les villageois gagnent s'ils brûlent tous les porteurs ou tiennent jusqu'à l'aube du 3e jour ;
   les porteurs gagnent s'ils sont aussi nombreux que les humains.

## Plateformes
- Téléphone (navigateur) pour les playtests ; plateformes de sortie à décider.
- Multijoueur en ligne obligatoire pour ce genre : c'est le plus gros risque technique du projet
  (réseau, salons, synchronisation). Le studio propose de le dérisquer dès le prototype _(hypothèse)_.

## Art bible
_(hypothèse, à compléter avec des références visuelles choisies par le producteur)_

- **Palette** : désaturée, gris-vert et brun boue le jour ; bleu nuit et noir la nuit. Une seule couleur chaude
  forte : la lumière orangée des feux et des torches, qui signifie « sécurité ». Le rouge est réservé au sang
  et aux traces du monstre. Le bleu pâle froid est réservé à la Lueur : danger, richesse, corruption.
- **Formes et silhouettes** : architecture médiévale tordue (colombages penchés, toits effondrés, ponts de bois),
  verticalité forte. Personnages trapus, exagérés, lisibles de loin : chaque survivant reconnaissable
  à sa silhouette et à une couleur d'accessoire (capuche, écharpe) même dans le noir.
  Le Rongeur : silhouette voûtée et allongée, clairement non humaine, jamais vue en pleine lumière.
- **Niveau de détail** : low poly stylisé, couleurs unies plutôt que textures (cohérent avec la génération
  Blender par script et le budget téléphone). Le détail vient de l'éclairage et du brouillard.
- **Éclairage et ambiance** : brouillard volumétrique bon marché (fog de distance), sources de lumière
  rares et ponctuelles, ombres longues. Les flaques et l'eau du fleuve reflètent les feux.
- **Ce qu'on ne fait pas** : pas de gore réaliste (morts suggérées, ellipses), pas de réalisme photo,
  pas d'éléments reconnaissables d'une licence existante (voir note PI), pas d'interface chargée.

## Décisions du producteur à prendre
Pour chaque question, la recommandation du studio est en premier.

1. **Univers** : garder le monde original proposé (Vaudrecôte, la Lueur, la Mue) ? Ou en proposer un autre ?
   Ou chercher une licence Games Workshop (démarche d'éditeur, coûteuse, réservée en pratique aux studios établis) ?
2. **Vue** :
   - **Troisième personne** (recommandé) : on lit les silhouettes et les gestes des autres, le monstre est
     plus visible, c'est plus jouable au doigt sur téléphone, et la caméra SpringArm existe déjà.
   - Première personne : plus de paranoïa et d'immersion, mais plus dur sur téléphone et moins lisible.
3. **Taille de partie** : variable, décidé par le producteur. Reste à fixer les bornes :
   - **4 à 10 joueurs** (recommandé) : 4 permet de playtester à peu, 10 est le haut de gamme du genre
     (au-delà, les conseils deviennent trop longs).
   - 6 à 12 joueurs : plus riche en déduction, mais difficile à réunir pour tester.
4. **Rôles** : enquête et rôles à pouvoirs, décidé par le producteur. Reste à trier la liste de rôles :
   le studio recommande de prototyper avec 4 rôles (Voyante, Chasseur, Petite Fille, Médecin à bec),
   puis d'en ajouter un par playtest.
5. **Communication** :
   - **Voix de proximité + chat au conseil** (recommandé, à confirmer techniquement sur navigateur).
   - Texte et émotes seulement : plus simple, moins de tension.
6. **Prototype** : boucle en greybox à 4 joueurs en ligne (un jour, une nuit, un conseil), pour juger le fun
   le plus tôt possible _(hypothèse)_.

## Jalon en cours
Prototype : _boucle de jeu à valider par le producteur (voir ci-dessus)._
