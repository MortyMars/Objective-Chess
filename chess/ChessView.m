// ChessView.m
// chess
// Initial code by Andrew Wang on 15/07/2013
// Refactoring by MortyMars in 2020


// CLASSE DE DÉFINITION DE L'ÉCHIQUIER EN TERMES DE VUES (construction graphique de l'échiquier, des pièces...)
// par opposition à la classe ChessBoard qui traite les données d'un 'board'

#import "ChessView.h"
#import "ChessConfig.h"
#import "AppDelegate.h"
#import "Util.h"
#import "ChessBoard+MakeMoves.h"


BOOL engineIsBusy = NO;



@implementation ChessView

   @synthesize delegate;

   @synthesize uiFlipped;


   // ==================================================================================================
   // MÉTHODE AUTO EXÉCUTÉE À LA CREATION DE CHESSVIEW
   // Elle en initialise une instance, allouant la mémoire et initialisant des variables
   /* Pour rappel, le type 'id' représente un pointeur sur un objet générique, un type Objective-C
   représentant "tout objet". Une instance de n'importe quelle classe Objective-C peut être stockée dans
   une variable id. Un id et tout autre type de classe peuvent être assignés l'un à l'autre sans casting
   On utilise le type id quand on veut renvoyer un objet dont on ne connaît pas encore le type ou quand
   une méthode peut prendre n'importe quel type d'objet en argument. -------------------------------- */
   -(id)initWithFrame:(NSRect)frame
   {
      self = [super initWithFrame:frame];
      if (self) {
         // Initialisation de liveBoard
         liveBoard = [[ChessBoard alloc] init];
         
         // Initialisation des tableaux recevant les pièces capturées
         self.capturedByWhite = [NSMutableArray array];
         self.capturedByBlack = [NSMutableArray array];
      }
      
      return self;
   } // Fin de méthode


   // ==================================================================================================
   // MÉTHODE ASSURANT LE DESSIN DE L'ÉCHIQUIER - APPELÉE PAR 'drawRect'
   // La Méthode est appelée automatiquement (en fait c'est 'drawRect' qui est appelée) dès que ChessView
   // nécessite d'être dessinée ou mise à jour...
   -(void)drawBoard
   {
      if (engineIsBusy) return;
      
      /* 'self.bounds.size' pointe sur les dimensions de la vue ChessView contenant l'échiquier
      La vue ChessView est définie à 600x600 (cf. le fichier xib)
      Chaque case fait donc 600/8 de large et de haut, elle est donc au format 75x75         */
      float tileWidth  = self.bounds.size.width  / 8;
      float tileHeight = self.bounds.size.height / 8;
      
      CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
      
      /* CHARGEMENT DE L'IMAGE DE TOUTES LES PIÈCES - Pour que ça marche, l'image regroupant les pièces doit
      être au format de 360x120 avec une résolution de 72x72 - Chaque pièce a donc une taille de 60x60    */
      NSImage *piecesImage = [NSImage imageNamed:@"pieces.png"];
      
      // Dessin de l'échiquier et des pièces par balayage des 64 cases, une à une
      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            
            // Détermination des coordonnées moteur (ex et ey)
            int ex = self.uiFlipped ? 7 - x : x;
            int ey = self.uiFlipped ? 7 - y : y;
            
            // DESSIN DES CASES DE L'ÉCHIQUIER, UNE À UNE
            // Détermination de la case concernée
            CGRect destRect = CGRectMake(x * tileWidth, y * tileHeight, tileWidth, tileHeight);
            
            // ✅ 1️⃣ DESSINER LE FOND D'ABORD
            // si x+y n'est pas un multiple de 2 c'est une case 'Blanche'
            if ((x + y) % 2 == 1) {
               CGContextSetRGBFillColor(context, 1, 1, 1, 1);        // BLANC opaque
            }
            // dans le cas contraire c'est une case 'Noire'
            else {
               CGContextSetRGBFillColor(context, 0.5, 0.5, 0.5, 1);  // GRIS opaque
            }
            CGContextFillRect(context, destRect);
            
            // ✅ 2️⃣ AJOUTER LES OVERLAYS PAR-DESSUS
            // Si la case est celle de la pièce sélectionnée
            if (isThereTileSelected && selTile.x == ex && selTile.y == ey) {
               CGContextSetRGBFillColor(context, 0.5, 0.3, 1, 1);    // MAUVE opaque
               CGContextFillRect(context, destRect);
            }
            // Si la case fait partie des positions autorisées pour la pièce
            else if ([PosAcceptees containsObject:[Pos posWithX:ex y:ey]]) {
               CGContextSetRGBFillColor(context, 0, 1, 0, 0.4);      // VERT transparent
               CGContextFillRect(context, destRect);
            }
            
            
            // ✅ 3️⃣ DESSIN DES PIÈCES, TOUT AU LONG DE LA PARTIE
            Piece *piece = [liveBoard pieceAtPos:[Pos posWithX:ex y:ey]];
            Side side = piece.side;
            
            // Si une pièce (invisible à ce stade) existe sur la case active, alors on la dessine
            if (piece) {
               int index = 0;
               switch (piece.type) {
                  case Invalide:         break;
                  case Dame: index = 0;  break;   // La Dame est la pièce indexée 0 dans pieces.png
                  case Roi:  index = 1;  break;   // Le Roi                       1
                  case Tour: index = 2;  break;   // La Tour                      2
                  case Pion: index = 3;  break;   // Le Pion                      3
                  case Fou:  index = 4;  break;   // Le Fou                       4
                  case Cava: index = 5;  break;   // Le Cavalier                  5
                  default:                     break;
               }
               /* Le dessin de chaque pièce est un carré de 60x60 extrait de la planche pieces.png de 360x120
               'index' sert à positionner le curseur de sélection sur l'abcisse 0, 60, 120, 180, 240 ou 300
               Si la pièce est Noire l'ordonnée = 0, sinon elle est = 60 pour atteindre les pièces blanches */
               CGRect sourceRect = CGRectMake(index * 60, (side == sideBlack) ? 0 : 60, 60, 60);
               [piecesImage drawInRect:destRect fromRect:sourceRect operation:NSCompositingOperationSourceOver fraction:1];
            }
         }
      }
      
      // ✨ DESSIN DE LA SURBRILLANCE DU 'HINT'
      if (hintStartSquare || hintDestSquare) {
         CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
         
         // Surbrillance case de départ (mauve)
         if (hintStartSquare) {
            CGRect startRect = [self rectForSquareAtX:hintStartSquare.x Y:hintStartSquare.y];
            
            // Fond de case (abandonné pour éviter une surcharge de couleur)
            //CGContextSetRGBFillColor(context, 1, 1, 0, 0.3);       // JAUNE transparent
            //CGContextFillRect(context, startRect);
            
            // Bordure de case
            CGContextSetRGBStrokeColor(context, 0.4, 0.0, 0.8, 1);   // MAUVE opaque
            CGContextSetLineWidth(context, 5);                       // épaisseur 5
            CGContextStrokeRect(context, startRect);
         }
         
         // Surbrillance case de destination (vert)
         if (hintDestSquare) {
            CGRect destRect = [self rectForSquareAtX:hintDestSquare.x Y:hintDestSquare.y];
            
            // Fond de case (abandonné pour éviter une surcharge de couleur)
            //CGContextSetRGBFillColor(context, 0, 1, 0, 0.5);       // VERT transparent
            //CGContextFillRect(context, destRect);
            
            // Bordure de case
            CGContextSetRGBStrokeColor(context, 0.0, 0.8, 0.0, 1);   // VERT opaque
            CGContextSetLineWidth(context, 5);                       // épaisseur 5
            CGContextStrokeRect(context, destRect);
         }
      }
      
      // 🔦 DESSIN DE LA SURBRILLANCE DU AIMOVE
      if (IaStartSquare || IaDestSquare) {
         CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
         
         // Surbrillance case de départ (mauve)
         if (IaStartSquare) {
            CGRect startRect = [self rectForSquareAtX:IaStartSquare.x Y:IaStartSquare.y];
            
            // Fond de case (abandonné pour éviter une surcharge de couleur)
            //CGContextSetRGBFillColor(context, 1, 1, 0, 0.3);       // JAUNE transparent
            //CGContextFillRect(context, startRect);
            
            // Bordure de case
            CGContextSetRGBStrokeColor(context, 1.0, 0.87, 0.13, 1); // JAUNE vif opaque
            CGContextSetLineWidth(context, 5);                       // épaisseur 5
            CGContextStrokeRect(context, startRect);
         }
         
         // Surbrillance case de destination (vert)
         if (IaDestSquare) {
            CGRect destRect = [self rectForSquareAtX:IaDestSquare.x Y:IaDestSquare.y];
            
            // Fond de case (abandonné pour éviter une surcharge de couleur)
            //CGContextSetRGBFillColor(context, 0, 1, 0, 0.5);       // VERT transparent
            //CGContextFillRect(context, destRect);
            
            // Bordure de case
            CGContextSetRGBStrokeColor(context, 1.0, 0.46, 0.09, 1); // ORANGE vif opaque
            CGContextSetLineWidth(context, 5);                       // épaisseur 5
            CGContextStrokeRect(context, destRect);
         }
      }
      
      // ✅ DESSIN DES PIÈCES CAPTURÉES
      NSImage *capturedImage = [NSImage imageNamed:@"pieces_prises.png"];
      // Votre planche 180x60 : 6 colonnes x 2 rangées, chaque vignette = 30x30
      // Mapping index identique à drawBoard : Dame=0, Roi=1, Tour=2, Pion=3, Fou=4, Cava=5
      // Rangée 0 (y=0) = Noirs, Rangée 1 (y=30) = Blancs (même convention que pieces.png)

      CGFloat vignette  = 30.0;
      CGFloat offsetX   = 665;   // marge gauche
      CGFloat spacingW  = 18.0;  // chevauchement léger pour économiser l'espace

      // --- Pièces capturées par les Blancs (PIÈCES NOIRES) ---
      // Affichées sous l'échiquier (y proche de 0)
      CGFloat yWhite = -vignette +45; // juste en dessous de l'échiquier
      // Si votre vue dépasse l'échiquier vers le bas, ajustez ce y

      NSArray *sortedCapturedByWhite = [self.capturedByWhite
          sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
              return [b compare:a]; // tri décroissant par valeur de PieceType
          }];

      for (int i = 0; i < (int)sortedCapturedByWhite.count; i++) {
          PieceType type = (PieceType)[sortedCapturedByWhite[i] intValue];
          int col = 0;
          switch (type) {
              case Dame: col = 0; break;
              case Roi:  col = 1; break;
              case Tour: col = 2; break;
              case Pion: col = 3; break;
              case Fou:  col = 4; break;
              case Cava: col = 5; break;
              default: break;
          }
          CGRect sourceRect = CGRectMake(col * 30, 0, 30, 30); // rangée 0 = Noirs
          CGRect destRect   = CGRectMake(offsetX + i * spacingW, yWhite, vignette, vignette);
          [capturedImage drawInRect:destRect
                           fromRect:sourceRect
                          operation:NSCompositingOperationSourceOver
                           fraction:1.0];
      }

      // --- Pièces capturées par les Noirs (PIÈCES BLANCHES) ---
      // Affichées au-dessus de l'échiquier
      //CGFloat yBlack = self.bounds.size.height + 2; // juste au-dessus
      CGFloat yBlack = -vignette +5; // juste en dessous de l'échiquier

      NSArray *sortedCapturedByBlack = [self.capturedByBlack
          sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
              return [b compare:a];
          }];

      for (int i = 0; i < (int)sortedCapturedByBlack.count; i++) {
          PieceType type = (PieceType)[sortedCapturedByBlack[i] intValue];
          int col = 0;
          switch (type) {
              case Dame: col = 0; break;
              case Roi:  col = 1; break;
              case Tour: col = 2; break;
              case Pion: col = 3; break;
              case Fou:  col = 4; break;
              case Cava: col = 5; break;
              default: break;
          }
          CGRect sourceRect = CGRectMake(col * 30, 30, 30, 30); // rangée 1 = Blancs
          CGRect destRect   = CGRectMake(offsetX + i * spacingW, yBlack, vignette, vignette);
          [capturedImage drawInRect:destRect
                           fromRect:sourceRect
                          operation:NSCompositingOperationSourceOver
                           fraction:1.0];
      }
      
   } // !drawBoard


   // ==================================================================================================
   // MÉTHODE GÉRANT LA SÉLECTION À LA SOURIS DES CASES ORIGINE ET DESTINATION SUR L'ECHIQUIER
   // Le joueur joue en désignant la (case de la) pièce sélectionnée, puis la case destination
   -(void)mouseDown:(NSEvent *)theEvent
   {
      // Comme vu plus haut, 'self.bounds.size' pointe sur les dimensions de la vue ChessView contenant l'échiquier
      float tileWidth  = self.bounds.size.width / 8;   // et ChessView est définie à 600x600 (cf. fichier xib)
      float tileHeight = self.bounds.size.height / 8;  // Les cases font donc 600/8 de large et de haut --> 75x75
      
      /* Lorsque l'on décale ChessView dans la fenêtre de l'appli (ce qui a été le cas pour faire de la
      place pour les repères de cases qui ont été ajoutés), on décale les deux repères (O,x,y) superposés,
      de l'échiquier d'une part et du pointeur de la souris d'autre part.
      D'où la correction en ligne+5 faisant à nouveau correspondre la case cliquée avec la position curseur */
      CGPoint pos = [theEvent locationInWindow];
      int x = pos.x / tileWidth, y = pos.y / tileHeight;
      
      /* 'Pos *uiPos = [Pos posWithX:x y:y]' = Ancienne formule à modifier car, ayant décalé l'échiquier
      de 75x75, càd d'1 case complète, il faut corriger la position du curseur de -1 case en x et en y   */
      Pos *uiPos = [Pos posWithX:x -1 y:y -1];

      // Conversion UI → moteur
      int ex = self.uiFlipped ? 7 - uiPos.x : uiPos.x;
      int ey = self.uiFlipped ? 7 - uiPos.y : uiPos.y;

      Pos *enginePos = [Pos posWithX:ex y:ey];
      
      // Initialisation de variables
      Piece *selPiece = [liveBoard pieceAtPos:enginePos]; // selPiece est la pièce sélectionnée
      
      /* sideCourant, déclaré dans Util.h, prend la valeur de la couleur de la dernière pièce
      valide sélectionnée. Si selPiece est nil, sideCourant sera sideInvalid et le move de AI sera shunté */
      
      /* SI UNE CASE (DESTINATION) N'EST PAS SÉLECTIONNÉE : C'EST LE CAS AU PREMIER CLIC
      (pour que l'expression soit Vraie il faut que le basculeur logique 'isThereTileSelected' soit Faux) */
      if (!isThereTileSelected) {
         // S'il y a une pièce sur la case où on a cliqué
         if ([liveBoard pieceAtPos:enginePos]) {
            selTile = enginePos;         // la case sélectionnée devient la case cliquée
            isThereTileSelected = YES; // le BOOL notant la sélection de case est placé sur YES pour la suite
            
            // puis on calcule les position acceptées pour la pièce à partir de son emplacement
            PosAcceptees = [RuleBook PosLegalesForPiece:selPiece atPos:enginePos inBoard:liveBoard];
         }
      } // Fin de if --> on file sur 'self.needsDisplay=YES' en ligne 258
      
      // AU CONTRAIRE, SI UNE CASE (DESTINATION) EST SÉLECTIONNÉE : C'EST LE CAS AU SECOND CLIC
      else {
         // le mouvement demandé doit figurer dans les mouvements autorisés
         if (enginePos.x != selTile.x || enginePos.y != selTile.y)
         {
            if ([PosAcceptees containsObject:enginePos]) // le test ne marche pas sur un NSMutableSet...
            {
               [self MakeJoueurMoveVersDest:enginePos];
               [maMinimax EvalBoardForSide:sideJoueur board:liveBoard];
               self.needsDisplay = YES;
               
               /* ON NE CONTINUE QUE SI MAT NON DÉTECTÉ ET QUE LE MODE 'AUTO' EST ACTIF */
               if (!stopMatOuPat && modeAuto == YES)
               {
                  /* NSTimer permet de programmer un appel différé (de 2/100 de seconde ici) à
                  'MakeComputerMove' tout en permettant la poursuite du programme.
                  Ainsi, la position choisie par le JOUEUR pour son coup est prise en compte et dessinée
                  tout de suite sur l'échiquier, ce qui est -visuellement parlant- plus acceptable que de
                  voir les coups Joueur et IA se matérialiser 'simultanément' sur l'échiquier comme le ferait
                  un banal '[Minimax MakeComputerMove]' */
                  [NSTimer scheduledTimerWithTimeInterval:0.02         target:self
                                                 selector:@selector(MakeComputerMove)
                                                 userInfo:nil         repeats:NO];
               }
            }
         }
         
         // RAZ variables
         isThereTileSelected = NO;     // Le basculeur (BOOL) est repositionné sur NO
         PosAcceptees = nil;
         stopMatOuPat = NO;
      } // Fin de Else --> on passe ensuite, là encore, sur 'self.needsDisplay=YES'
      
      /* On force enfin le rafraichissement de l'affichage de ChessView, ce qui provoque l'apparition des
      positions acceptées (en vert) au premier clic, et le déplact graphique de la pièce lors du second */
      self.needsDisplay = YES;
      
   } // !mouseDown



   // ==================================================================================================
   // REALISATION DU DEPLACEMENT CALCULE PAR L'AI
   // Dans la version initiale on ne pouvait jouer contre l'ordinateur qu'avec les Blancs, l'AI ne
   // réalisait donc que des mouvements pour les Noirs.
   // La présente méthode permet à l'AI de jouer les Noirs ou les Blancs
   -(void) MakeComputerMove
   {
      // AVANT TOUT MVT ON MET À JOUR L'AFFICHAGE DE L'ÉVAL POUR VALORISER LE MOVE JOUEUR QUI VIENT D'ÊTRE RÉALISÉ
      int liveEvalWhitePOV;
      NSString *liveStrEvalBoard;
      
      liveEvalWhitePOV = [maMinimax EvalBoardForSide:sideWhite board:liveBoard]; // Recalcul d'EvalBoard, base liveBoard
      liveStrEvalBoard =[ChessView VisualIndicator:liveEvalWhitePOV];
      monConnecteur.lblEvalBoard.cell.title = liveStrEvalBoard;
      NSLog(@"🌤️ Eval coup Joueur => EvalWhitePOV : %d, Str%@\n", liveEvalWhitePOV, liveStrEvalBoard);
      
      // Mise à jour de la Vue dans le thread ppal (si on n'y est pas déjà le cas) pour rendre visible la MàJ
      // de la status barre
      dispatch_async(dispatch_get_main_queue(), ^{
         self.needsDisplay = YES;
      });
      
      // CONSTRUCTION DU MOVE AI
      Move *aiMove = [maMinimax BestMoveForSide:sideIA Board:liveBoard];
      
      ChessBoard* savedBoard = liveBoard.copy; // Sauvegardé pour ConvertEnStringMove avant PerformMove

      // Sauvegarde de l'état avant ce coup réel, pour une éventuelle annulation
      [liveBoard saveUndoState];
      
      /* RÉALISATION EFFECTIVE DU MOVE  ----  Il ne s'agit pas ici d'un "move de test" défait plus tard
      par un 'unmakeMove'. On utilise donc un Cast forcé vers un 'void', car un 'MoveState' retourné ne
      serait pas utilisé par un unmakeMove à suivre, ce qui créerait une alerte du compilateur.      */
      //MoveState st = [liveBoard makeMove:aiMove];
      (void)[liveBoard makeMove:aiMove];
      
      // Alimenter les tableaux des pièces prises
      if (aiMove.isCapture && aiMove.capturedPiece) {
          if (aiMove.capturedPiece.side == sideBlack) {
              [monConnecteur.maChessView.capturedByWhite
                  addObject:@(aiMove.capturedPiece.type)];
          } else {
              [monConnecteur.maChessView.capturedByBlack
                  addObject:@(aiMove.capturedPiece.type)];
          }
      }
      
      // REPRISE DU PROJET
      // Mise à jour de l'historique avec le coup AI
      [maMinimax recordMoveInGameHistory:liveBoard->zobristKey];
      [liveBoard VerifierTripleRepetition];
      
      // Affichage du coup IA en Log
      if (sideIA == sideBlack) {
         NSLog(@"🎲 Coup n°%d IA : %@", liveBoard->nbEntiers, aiMove);
      }
      else {
         NSLog(@"🎲 Coup n°%d IA : %@", liveBoard->nbEntiers, [Move opMove:aiMove]);
      }
      
      // Gestion des indicateurs d'affichage du Roque dans la liste des coups joués
      petitRoque = NO;
      grandRoque = NO;
      //if (sideJoueur == sideWhite) {
         //if (aiMove.isCastling && aiMove.fromSquare == 4 && aiMove.toSquare == 6) {
         if (aiMove.isCastling && aiMove.start.x == 4 && aiMove.dest.x == 6) {
            petitRoque = YES;
            grandRoque = NO;
         }
         //else if (aiMove.isCastling && aiMove.fromSquare == 4 && aiMove.toSquare == 2) {
         else if (aiMove.isCastling && aiMove.start.x == 4 && aiMove.dest.x == 2) {
            petitRoque = NO;
            grandRoque = YES;
         }
      //}
      /* else if (sideJoueur == sideBlack) {
         //if (aiMove.isCastling && aiMove.fromSquare == 60 && aiMove.toSquare == 62) {
         if (aiMove.isCastling && aiMove.fromSquare == 60 && aiMove.toSquare == 62) {
            petitRoque = YES;
            grandRoque = NO;
         }
         //else if (aiMove.isCastling && aiMove.fromSquare == 60 && aiMove.toSquare == 58) {
         else if (aiMove.isCastling && aiMove.fromSquare == 60 && aiMove.toSquare == 58) {
            petitRoque = NO;
            grandRoque = YES;
         }
      } */
      // Fin de gestion des indicateurs
      
      /* Sauvegarde des indicateurs de roque car RAZ plus loin par 'TestEchecFavSide' (???)
      avant de pouvoir les exploiter dans 'ConvertEnStringMove' */
      BOOL roque = petitRoque;
      BOOL ROQUE = grandRoque;
      BOOL ENPASS = enPassant;
      
      /* AJOUT DU COUP IA À LA LISTE DE CEUX DÉJÀ JOUÉS
      EXTRACTION ET TRANSFORMATION de la chaine contenue dans 'move' en notation plus standard */
      
      /* Récup info d'une mise en échec éventuelle et de Prise e.p. pour renseigner 'ConvertEnStringMove'
      Bizarrement 'TestEchecForSide' RAZ les indic de Roque et de Prise e.p., d'où la sauvegarde ci-avant */
      NSString * strEchec = [maMinimax TestEchecFavSide:sideCourant Board:liveBoard];
      
      // Restauration des indicateurs de roque pour utilisation dans 'ConvertEnStringMove'
      petitRoque = roque;
      grandRoque = ROQUE;
      enPassant = ENPASS;
      
      // REVOIR le @"" passé en PromPion ???!!! compte tenu de la gestion par l'IA de sa propre promotion
      NSMutableString* bestMoveIA = [MoveToStr ConvertEnStringMove:aiMove  PromPion:@""
                                                             StrEchec:strEchec   Board:savedBoard];
      
      [MoveToStr MettreEnFormeChaine:bestMoveIA Protagoniste:@"IA"];
      
      
      // MISE À JOUR 'STATUS BAR' HORS EVAL ET TRAIT
      [self MajStatusBarViaMove:aiMove PrecBoard:savedBoard StrCheck:strEchec];
      
      // ON MET FINALEMENT À JOUR L'AFFICHAGE POUR VALORISER LE MOVE IA QUI VIENT D'ÊTRE RÉALISÉ
      liveEvalWhitePOV = [maMinimax EvalBoardForSide:sideWhite board:liveBoard]; // Recalcul de EvalBoard, base liveBoard
      liveStrEvalBoard = [ChessView VisualIndicator:liveEvalWhitePOV];
      monConnecteur.lblEvalBoard.cell.title = liveStrEvalBoard;
      NSLog(@"🌤️ Eval coup IA     => EvalWhitePOV : %d, Str%@", liveEvalWhitePOV, liveStrEvalBoard);
      NSLog(@"---------------------------------------------------------\n");
      
      // L'IA ayant joué on inverse sideCourant
      sideCourant = (sideCourant == sideWhite) ? sideBlack : sideWhite;
      monConnecteur.lblTrait.cell.stringValue =
      (sideCourant == sideWhite)? @"Trait : Blancs": @"Trait : Noirs";
      
      
      // Test si le coup IA met en échec ou Pat ou Mat le Joueur et message ad-hoc
      if ([maMinimax IsKingInCheck:sideJoueur board:liveBoard]){
         // Message Echec
         [monConnecteur AlertMsgEchecSide:sideJoueur];
         // Vérif si Mat /Pat
         NSSet *movesPossibles = [maMinimax PossibleMovesForSide:sideJoueur board:liveBoard];
         if (movesPossibles.count == 0) {
            [monConnecteur AlertMsgPatMatSide:sideJoueur onBoard:liveBoard];
         }
      }
      
      // Activer la surbrillance du aiMove
      [monConnecteur.maChessView highlightIaSquareStart:aiMove.start dest:aiMove.dest];
      
      // Désactiver automatiquement la surbrillance après 2 secondes
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
                     dispatch_get_main_queue(), ^{
         [monConnecteur.maChessView clearIaHighlight];
      });
      
      // Mise à jour de la Vue dans le thread ppal si on n'y est pas déjà le cas
      dispatch_async(dispatch_get_main_queue(), ^{
         self.needsDisplay = YES;
      });
      
   } // !MakeComputerMove


   // ==================================================================================================
   // Méthode d'instance
   // Création d'une méthode Joueur symétrique à celle déjà existante pour réaliser le move de l'IA
   // L'idée première est d'homogénéiser la structure du code et d'en simplifier la lecture...
   -(void) MakeJoueurMoveVersDest:(Pos *) dest
   {
      /* Le paramètre attendu par la méthode est la case sélectionnée par le second clic
      Elle a été controlée comme appartenant ou non aux déplacements autorisés
      Si OK on peut alors préparer et réaliser le 'Move' Joueur */
      Move *moveJoueur = [liveBoard buildMoveFrom:selTile to:dest board:liveBoard];
      
      #ifdef DEBUG_ZOBRIST
         NSLog(@"🎮 Coup joueur construit: %@ (castling=%d, EP=%d, capture=%d, promo=%d)",
               moveJoueur,
               moveJoueur.isCastling,
               moveJoueur.isEnPassant,
               moveJoueur.isCapture,
               moveJoueur.isPromotion);
         
         uint64_t hashAvant = liveBoard->zobristKey;
         uint64_t recalcAvant = recomputeZobrist(liveBoard);
         NSLog(@"🎮 AVANT makeMove: hash=%llx, recalc=%llx", hashAvant, recalcAvant);
      #endif
      
      // ✨ Si c'est une promotion, demander le type
      PieceType chosenType = Dame; // Valeur par défaut
      if (moveJoueur.isPromotion) {
         chosenType = [liveBoard SelectPromoPionForSide:moveJoueur.movingPiece.side];
         moveJoueur.promotionType = chosenType;
         
         NSLog(@"🎯 Joueur promeut en %@",
               @[@"?", @"Pion", @"Cavalier", @"Fou", @"Tour", @"Dame", @"Roi"][chosenType]);
      }
      
      ChessBoard* savedBoard = liveBoard.copy;

      // Sauvegarde de l'état avant ce coup réel, pour une éventuelle annulation
      [liveBoard saveUndoState];
      
      /* RÉALISATION EFFECTIVE DU MOVE  ----  Il ne s'agit pas ici d'un "move de test" défait plus tard
      par un 'unmakeMove'. On utilise donc un Cast forcé vers un 'void', car un 'MoveState' retourné ne
      serait pas utilisé par un unmakeMove à suivre, ce qui créerait une alerte du compilateur.      */
      // MoveState st = [liveBoard makeMove:moveJoueur];
      (void)[liveBoard makeMove:moveJoueur];
      
      #ifdef DEBUG_ZOBRIST
         uint64_t hashApres = liveBoard->zobristKey;
         uint64_t recalcApres = recomputeZobrist(liveBoard);
         NSLog(@"🎮 APRÈS makeMove: hash=%llx, recalc=%llx", hashApres, recalcApres);
         if (hashApres != recalcApres) {
            NSLog(@"❌ Le coup joueur a corrompu le Zobrist !");
         }
      #endif
      
      // Alimenter les tableaux des pièces prises
      if (moveJoueur.isCapture && moveJoueur.capturedPiece) {
          if (moveJoueur.capturedPiece.side == sideBlack) {
              [monConnecteur.maChessView.capturedByWhite
                  addObject:@(moveJoueur.capturedPiece.type)];
          } else {
              [monConnecteur.maChessView.capturedByBlack
                  addObject:@(moveJoueur.capturedPiece.type)];
          }
      }
      
      // REPRISE DU PROJET
      // Mise à jour de l'historique avec le coup Joueur
      [maMinimax recordMoveInGameHistory:liveBoard->zobristKey];
      [liveBoard VerifierTripleRepetition];
      
      // Gestion des indicateurs d'affichage du Roque dans la liste des coups joués
      petitRoque = NO;
      grandRoque = NO;
      //if (sideJoueur == sideWhite) {
         //if (moveJoueur.isCastling && moveJoueur.fromSquare == 4 && moveJoueur.toSquare == 6) {
         if (moveJoueur.isCastling && moveJoueur.start.x == 4 && moveJoueur.dest.x == 6) {
            petitRoque = YES;
            grandRoque = NO;
         }
         //else if (moveJoueur.isCastling && moveJoueur.fromSquare == 4 && moveJoueur.toSquare == 2) {
         else if (moveJoueur.isCastling && moveJoueur.start.x == 4 && moveJoueur.dest.x == 2) {
            petitRoque = NO;
            grandRoque = YES;
         }
      //}
      /* else if (sideJoueur == sideBlack) {
         if (moveJoueur.isCastling && moveJoueur.fromSquare == 60 && moveJoueur.toSquare == 62) {
            petitRoque = YES;
            grandRoque = NO;
         }
         else if (moveJoueur.isCastling && moveJoueur.fromSquare == 60 && moveJoueur.toSquare == 58) {
            petitRoque = NO;
            grandRoque = YES;
         }
      } */
      // Fin de gestion des indicateurs
      
      /* Sauvegarde des indicateurs de Roque et de Prise e.p., car -bizarement- [Minimax TestEchecFavSide]
      les RAZ avant d'avoir pu les exploiter dans ConvertEnStringMove */
      BOOL roque = petitRoque;
      BOOL ROQUE = grandRoque;
      BOOL ENPASS = enPassant;
      
      /* AJOUT DU COUP JOUEUR À LA LISTE DE CEUX DÉJÀ JOUÉS
      EXTRACTION ET TRANSFORMATION de la chaine contenue dans 'move' en notation plus standard */
      
      // Récup de l'info sur une mise en échec éventuelle pour renseigner ensuite ConvertEnStringMove
      NSString *strEchecMat = [maMinimax TestEchecFavSide:sideCourant Board:liveBoard];
      
      // Restauration des indicateurs de Roque et de Prise e.p.
      petitRoque = roque;
      grandRoque = ROQUE;
      enPassant = ENPASS;
      
      
      // Transformation de la chaine du move
      // ✅ Afficher le symbole du type de promotion ('@"%c' pour char) au lieu du chiffre
      NSString *promPion = @"";
      if (moveJoueur.isPromotion) {
         char symbols[] = "?PCFTD";  // Pion, Cavalier, Fou, Tour, Dame
         promPion = [NSString stringWithFormat:@"%c", symbols[chosenType]];
      }
      
      
      NSMutableString* myMoveMCN = [MoveToStr ConvertEnStringMove:moveJoueur  PromPion:promPion
                                                         StrEchec:strEchecMat    Board:savedBoard];
      // Mise en forme de la chaine
      [MoveToStr MettreEnFormeChaine:myMoveMCN Protagoniste:@"J"];
      
      
      // MISE À JOUR 'STATUS BAR' HORS EVAL ET TRAIT
      [self MajStatusBarViaMove:moveJoueur PrecBoard:savedBoard StrCheck:strEchecMat];
      
      // Joueur ayant joué, on inverse sideCourant avant de sortir de la méthode et de passer la main à l'IA
      sideCourant = (sideCourant == sideWhite) ? sideBlack : sideWhite;
      monConnecteur.lblTrait.cell.stringValue = (sideCourant == sideWhite)? @"Trait : Blancs": @"Trait : Noirs";
      
      // Test si le coup IA met en échec ou Pat ou Mat le Joueur et message ad-hoc
      if ([maMinimax IsKingInCheck:sideIA board:liveBoard]){
         // Message Echec
         [monConnecteur AlertMsgEchecSide:sideIA];
         // Vérification si Mat /Pat
         NSSet *movesPossibles = [maMinimax PossibleMovesForSide:sideIA board:liveBoard];
         if (movesPossibles.count == 0) {
            [monConnecteur AlertMsgPatMatSide:sideIA onBoard:liveBoard];
         }
      }
      
      // Affichage du coup joueur en Log
      if (sideIA==sideBlack) {
         NSLog(@"👩‍🦰 Coup n°%d Joueur : %@",liveBoard->nbEntiers, moveJoueur);
      }
      else {
         NSLog(@"👩‍🦰 Coup n°%d Joueur : %@",liveBoard->nbEntiers-1, [Move opMove:moveJoueur]);
      }
      
      // Mise à jour de la Vue dans le thread ppal si on n'y est pas déjà
      dispatch_async(dispatch_get_main_queue(), ^{
         self.needsDisplay = YES;
      });
      
   } // !MakeJoueurMoveVersDest


   // ==================================================================================================
   // REALISATION DES DEPLACEMENTS CALCULÉS PAR L'IA  -  Méthode, directement dérivée de 'MakeComputerMove'
   // permettant à l'IA de jouer des deux côtés alternativement, et de tester le 'moteur' dans son ensemble
   -(void)MakeIAMoveForSide:(Side)side Board:(ChessBoard *)board
   {
      sideCourant = side; // affect nécessaire car MakeIAMoveFS peut être appelée à tout moment de la partie
      Move *aiMove = [maMinimax BestMoveForSide:side Board:board];
      ChessBoard* savedBoard = board.copy; // Sauvegardé pour usage dans 'ConvertEnStringMove' avt le move

      // Sauvegarde de l'état avant ce coup réel, pour une éventuelle annulation
      [board saveUndoState];
      
      /* RÉALISATION EFFECTIVE DU MOVE  ----  Il ne s'agit pas ici d'un "move de test" défait plus tard
      par un 'unmakeMove'. On utilise donc un Cast forcé vers un 'void', car un 'MoveState' retourné ne
      serait pas utilisé par un unmakeMove à suivre, ce qui créerait une alerte du compilateur.      */
      // MoveState st = [board makeMove:aiMove];
      (void)[board makeMove:aiMove];
      
      // Alimenter les tableaux des pièces prises
      if (aiMove.isCapture && aiMove.capturedPiece) {
          if (aiMove.capturedPiece.side == sideBlack) {
              [monConnecteur.maChessView.capturedByWhite
                  addObject:@(aiMove.capturedPiece.type)];
          } else {
              [monConnecteur.maChessView.capturedByBlack
                  addObject:@(aiMove.capturedPiece.type)];
          }
      }
      
      // REPRISE DU PROJET
      // Mise à jour de l'historique avec le coup AI
      [maMinimax recordMoveInGameHistory:board->zobristKey];
      [board VerifierTripleRepetition];
      
      /* Sauvegarde des indicateurs de roque et de prise e.p. car RAZ plus loin par 'TestEchecFavSide' (???)
      avant de pouvoir les exploiter dans 'ConvertEnStringMove'
      NOTER : c'est 'PerformMove' qui positionne les indicateurs de roque*/
      BOOL roque = petitRoque;
      BOOL ROQUE = grandRoque;
      BOOL ENPASS = enPassant;
      
      /* AJOUT DU COUP IA À LA LISTE DE CEUX DÉJÀ JOUÉS
      EXTRACTION ET TRANSFORMATION de la chaine contenue dans 'move' en notation plus standard */
      
      /* Récup info d'une mise en échec éventuelle et de Prise e.p. pour renseigner 'ConvertEnStringMove'
      Bizarrement 'TestEchecForSide' RAZ les indic de Roque et de Prise e.p., d'où la sauvegarde ci-avant */
      NSString *strEchec = [maMinimax TestEchecFavSide:side Board:board];
      
      NSLog(@"\nLe Move effectué par les %@ est : %@", (sideCourant == 2)? @"Blancs":@"Noirs ", aiMove);
      if (![strEchec isEqual:@""]) NSLog(@"\n La chaine d'échec est : '%@'", strEchec);
      
      // Restauration des indicateurs de roque pour utilisation dans 'ConvertEnStringMove'
      petitRoque = roque;
      grandRoque = ROQUE;
      enPassant = ENPASS;
      
      // REVOIR LE @"" PASSÉ À PROMPION ???!!! CPTE TENU DE LA GESTION PAR L'IA DE SES PROPRES PROMOTIONS
      NSMutableString* bestMoveIA = [MoveToStr ConvertEnStringMove:aiMove    PromPion:@""
                                                             StrEchec:strEchec     Board:savedBoard];
      
      [MoveToStr MettreEnFormeChaine:bestMoveIA Protagoniste:(side == sideWhite)? @"B":@"N"];
      
      
      // MISE À JOUR 'STATUS BAR' HORS EVAL ET TRAIT
      [self MajStatusBarViaMove:aiMove PrecBoard:savedBoard StrCheck:strEchec];
      
      
      // REVOIR MISE À JOUR DE L'AFFICHAGE DE L'ÉVAL
      NSLog(@"EvalWhitePOV = %d, Indicator = %@", evalWhitePOV, [ChessView VisualIndicator:evalWhitePOV]);
      monConnecteur.lblEvalBoard.cell.title = [ChessView VisualIndicator:evalWhitePOV];
      
      
      // L'IA ayant joué on inverse sideCourant
      //sideCourant = (sideIA == sideWhite) ? sideBlack : sideWhite;
      sideCourant = (sideCourant == sideWhite) ? sideBlack : sideWhite;
      monConnecteur.lblTrait.cell.stringValue = (sideCourant == sideWhite)? @"Trait : Blancs": @"Trait : Noirs";
      
      
      // Test si le coup IA met en échec ou Pat ou Mat le Joueur et message ad-hoc
      Side otherSide = (side == sideWhite)? sideBlack : sideWhite;
      if ([maMinimax IsKingInCheck:otherSide board:liveBoard]){
         // Message Echec
         [monConnecteur AlertMsgEchecSide:otherSide];
         NSSet *movesPossibles = [maMinimax PossibleMovesForSide:otherSide board:liveBoard];
         if (movesPossibles.count == 0) {
            [monConnecteur AlertMsgPatMatSide:otherSide onBoard:liveBoard];
         }
      }
      
      // Activer la surbrillance du aiMove
      [monConnecteur.maChessView highlightIaSquareStart:aiMove.start dest:aiMove.dest];
      
      // Désactiver automatiquement la surbrillance après 2 secondes
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
                     dispatch_get_main_queue(), ^{
         [monConnecteur.maChessView clearIaHighlight];
      });
      
      self.needsDisplay = YES; // MàJ affichage board
      
   } // !MakeIAMoveForSide


   // ==================================================================================================
   // Méthode d'instance mettant à jour la majorité des champs de la 'Barre d'état'
   // lblTrait et lblInfo font l'objet d'un traitement spécifique hors de la présent méthode
   -(void) MajStatusBarViaMove:(Move *)move PrecBoard:(ChessBoard *)precBoard StrCheck:(NSString *)strCheck {
      
      /* lblTrait */
      //monConnecteur.lblTrait.cell.stringValue = (sideCourant==sideWhite)? @"Trait : Blancs": @"Trait : Noirs";
      
      /* lblRoque : déterminé par Méthode ad-hoc */
      [liveBoard CalculerStrRoque];
      monConnecteur.lblRoque.cell.stringValue = [NSString stringWithFormat:@"Roque : %@", liveBoard->strRoque];
      
      /* lblCibleEP : déterminé par Méthode ad-hoc */
      [liveBoard DeterminerCibleEP:move];
      monConnecteur.lblCibleEP.cell.stringValue = [NSString stringWithFormat:@"Cible EP : %@", liveBoard->strCibleEP];
      
      /* lbl50Coups : déterminé par Méthode ad-hoc */
      [precBoard CompterDemiCoups:move];
      monConnecteur.lbl50Coups.cell.stringValue = [NSString stringWithFormat:@"50 demis : %d", liveBoard->nbDemis];
      if (liveBoard->nbDemis == 50) [liveBoard ProposerNulle50Coups]; //appel règle des 50 coups si nécessaire
      
      /* lblCoup : incrémenté dès que c'est aux Noirs de jouer */
      if (sideCourant == sideBlack) liveBoard->nbEntiers ++;
      monConnecteur.lblNumCoup.cell.stringValue = [NSString stringWithFormat:@"n° coup : %d", liveBoard->nbEntiers];
      
      /* lblEchec : déterminé ci-dessous */
      if ([strCheck isEqual:@"Echec"]) {
         if (checkCount >1) monConnecteur.lblEchec.cell.stringValue = @"Échec : ++";
         else               monConnecteur.lblEchec.cell.stringValue = @"Échec : +";
      }
      else                  monConnecteur.lblEchec.cell.stringValue = @"Échec :";
      
      /* lblInfo est traité ailleurs, et hors des seuls cas des moves exécutés, puisqu'il
      s'agit davantage de renseigner l'utilisateur sur le déroulement de la partie.    */
      
   } // !MajStatusBarViaMove


   // ==================================================================================================
   // MÉTHODE D'INSTANCE GÉNÉRÉE À LA CREATION DE CHESSVIEW (CODE ET OBJET DE L'UI) QUI DÉRIVE DE NSVIEW
   // C'EST DONC LÀ QU'ON PLACE LE CODE DE TOUT CE QUI DÉFINIT NOTRE CUSTOM NSVIEW
   // La méthode est appelée automatiquement dès que la vue nécessite d'être dessinée ou mise à jour
   // On y a judicieusement inséré la méthode 'drawBoard' qui définit le dessin de l'échiquier
   // On note au passage que 'drawRect' est une méthode d'instance de NSView, dont dérive ChessView.
   // Quant à 'dirtyRect' il désigne la partie 'sale' du rectangle, càd celle nécessitant une mise à jour.
   -(void)drawRect:(NSRect)dirtyRect
   {
      /* Corps de la méthode à compléter par notre propre code ci-dessous */
      [[NSGraphicsContext currentContext] setImageInterpolation:NSImageInterpolationNone];
      [self drawBoard];
   }


   // ==================================================================================================
   // Méthode pour détermination d'une NSString pour l'affichage de l'évaluation
   +(NSString *)VisualIndicator:(int)evalWhitePOV
   {
      // Convertir en pions, arrondis au dixième le plus proche
      float pawns = round(evalWhitePOV/10.0)/10.0;
      
      /* // Limiter entre -5 et +5
      if (roundedPawns > 5) roundedPawns = 5;
      if (roundedPawns < -5) roundedPawns = -5; */
      
      // Préparation de la NSString d'affichage
      NSString *evalString;
      if (pawns > 0)    evalString = [NSString stringWithFormat:@"Eval : +%.1f", pawns];
      else              evalString = [NSString stringWithFormat:@"Eval : %.1f", pawns];
      
      /* Version graphique de l'indicateur, en suspens pour l'instant
      // Construire la barre
      NSMutableString *visual = [NSMutableString string];
      if (roundedPawns >= 0) {
         // Avantage Blancs : remplir de gauche
         for (int i = 0; i < 5; i++) {
            [visual appendString:(i < roundedPawns) ? @"●" : @"○"];
         }
         // Partie droite vide
         [visual appendString:@"○○○○○"];
      } else {
         // Avantage Noirs : partie gauche vide
         [visual appendString:@"○○○○○"];
         // Remplir de droite
         int filledRight = -roundedPawns;  // Convertir en positif
         for (int i = 0; i < 5; i++) {
            [visual appendString:(i < filledRight) ? @"●" : @"○"];
         }
      }
      Fin de version en suspens ---------------------------------- */
      
      return evalString;
   }

   
   // ==================================================================================================
   // Méthodes de retournement des coordonnées pour l'UI
   -(int)engineXFromUIX:(int)x {
       return uiFlipped ? 7 - x : x;
   }

   -(int)engineYFromUIY:(int)y {
       return uiFlipped ? 7 - y : y;
   }

   // ==================================================================================================
   // Méthodes UI définissant la surbrillance du Hint
   // Activer la surbrillance
   -(void)highlightHintSquareStart:(Pos *)start dest:(Pos *)dest {
       hintStartSquare = start;
       hintDestSquare  = dest;
       
       // Forcer le redessin de la vue
       [self setNeedsDisplay:YES];
   }

   // Désactiver la surbrillance
   -(void)clearHintHighlight {
       hintStartSquare = nil;
       hintDestSquare  = nil;
       [self setNeedsDisplay:YES];
   }


   // ==================================================================================================
   // Méthodes UI définissant la surbrillance du move IA
   // Activer la surbrillance
   -(void)highlightIaSquareStart:(Pos *)start dest:(Pos *)dest {
      
      // Si les Noirs sont en bas il faut 'allumer' les cases opposées à start et dest
      // car l'opposition des coordonnées moteur/UI n'est pas géré ailleurs
      if (sideJoueur == sideBlack) {
         IaStartSquare = [Pos posWithX:7-start.x y:7-start.y];
         IaDestSquare  = [Pos posWithX:7-dest.x  y:7-dest.y];
      } else {
         IaStartSquare = start;
         IaDestSquare  = dest;
      }
      
      // Forcer le redessin de la vue
      [self setNeedsDisplay:YES];
      
   }

   // Désactiver la surbrillance
   -(void)clearIaHighlight {
       IaStartSquare = nil;
       IaDestSquare  = nil;
       [self setNeedsDisplay:YES];
   }

   
   // ==================================================================================================
   // Méthode helper pour calculer le rectangle d'une case
   -(CGRect)rectForSquareAtX:(int)x Y:(int)y {
      CGFloat tileSize = self.bounds.size.width / 8.0;
      CGFloat drawX;
      CGFloat drawY;
      
      // Pas de retournement Joueur Blancs ou Noirs à faire ici,
      // l'ajustement nécessaire est réalisé dans 'onHint...'
      drawX = x * tileSize;
      drawY = y * tileSize;
      
      return CGRectMake(drawX, drawY, tileSize, tileSize);
   }


@end

