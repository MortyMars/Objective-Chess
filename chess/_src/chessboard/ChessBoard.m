// ChessBoard.m
// chess
// Initial code by Andrew Wang on 15/07/2013
// Refactoring by MortyMars early 2026


// CLASSE DE DÉFINITION DE L'ÉCHIQUIER EN TERMES DE DONNÉES (couleur, nature, position des pièces...)
// par opposition à la classe ChessView qui traite la représentation graphique du 'board'

#import "ChessBoard.h"
#import "ChessBoard+MakeMoves.h"
#import "ChessConfig.h"
#import "Zobrist.h"

#import <stdint.h>
#import <stdlib.h>


BOOL kVerboseMoveDebug = YES; // déclaré dans Util.h


@interface ChessBoard ()
   -(void)restoreUndoState:(NSDictionary *)snapshot;
@end


@implementation ChessBoard

   @synthesize lastMove; // pour accéder à lastMove hors de sa classe

   // ==================================================================================================
   // Méthode d'instance initialisant un chessBoard
   -(id)init
   {
      if (self=[super init]) {

         /* INITIALISATION DES VARIABLES D'INSTANCE : c'est dans une méthode 'init' qu'il faut faire les
          initialisations des variables dont on désire fixer une valeur initiale autre que '0/NULL/nil' */
         strRoque    = @"KQkq";  // dans l'ordre de phrase FEN
         strCibleEP  = @"-";
         nbDemis     = 0;
         //nbDemis     = 49; // pour tester NSAlert50coups
         nbEntiers   = 1;

         // 🔴 Init pour Zobrist et état du jeu
         sideToMove = sideWhite;      // Les Blancs commencent toujours
         castlingRights = 0b1111;     // qkQK dans l'ordre des bits poids fort vers faible
          enPassantFile = -1;          // Pas d'EP en début de partie
          zobristKey = 0;              // Sera recalculé après SetupPieces

          // Aucun roi connu tant que le plateau n'est pas construit.
          for (int s = 0; s < 3; s++) {
             kingX[s] = -1;
             kingY[s] = -1;
          }

          _undoStack = [NSMutableArray array];

          _buttonAuto.title = @"AUTO";

       }
      return self;
   }


   // ==================================================================================================
   // Méthode d'instance lançant une nouvelle partie, le JOUEUR choisissant LES BLANCS
   - (IBAction)NewPartieJoueurBlancs:(id)sender {

      // Effacement d'un éventuel précédent board déjà construit
      for (int x=0; x < 8; x ++) {
         self->pieceCase[x][0] = nil;   // effacement rangée 0
         self->pieceCase[x][1] = nil;   // effacement rangée 1
         self->pieceCase[x][2] = nil;   // effacement rangée 2
         self->pieceCase[x][3] = nil;   // effacement rangée 3
         self->pieceCase[x][4] = nil;   // effacement rangée 4
         self->pieceCase[x][5] = nil;   // effacement rangée 5
         self->pieceCase[x][6] = nil;   // effacement rangée 6
         self->pieceCase[x][7] = nil;   // effacement rangée 7
      }

      // Effacement des vignettes des pièces capturées
      [monConnecteur.maChessView.capturedByWhite removeAllObjects];
      [monConnecteur.maChessView.capturedByBlack removeAllObjects];

      // Ajouts pour séparation UI / moteur
      sideJoueur = sideWhite;
      sideIA     = sideBlack;
      monConnecteur.maChessView.uiFlipped  = NO;

      // RAZ side Courant car nouvelle partie
      sideCourant = sideWhite;

      // RAZ indicateurs
      nbDemis   = 0;
      nbEntiers = 1;
      lastMove  = nil;

      // Réinitialisation de la liste des coups
      stringCoupsPartie = @"";
      numCoup = 1; // Le n°1 sera affiché avec le premier coup Blancs
      [monConnecteur MaJtxtListeCoupsPartie];

      // Nouvelle partie : aucune annulation possible pour l'instant
      [self resetUndoHistory];

      // Définition Couleurs Joueur et IA et MàJ repères de cases
      // sideJoueur = sideWhite;    sideIA = sideBlack;
      [monConnecteur MajReperesCases];

      // Les pièces sont créées sur le board, les BLANCS en BAS
      [self SetupPieces];
      NSLog(@"a1 = %@", pieceCase[0][0]);
      NSLog(@"h8 = %@", pieceCase[7][7]);

      /* Initialisation de la clé Zobrist -----------------------------------*/
      self->zobristKey = 0;

      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            Piece *p = self->pieceCase[x][y];
            if (p) {
               int sq = y * 8 + x;
               self->zobristKey ^= zobristPiece[p.side][p.type][sq];
            }
         }
      }

      self->zobristKey ^= zobristCastle[self->castlingRights];

      if (self->enPassantFile != -1)
         self->zobristKey ^= zobristEnPassant[self->enPassantFile];

      if (self->sideToMove == sideBlack)
         self->zobristKey ^= zobristSide;
      /* Fin d'initialisation de la clé Zobrist -----------------------------*/



      // Chargement du board dans la vue active et rafraichissement
      monConnecteur.maChessView->liveBoard = self;
      monConnecteur.maChessView.needsDisplay = YES;

      // Activation du menu 'Poursuivre avec ...' pour permettre un changement de côté
      monConnecteur.menuPoursuivre.title = @"Poursuivre avec les Noirs";
      monConnecteur.menuPoursuivre.enabled = YES;

      // Déclarer la partie lancée (pour bouton 'hint' de l'interface)
      partieLancee = YES;

      // DEBUG *********** Test d'involution ************ DEBUG
      engineIsBusy = YES;
      TestInvolution();
      engineIsBusy = NO;

      // RAZ de l'historique de partie, en y intégrant la position initiale
      [maMinimax resetGameHistoryWithPosition:self->zobristKey];

   }


   // ==================================================================================================
   // Méthode d'instance lançant une nouvelle partie, le JOUEUR choisissant LES NOIRS
   - (IBAction)NewPartieJoueurNoirs:(id)sender {

      // Effacement d'un éventuel précédent board déjà construit
      for (int x=0; x < 8; x ++) {
         self->pieceCase[x][0] = nil;   // effacement rangée 0
         self->pieceCase[x][1] = nil;   // ...
         self->pieceCase[x][2] = nil;
         self->pieceCase[x][3] = nil;
         self->pieceCase[x][4] = nil;
         self->pieceCase[x][5] = nil;
         self->pieceCase[x][6] = nil;
         self->pieceCase[x][7] = nil;
      }

      // Effacement des vignettes des pièces capturées
      [monConnecteur.maChessView.capturedByWhite removeAllObjects];
      [monConnecteur.maChessView.capturedByBlack removeAllObjects];

      // Ajouts pour séparation UI / moteur
      sideJoueur = sideBlack;
      sideIA     = sideWhite;
      monConnecteur.maChessView.uiFlipped  = YES;

      // RAZ sideCourant car new partie
      sideCourant = sideWhite;

      // RAZ indicateurs
      nbDemis   = 0;
      nbEntiers = 1;
      lastMove  = nil;

      // Réinitialisation de la liste des coups
      stringCoupsPartie = @"";
      numCoup = 1; // Le n°1 sera affiché avec le premier coup Blancs
      [monConnecteur MaJtxtListeCoupsPartie];

      // Nouvelle partie : aucune annulation possible pour l'instant
      [self resetUndoHistory];

      // Définition Couleurs Joueur et IA et MàJ repères de cases
      // sideJoueur = sideBlack;    sideIA = sideWhite;
      [monConnecteur MajReperesCases];

      // Les pièces sont créées sur le board, les NOIRS en BAS
      [self SetupPieces];
      NSLog(@"a1 = %@", pieceCase[0][0]);
      NSLog(@"h8 = %@", pieceCase[7][7]);

      // 🔴 DEBUG : vérifier l'état AVANT initialisation Zobrist
      #ifdef DEBUG_ZOBRIST
         NSLog(@"🔵 AVANT init Zobrist:");
         NSLog(@"   self = %p", self);
         NSLog(@"   sideToMove = %d", self->sideToMove);
         NSLog(@"   castlingRights = %d", self->castlingRights);
         NSLog(@"   enPassantFile = %d", self->enPassantFile);
         NSLog(@"   zobristKey = %llx", self->zobristKey);
      #endif

      /* Initialisation de la clé Zobrist -----------------------------------*/
      self->zobristKey = 0;

      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            Piece *p = self->pieceCase[x][y];
            if (p) {
               int sq = y * 8 + x;
               self->zobristKey ^= zobristPiece[p.side][p.type][sq];
            }
         }
      }

      self->zobristKey ^= zobristCastle[self->castlingRights];

      if (self->enPassantFile != -1)
         self->zobristKey ^= zobristEnPassant[self->enPassantFile];

      if (self->sideToMove == sideBlack)
         self->zobristKey ^= zobristSide;

      #ifdef DEBUG_ZOBRIST
         NSLog(@"🔵 APRÈS init Zobrist:");
         NSLog(@"   zobristKey = %llx", self->zobristKey);
         uint64_t recalc = recomputeZobrist(self);
         NSLog(@"   recalculé  = %llx", recalc);
         if (self->zobristKey != recalc) {
            NSLog(@"❌ INIT ZOBRIST A ÉCHOUÉ !");
         }
      #endif
      /* Fin d'initialisation de la clé Zobrist -----------------------------*/

      // Chargement du board dans la vue active et rafraichissement
      monConnecteur.maChessView->liveBoard = self;
      monConnecteur.maChessView.needsDisplay = YES;

      // RAZ de l'historique de partie, en y intégrant la position initiale
      [maMinimax resetGameHistoryWithPosition:self->zobristKey];

      // 🔴 APRÈS INIT ZOBRIST, FORCER L'IA À JOUER LE PREMIER COUP !
      [self PremCoupAIBlancs];

      // Affichage du 1er coup de l'IA qui joue les BLANCS
      [monConnecteur InitialiseListeCoupsPartie:stringCoupsPartie];

      // Activation du menu 'Poursuivre avec ...' pour permettre un changement de côté
      monConnecteur.menuPoursuivre.title = @"Poursuivre avec les Blancs";
      monConnecteur.menuPoursuivre.enabled = YES;

      // Déclarer la partie lancée (pour bouton 'hint' de l'interface)
      partieLancee = YES;

   }


   // ==================================================================================================
   // IBAction vers Méthode retournant l'échiquier
   // Appelée via le menu 'Continuer avec les ...'
   - (IBAction)RetournerBoard:(id)sender {

      // ✅ PRINCIPE DE LA MÉTHODE :
      // On ne créera pas de nouveau board, il suffira d'inverser l'affichage et de changer les rôles

      ChessBoard *currentBoard = monConnecteur.maChessView->liveBoard;

      // Inverser l'affichage
      monConnecteur.maChessView.uiFlipped = !monConnecteur.maChessView.uiFlipped;

      // Inverser les rôles
      if (sideJoueur == sideWhite) {
         sideJoueur = sideBlack;
         sideIA = sideWhite;

         // L'IA (les Blancs) joue immédiatement
         [monConnecteur.maChessView MakeIAMoveForSide:sideWhite Board:currentBoard];
         sideCourant = sideBlack;
      }
      else {
         sideJoueur = sideWhite;
         sideIA = sideBlack;

         // L'IA (les Noirs) joue immédiatement
         [monConnecteur.maChessView MakeIAMoveForSide:sideBlack Board:currentBoard];
         sideCourant = sideWhite;
      }

      // MàJ affichage
      monConnecteur.maChessView.needsDisplay = YES;
      [monConnecteur MajReperesCases];

      // MàJ status bar (board inchangé)
      monConnecteur.lblRoque.cell.stringValue   = [NSString stringWithFormat:@"Roque : %@", currentBoard->strRoque];
      monConnecteur.lblCibleEP.cell.stringValue = [NSString stringWithFormat:@"Cible e.p. : %@", currentBoard->strCibleEP];
      monConnecteur.lbl50Coups.cell.stringValue = [NSString stringWithFormat:@"50 demis : %d", currentBoard->nbDemis];
      monConnecteur.lblNumCoup.cell.stringValue = [NSString stringWithFormat:@"Coup n° : %d", currentBoard->nbEntiers];

      // MàJ menu
      if ([monConnecteur.menuPoursuivre.title isEqual:@"Poursuivre avec les Blancs"])
         monConnecteur.menuPoursuivre.title = @"Poursuivre avec les Noirs";
      else
         monConnecteur.menuPoursuivre.title = @"Poursuivre avec les Blancs";
   }


   // ==================================================================================================
   // INITIALISATION DES PIECES SUR L'ECHIQUIER (AFFECTATION DE LEUR POSITION EN DEBUT DE PARTIE)
   // Cette METHODE est appelée dans ChessView.m
   -(void)SetupPieces
   {
      /* On est dans le périmètre moteur, les coordonnées x et y doivent
      respecter le caractère canonique du repère (0, x, y) de référence.
      Dans ce contexte, les Blancs -vus du moteur- sont en bas, TOUJOURS */
      pieceCase[0][0] = [[Piece alloc] initWithType:Tour side:sideWhite];
      pieceCase[1][0] = [[Piece alloc] initWithType:Cava side:sideWhite];
      pieceCase[2][0] = [[Piece alloc] initWithType:Fou  side:sideWhite];
      pieceCase[3][0] = [[Piece alloc] initWithType:Dame side:sideWhite];
      pieceCase[4][0] = [[Piece alloc] initWithType:Roi  side:sideWhite];
      pieceCase[5][0] = [[Piece alloc] initWithType:Fou  side:sideWhite];
      pieceCase[6][0] = [[Piece alloc] initWithType:Cava side:sideWhite];
      pieceCase[7][0] = [[Piece alloc] initWithType:Tour side:sideWhite];

      for (int x = 0; x < 8; x++) {
         pieceCase[x][1] = [[Piece alloc] initWithType:Pion side:sideWhite];
         pieceCase[x][6] = [[Piece alloc] initWithType:Pion side:sideBlack];
         pieceCase[x][7] = [[Piece alloc] initWithType:pieceCase[x][0].type side:sideBlack];
      }

      /* Remise à zéro de l'état moteur lors d'une nouvelle partie.
      Cela évite notamment qu'un trait aux Noirs ou une cible e.p. de la partie
      précédente "contamine" la nouvelle position. */
      sideToMove      = sideWhite;
      castlingRights  = 0b1111;
      enPassantFile   = -1;
      nbDemis         = 0;
      nbEntiers       = 1;
      lastMove        = nil;
      strRoque        = @"KQkq";
      strCibleEP      = @"-";

      // La clé Zobrist doit correspondre exactement au plateau qui vient d'être créé.
      [self recomputeZobristKey];
      [self recomputeKingSquares];
   }


   // ==================================================================================================
   // Méthode d'instance - Jouant le role d'accesseur à pieceCase
   // Retourne la pièce positionnée en (x,y)
   -(Piece *)piece_colX:(int)x rangY:(int)y
   {
      if (x < 0 || y < 0 || x > 7 || y > 7) return nil;
      return pieceCase[x][y];
   }


   // ==================================================================================================
   // Méthode d'instance
   // retourne la pièce positionnée en 'pos'
   -(Piece *)pieceAtPos:(Pos *)pos
   {
      if (!pos) return nil;

      // garde ultra-importante
      if (![pos isKindOfClass:[Pos class]]) return nil;

      int x = pos.x, y = pos.y;
      if (x < 0 || y < 0 || x > 7 || y > 7) return nil;

      return pieceCase[x][y];
   }


   // ==================================================================================================
   // Méthode d'instance
   -(void)PerformMove:(Move *)move
   {
      /* DÉPLACEMENT DE PIÈCES DANS LE CAS GÉNÉRAL
       NB: 'MovePieceDeStart' déplace la pièce sur le nouvel emplacement et la supprime de l'ancien */
      //Piece *piece = [self MovePieceDeStart:move.start ADest:move.dest];
      [self MovePieceDeStart:move.start ADest:move.dest];

      // === GESTION DU ROQUE (nouveau moteur) ===============================
      if (move.isCastling) {

         int y = move.dest.y;          // rangée du Roi
         int rookStartX, rookDestX;

         // Petit roque : Roi se déplace vers la droite (e → g)
         if (move.dest.x > move.start.x) {
            rookStartX = 7;   // tour h
            rookDestX  = 5;   // tour → f
         }
         // Grand roque : Roi se déplace vers la gauche (e → c)
         else {
            rookStartX = 0;   // tour a
            rookDestX  = 3;   // tour → d
         }

         [self MovePieceDeStart:[Pos posWithX:rookStartX y:y]
                          ADest:[Pos posWithX:rookDestX  y:y]];
      }

      // Sauvegarde du move comme étant le dernier du board
      self.lastMove = move;

   }


   // ==================================================================================================
   // Méthode d'instance
   -(Piece *)MovePieceDeStart:(Pos *)start ADest:(Pos *)dest
   {
      // move in board
      pieceCase[(int)dest.x][(int)dest.y] = pieceCase[(int)start.x][(int)start.y];

      Piece *piece = pieceCase[(int)dest.x][(int)dest.y];
      piece.numMoves++; // increment number of moves

      // effacement de la pièce de la case de départ
      pieceCase[(int)start.x][(int)start.y] = nil;

      return piece;
   }


   // ==================================================================================================
   // Méthode exigée par le Protocol NSCopying dont hérite la classe ChessBoard
   // Elle n'est pas directement appelée, mais est utilisée dès qu'on envoie un message copy sur un objet
   // ChessBoard
   -(id)copyWithZone:(NSZone *)zone
   {
      ChessBoard *newBoard = [[ChessBoard alloc] init];

      // ✅ LOG pour debug
      int piecesCopiees = 0;

      // Copie des pièces
      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            if (self->pieceCase[x][y]) {
               newBoard->pieceCase[x][y] = [self->pieceCase[x][y] copy];
               piecesCopiees++;
            } else {
               newBoard->pieceCase[x][y] = nil;
            }
         }
      }

      //NSLog(@"🔍 copyWithZone: %d pièces copiées", piecesCopiees);

      // 🔴 CRITIQUE : Copier TOUS les états !
      newBoard->sideToMove = self->sideToMove;
      newBoard->castlingRights = self->castlingRights;
      newBoard->enPassantFile = self->enPassantFile;
      newBoard->zobristKey = self->zobristKey;  // ← ESSENTIEL !

      // Copie du cache des rois (sinon la copie devrait le reconstruire).
      for (int s = 0; s < 3; s++) {
         newBoard->kingX[s] = self->kingX[s];
         newBoard->kingY[s] = self->kingY[s];
      }

      // Copier aussi les autres variables d'instance
      newBoard->strRoque = self->strRoque;
      newBoard->strCibleEP = self->strCibleEP;
      newBoard->nbDemis = self->nbDemis;
      newBoard->nbEntiers = self->nbEntiers;

      newBoard.lastMove = self.lastMove ? self.lastMove.copy : nil;

      return newBoard;
   }

   // ==================================================================================================
   // 'description' est une @property existante de la classe NSObject retournant une NSString
   // Dans le cas de notre programme elle est sollicitée implicitement lors d'un affichage console
   // Dans cette perspective elle est surdéfinie ci-dessous en Méthode d'instance permettant l'affichage
   // d'une situation de l'échiquier sous forme de matrice
   -(NSString *)description
   {
      NSString *matrice = @"";
      for (int y = 7; y >= 0; y--)    // Balayage des ordonnées
      {
         for (int x = 0; x < 8; x++)  // Balayage des abcisses
         {
            matrice = [matrice stringByAppendingFormat:@"%d ",pieceCase[x][y].type];
         }

         matrice = [matrice stringByAppendingString:@"\n"]; // ajout retour chariot en fin de rangée
      }
      return matrice;
   }


   // ==================================================================================================
   // Recalcule la clé Zobrist à partir de zéro.
   // On parcourt les 64 cases, puis on ajoute le trait, les droits de roque et
   // l'éventuelle cible de prise en passant. Cette méthode évite de dupliquer
   // ce calcul dans plusieurs classes (chargement FEN, nouvelle partie, etc.).
   -(void)recomputeZobristKey
   {
      uint64_t key = 0;

      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            Piece *p = pieceCase[x][y];
            if (p) {
               int sq = y * 8 + x;
               key ^= zobristPiece[p.side][p.type][sq];
            }
         }
      }

      key ^= zobristCastle[castlingRights];

      if (enPassantFile != -1) {
         key ^= zobristEnPassant[enPassantFile];
      }

      if (sideToMove == sideBlack) {
         key ^= zobristSide;
      }

      zobristKey = key;
   }


   // ==================================================================================================
   // Reconstruit le cache des rois. On balaye les 64 cases une seule fois.
   // Cette méthode est appelée après un chargement de FEN, une restauration
   // d'annulation, ou lorsque le cache est détecté incohérent.
   -(void)recomputeKingSquares
   {
      for (int s = 0; s < 3; s++) {
         kingX[s] = -1;
         kingY[s] = -1;
      }

      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            Piece *p = pieceCase[x][y];
            if (p && p.type == Roi && p.side >= sideBlack && p.side <= sideWhite) {
               kingX[p.side] = x;
               kingY[p.side] = y;
            }
         }
      }
   }


   // ==================================================================================================
   // Méthode appelée en fin d'initialisation du plateau quand l'IA a les blancs
   // LE TOUT PREMIER COUP DE LA PARTIE REVIENT À L'IA QUAND ELLE A LES BLANCS
   -(void)PremCoupAIBlancs
   {
      // Si on n'est pas en mode auto on ne fait pas jouer l'IA Blancs
      if (modeAuto == NO) return;

      /* self fait référence à l'objet ChessBoard qui appelle la méthode PremCoupAIBlancs
       calcul du meilleur 1er coup IA  */
      Move* firstAImove = [maMinimax BestMoveForSide:sideWhite Board:self];
      ChessBoard* boardAvantMove = self.copy;   // sauvegardé pour ConvertEnStringMove avant PerformMove

      // Sauvegarde de l'état avant ce coup réel, pour une éventuelle annulation
      [self saveUndoState];

      /* RÉALISATION EFFECTIVE DU MOVE  ----  Il ne s'agit pas ici d'un "move de test" défait plus tard
      par un 'unmakeMove'. On utilise donc un Cast forcé vers un 'void', car un 'MoveState' retourné ne
      serait pas utilisé par un unmakeMove à suivre, ce qui créerait une alerte du compilateur.      */
      // MoveState st = [self makeMove:firstAImove];
      (void)[self makeMove:firstAImove];

      /* CORRECTION : le premier coup de l'IA doit aussi entrer dans l'historique
      Zobrist de la partie réelle. Sinon, la détection de triple répétition
      démarre un demi-coup trop tard en ouverture. L'appel est identique à celui
      utilisé pour les coups normaux dans ChessView.m. */
      [maMinimax recordMoveInGameHistory:self->zobristKey];
      [self VerifierTripleRepetition];

      // Affichage du Best Move en Log
      NSLog(@"---------------------------------------------------------");
      NSLog(@"✅ Best Move : %@", [Move opMove:firstAImove]);

      // Affichage du move en Log : c'est le n°1 de lIA, et comme l'IA a les Noirs
      // il faut inverser la notation du coup effectué
      NSLog(@"🎲 Coup n°1 IA : %@", [Move opMove:firstAImove]);
      // NSLog(@"🌤️ Eval coup IA     => EvalWhitePOV : %d, Str%@", liveEvalWhitePOV, liveStrEvalBoard);
      NSLog(@"---------------------------------------------------------\n");

      /* Init de la liste des coups joués et traitement chaine du 1er coup, sachant qu'il ne peut y avoir
      à ce stade de la partie, de promotion de pion ou de position d'échec, d'où les paramètres fixés à @""
      Par ailleurs, inutile de gérer les infos de Roque car le premier coup ne peut consister à Roquer */

      NSMutableString* premMoveToStr = [MoveToStr ConvertEnStringMove:firstAImove
                                                             PromPion:@""
                                                             StrEchec:@""
                                                                Board:boardAvantMove];
      /* Edition  de la chaine 'stringCoupsPartie'
      RAZ de principe, avant affectation de la valeur souhaitée pour la chaine... */
      stringCoupsPartie = @"";
      /* ...puis ajout du 1er coup venant d'être réalisé par l'IA jouant les Blancs */
      stringCoupsPartie =[NSString stringWithFormat:@"%d.\tIA : %@", numCoup, premMoveToStr];
      numCoup = numCoup + 1;
      /* À ce stade on n'a fait que la mise à jour de la chaine de caractères,
      mais c'est AppDelegate qui s'occupe de son affichage dans le contrôle de l'IU */



      // Le premier coup étant achevé on inverse sideCourant
      sideCourant = sideBlack;

   } // !PremCoupAIBlancs


   // ============================================================================================
   // Méthode d'instance gérant le choix de promotion du joueur
   -(PieceType)SelectPromoPionForSide:(Side)side
   {
      NSString *msgTitre = (side == sideWhite)
      ? @"Pion Blanc éligible à promotion"
      : @"Pion Noir éligible à promotion";

      NSString *msgInfo = @"Choisissez la promotion souhaitée pour votre Pion...";

      NSAlert *promoPion = [[NSAlert alloc] init];
      [promoPion addButtonWithTitle:@"Dame"];
      [promoPion addButtonWithTitle:@"Tour"];
      [promoPion addButtonWithTitle:@"Fou"];
      [promoPion addButtonWithTitle:@"Cavalier"];
      [promoPion setMessageText:msgTitre];
      [promoPion setInformativeText:msgInfo];
      [promoPion setAlertStyle:NSAlertStyleInformational];

      NSModalResponse boutonChoisi = [promoPion runModal];

      switch (boutonChoisi) {
         case NSAlertFirstButtonReturn:  return Dame;
         case NSAlertSecondButtonReturn: return Tour;
         case NSAlertThirdButtonReturn:  return Fou;
         default:                        return Cava;
      }
   }


   // ==================================================================================================
   // Méthode permettant de déterminer la CHAINE affichant en barre d'état les possibilités de Roque
   // Les droits de Roque utilisés par le moteur sont déterminés par une autre méthode
   -(void) CalculerStrRoque {

      /* La situation du Roque est dépendante de 6 pièces : les 2 rois et les 4 tours...
      Il est donc nécessaire de vérifier que ces pièces sont présentes sur leur position d'origine
      et qu'elles n'ont pas bougé entretemps
      On passe par une String provisoire   */

      /* Si, dans la partie, strRoque est déjà positionnée sur '-' c'est que plus aucun roque n'est autorisé
      Pas la peine alors de rééxécuter la méthode à chaque move...   */
      if (!([monConnecteur.maChessView->liveBoard->strRoque isEqual:@"-"])) {

         NSString *strProvRoque = @"";

         //if (sideJoueur == sideWhite) {
         //if (!monConnecteur.maChessView.uiFlipped) {
         if (([self piece_colX:4 rangY:0].numMoves == 0) && ([self piece_colX:7 rangY:0].numMoves == 0) &&
             ([self piece_colX:4 rangY:0].type == Roi)   && ([self piece_colX:7 rangY:0].type == Tour))
            strProvRoque = [strProvRoque stringByAppendingString:@"K"];

         if (([self piece_colX:4 rangY:0].numMoves == 0) && ([self piece_colX:0 rangY:0].numMoves == 0) &&
             ([self piece_colX:4 rangY:0].type == Roi)   && ([self piece_colX:0 rangY:0].type == Tour))
            strProvRoque = [strProvRoque stringByAppendingString:@"Q"];

         if (([self piece_colX:4 rangY:7].numMoves == 0) && ([self piece_colX:7 rangY:7].numMoves == 0) &&
             ([self piece_colX:4 rangY:7].type == Roi)   && ([self piece_colX:7 rangY:7].type == Tour))
            strProvRoque = [strProvRoque stringByAppendingString:@"k"];

         if (([self piece_colX:4 rangY:7].numMoves == 0) && ([self piece_colX:0 rangY:7].numMoves == 0) &&
             ([self piece_colX:4 rangY:7].type == Roi)   && ([self piece_colX:0 rangY:7].type == Tour))
            strProvRoque = [strProvRoque stringByAppendingString:@"q"];

         if ([strProvRoque isEqual:@""]) strProvRoque = [strProvRoque stringByAppendingString:@"-"];
         //}
         //else if (sideJoueur == sideBlack) {
         /*else {
          if (([self piece_colX:3 rangY:7].numMoves == 0) && ([self piece_colX:0 rangY:7].numMoves == 0) &&
          ([self piece_colX:3 rangY:7].type == Roi) && ([self piece_colX:0 rangY:7].type == Tour))
          strProvRoque = [strProvRoque stringByAppendingString:@"K"];

          if (([self piece_colX:3 rangY:7].numMoves == 0) && ([self piece_colX:7 rangY:7].numMoves == 0) &&
          ([self piece_colX:3 rangY:7].type == Roi) && ([self piece_colX:7 rangY:7].type == Tour))
          strProvRoque = [strProvRoque stringByAppendingString:@"Q"];

          if (([self piece_colX:3 rangY:0].numMoves == 0) && ([self piece_colX:0 rangY:0].numMoves == 0) &&
          ([self piece_colX:3 rangY:0].type == Roi) && ([self piece_colX:0 rangY:0].type == Tour))
          strProvRoque = [strProvRoque stringByAppendingString:@"k"];

          if (([self piece_colX:3 rangY:0].numMoves == 0) && ([self piece_colX:7 rangY:0].numMoves == 0) &&
          ([self piece_colX:3 rangY:0].type == Roi) && ([self piece_colX:7 rangY:0].type == Tour))
          strProvRoque = [strProvRoque stringByAppendingString:@"q"];

          if ([strProvRoque isEqual:@""]) strProvRoque = [strProvRoque stringByAppendingString:@"-"];
          } */

         // Affectation de la valeur trouvée à la variable d'instance ad-hoc
         monConnecteur.maChessView->liveBoard->strRoque = strProvRoque;
      }
   }


   // ==================================================================================================
   // Méthode permettant de déterminer la cible d'une prise en passant potentielle.
   // NB : La cible e.p. à laquelle il est fait référence, notamment dans un code FEN, correspond de fait
   // à la case traversée par le pion pris avançant de 2 cases, case qui sera occupée par le pion prenant.
   // C'est donc cette case traversée qui est indiquée comme cible, qu'un pion adverse soit suffisamment
   // avancé pour exécuter la prise en passant ou pas.
   -(void) DeterminerCibleEP:(Move *)move {

      NSString *cibleEP;
      if (sideJoueur == sideWhite) {
         if (([self pieceAtPos:move.dest].type == Pion) && abs(move.start.y - move.dest.y) == 2) {
            switch (move.start.x) {
               case 0 : cibleEP=[NSString stringWithFormat:@"a%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 1 : cibleEP=[NSString stringWithFormat:@"b%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 2 : cibleEP=[NSString stringWithFormat:@"c%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 3 : cibleEP=[NSString stringWithFormat:@"d%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 4 : cibleEP=[NSString stringWithFormat:@"e%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 5 : cibleEP=[NSString stringWithFormat:@"f%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 6 : cibleEP=[NSString stringWithFormat:@"g%d", (move.start.y + move.dest.y)/2+1] ; break;
               case 7 : cibleEP=[NSString stringWithFormat:@"h%d", (move.start.y + move.dest.y)/2+1] ; break;
               default           :break;
            }
         }
         else cibleEP = @"-";
      }
      else if (sideJoueur == sideBlack) {
         if (([self pieceAtPos:move.dest].type == Pion) && abs(move.start.y - move.dest.y) == 2) {
            switch (move.start.x) {
               case 0 : cibleEP=[NSString stringWithFormat:@"h%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 1 : cibleEP=[NSString stringWithFormat:@"g%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 2 : cibleEP=[NSString stringWithFormat:@"f%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 3 : cibleEP=[NSString stringWithFormat:@"e%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 4 : cibleEP=[NSString stringWithFormat:@"d%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 5 : cibleEP=[NSString stringWithFormat:@"c%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 6 : cibleEP=[NSString stringWithFormat:@"b%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               case 7 : cibleEP=[NSString stringWithFormat:@"a%d", (7-(move.start.y + move.dest.y)/2+1)] ; break;
               default : break;
            }
         }
         else cibleEP = @"-";
      }
      monConnecteur.maChessView->liveBoard->strCibleEP = cibleEP;

   } // !DeterminerCibleEP


   // ==================================================================================================
   // Méthode d'instance permettant de compatiliser les demi-coups entre prise et/ou mvt de pion
   -(void) CompterDemiCoups:(Move *)move {

      if (([self pieceAtPos:move.dest].type != Invalide) || ([self pieceAtPos:move.start].type == Pion))
         monConnecteur.maChessView->liveBoard->nbDemis = 0;
      else  monConnecteur.maChessView->liveBoard->nbDemis ++;

   } // !CompterDemiCoups


   // ==================================================================================================
   -(void) ProposerNulle50Coups {

      // Boite de dialogne 1
      NSAlert *nulle50Coups = [[NSAlert alloc] init];
      [nulle50Coups setMessageText:@"Partie potentiellement nulle"];
      [nulle50Coups setInformativeText:
       @"L'absence de prise de pièce ou de mouvement de pion depuis 50 coups suggère la nullité de la partie !"];
      [nulle50Coups addButtonWithTitle:@"Demander la nullité et Quitter"];
      [nulle50Coups addButtonWithTitle:@"Ignorer la règle et Poursuivre"];
      // Récupération du choix fait par le joueur
      NSModalResponse boutonChoisi = [nulle50Coups runModal];
      switch (boutonChoisi) {
         case NSAlertFirstButtonReturn :
            stringCoupsPartie = [stringCoupsPartie stringByAppendingString:@"\n\t1/2-1/2"];
            [monConnecteur MaJtxtListeCoupsPartie];
            [self AlertePartieNulle];
            stopMatOuPat = YES;
            break;

         case NSAlertSecondButtonReturn:
            self->nbDemis=0;
            monConnecteur.lbl50Coups.cell.stringValue = [NSString stringWithFormat:@"50 demis : %d", self->nbDemis];
            break;
      }

   } // !ProposerNulle50Coups


   // ==================================================================================================
   // Alerte partie Nulle
   // Boite d'alerte dans sa forme la plus simple, pouvant potentiellement servir de boite info de base
   -(void) AlertePartieNulle {
      NSAlert *partieNulle = [[NSAlert alloc] init];
      [partieNulle setMessageText:@"Partie déclarée Nulle"];
      [partieNulle setInformativeText:@"Requête d'annulation prise en compte"];
      [partieNulle addButtonWithTitle:@"OK"];
      [partieNulle setAlertStyle:NSAlertStyleInformational];
      [partieNulle runModal];
   }


   // ==================================================================================================
   // Vérification de la triple répétition
   // La règle FIDE déclare nulle une partie quand la même position se produit
   // trois fois. L'IA peut elle-même provoquer cette situation en cherchant la
   // nullité ; on arrête alors la partie au lieu de laisser les coups se répéter.
   -(BOOL) VerifierTripleRepetition {

      if (!maMinimax) return NO;
      if (![maMinimax isThreefoldRepetition:self->zobristKey]) return NO;

      // Arrêt immédiat (utile aux boucles IA vs IA qui testent ce drapeau).
      stopMatOuPat = YES;

      /* La méthode peut être appelée depuis un thread de recherche (mode
      IA vs IA). Toute la partie « interface » est donc renvoyée au thread
      principal : chaîne des coups, contrôle texte et boîte d'alerte. */
      dispatch_async(dispatch_get_main_queue(), ^{
         stringCoupsPartie =
            [stringCoupsPartie stringByAppendingString:@"\n\t1/2-1/2"];
         if (monConnecteur) {
            [monConnecteur MaJtxtListeCoupsPartie];

            NSAlert *alerte = [[NSAlert alloc] init];
            [alerte setMessageText:@"Partie déclarée Nulle"];
            [alerte setInformativeText:
             @"La même position s'est produite trois fois : la partie est nulle par triple répétition."];
            [alerte addButtonWithTitle:@"OK"];
            [alerte setAlertStyle:NSAlertStyleInformational];
            [alerte runModal];
         }
      });

      return YES;
   }




   // ==================================================================================================
   // Nouvelle Méthode de construction d'un move complet (avec ses attributs)
   - (Move *)buildMoveFrom:(Pos *)start to:(Pos *)dest board:(ChessBoard *)board
   {
      Move *m = [[Move alloc] initWithStart:start Dest:dest];

      Piece *p = [board pieceAtPos:start];
      m.movingPiece = p;

      m.fromSquare = start.y * 8 + start.x;
      m.toSquare   = dest.y  * 8 + dest.x;

      // Roque
      if (p.type == Roi && abs(dest.x - start.x) == 2) {
         m.isCastling = YES;
      }

      // Promotion
      if (p.type == Pion && (dest.y == 0 || dest.y == 7)) {
         m.isPromotion = YES;
      }

      // Capture normale
      Piece *target = [board pieceAtPos:dest];
      if (target) {
         m.isCapture = YES;
         m.capturedPiece = target;
      }

      // 🔴 EN PASSANT - CORRECTION CRITIQUE !
      // C'est EP si :
      // 1. Le pion se déplace en diagonale (changement de colonne)
      // 2. La case destination est vide
      // 3. Il y a un enPassantFile défini
      if (p.type == Pion && !target) {  // Pion qui bouge sur case vide
         if (dest.x != start.x && board->enPassantFile == dest.x) {
            // ✅ Vérifier la rangée de DÉPART, pas de destination !
            // int epRank = (p.side == sideWhite) ? 5 : 2; <- rangées de destination ❌
            int epRank = (p.side == sideWhite) ? 4 : 3;  // <- rangées de départ     ✅

            //if (dest.y == epRank) { // Incorrect, ne pas vérifier dest.y ❌
            if (start.y == epRank) {  // ← Vérifier start.y, pas dest.y !  ✅
               m.isEnPassant = YES;
               m.isCapture = YES;  // <- Ajouter ✅

               // 🔴 IMPORTANT : définir aussi capturedPiece !
               // Le pion capturé est au même rang que le pion attaquant
               // int captureY = (p.side == sideWhite) ? 4 : 3;
               int captureY = start.y; // <- plus simple ✅
               //m.capturedPiece = [board pieceAtPos:[Pos posWithX:dest.x y:captureY]];
               m.capturedPiece = board->pieceCase[dest.x][captureY]; // <- Plus simple ✅
            }
         }
      }

      return m;
   }


   // ==================================================================================================
   // Bouton "Hint" cliqué
   -(IBAction)onHintButtonClicked:(id)sender
   {
      NSString *message;
      Move *hint = nil;
      if (partieLancee) {

         // Calculer le meilleur coup pour le joueur
         hint = [maMinimax BestMoveForSide:sideJoueur Board:monConnecteur.maChessView->liveBoard];

         // Transformation du move en son opposé si on joue les Noirs
         if (sideJoueur == sideBlack) hint = [Move opMove:hint];

         // Création du message à destination d'une zone de texte
         message = [NSString stringWithFormat:
                        @"✨ Suggestion de l'IA : %@ ✨\n"
                        @"Score : %+d centipawns\n",
                        hint,
                        hint.orderingScore  // ou le score retourné par BestMoveForSide
         ];

      } else {
         message = @"Merci de lancer d'abord une partie !\n"
         @"(Menu Partie -> Nouvelle Partie -> ...)";
      }

      // Remplissage du lbl associé
      monConnecteur.lblCoupProposed.cell.stringValue = message;

      // ✨ Surligner les cases
      [monConnecteur.maChessView highlightHintSquareStart:hint.start dest:hint.dest];

      // Désactiver automatiquement le surlignement après 3 secondes
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC),
                     dispatch_get_main_queue(), ^{
         [monConnecteur.maChessView clearHintHighlight];
      });

   } // !onHintButton Clicked


   // ==================================================================================================
   // TAKE BACK - Sauvegarde de l'état AVANT chaque coup réel, puis restauration sur demande
   // Chaque entrée contient une copie complète du board et les variables d'interface associées
   // (liste des coups, numéros, pièces capturées, historique de répétition...).
   -(void)saveUndoState
   {
      if (!_undoStack) _undoStack = [NSMutableArray array];

      ChessBoard *boardCopy = [self copy];
      NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];

      snapshot[@"board"]    = boardCopy;
      snapshot[@"moveList"] = stringCoupsPartie ? stringCoupsPartie : @"";
      snapshot[@"numCoup"]  = @(numCoup);
      snapshot[@"sideCourant"] = @(sideCourant);
      snapshot[@"sideJoueur"]  = @(sideJoueur);
      snapshot[@"sideIA"]      = @(sideIA);
      snapshot[@"petitRoque"]  = @(petitRoque);
      snapshot[@"grandRoque"]  = @(grandRoque);
      snapshot[@"enPassant"]   = @(enPassant);
      snapshot[@"checkCount"]  = @(checkCount);
      snapshot[@"stopMatOuPat"] = @(stopMatOuPat);

      if (maMinimax) snapshot[@"gameHistoryCount"] = @(maMinimax->gameHistoryCount);

      ChessView *view = monConnecteur ? monConnecteur.maChessView : nil;
      snapshot[@"capturedByWhite"] = view.capturedByWhite ? [view.capturedByWhite copy] : @[];
      snapshot[@"capturedByBlack"] = view.capturedByBlack ? [view.capturedByBlack copy] : @[];

      [_undoStack addObject:snapshot];

   } // !saveUndoState


   // ==================================================================================================
   -(void)resetUndoHistory
   {
      if (!_undoStack) _undoStack = [NSMutableArray array];
      [_undoStack removeAllObjects];
   }


   // ==================================================================================================
   // Restaure les données du board ET les variables de partie à partir d'un snapshot
   -(void)restoreUndoState:(NSDictionary *)snapshot
   {
      ChessBoard *savedBoard = snapshot[@"board"];
      if (![savedBoard isKindOfClass:[ChessBoard class]]) return;

      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            pieceCase[x][y] = savedBoard->pieceCase[x][y];
         }
      }

      sideToMove      = savedBoard->sideToMove;
      castlingRights  = savedBoard->castlingRights;
      enPassantFile   = savedBoard->enPassantFile;
      zobristKey      = savedBoard->zobristKey;
      for (int s = 0; s < 3; s++) {
         kingX[s] = savedBoard->kingX[s];
         kingY[s] = savedBoard->kingY[s];
      }
      strRoque        = savedBoard->strRoque;
      strCibleEP      = savedBoard->strCibleEP;
      nbDemis         = savedBoard->nbDemis;
      nbEntiers       = savedBoard->nbEntiers;

      // 'lastMove' doit référencer la pièce effectivement présente sur le board restauré
      Move *savedLastMove = savedBoard.lastMove;
      if (savedLastMove) {
         Move *restoredLastMove = [savedLastMove copy];
         restoredLastMove.movingPiece = [self pieceAtPos:restoredLastMove.dest];
         self.lastMove = restoredLastMove;
      } else {
         self.lastMove = nil;
      }

      stringCoupsPartie = snapshot[@"moveList"] ? snapshot[@"moveList"] : @"";
      numCoup           = [snapshot[@"numCoup"] intValue];
      sideCourant       = (Side)[snapshot[@"sideCourant"] intValue];
      sideJoueur        = (Side)[snapshot[@"sideJoueur"] intValue];
      sideIA            = (Side)[snapshot[@"sideIA"] intValue];
      petitRoque        = [snapshot[@"petitRoque"] boolValue];
      grandRoque        = [snapshot[@"grandRoque"] boolValue];
      enPassant         = [snapshot[@"enPassant"] boolValue];
      checkCount        = [snapshot[@"checkCount"] intValue];
      stopMatOuPat      = [snapshot[@"stopMatOuPat"] boolValue];

      ChessView *view = monConnecteur ? monConnecteur.maChessView : nil;
      if (view) {
         [view.capturedByWhite setArray:snapshot[@"capturedByWhite"] ?: @[]];
         [view.capturedByBlack setArray:snapshot[@"capturedByBlack"] ?: @[]];
      }

   } // !restoreUndoState


   // ==================================================================================================
   // Annule le dernier coup (ou le dernier coup complet Joueur + réponse IA) puis met l'UI à jour
   -(void)TakeBackMove:(id)sender
   {
      if (!partieLancee || _undoStack.count == 0) {
         NSBeep();
         if (monConnecteur) monConnecteur.lblInfo.cell.stringValue = @"Info : aucun coup à annuler";
         return;
      }

      NSDictionary *snapshot = nil;

      /* On annule le dernier demi-coup, puis on continue tant que le trait n'est pas revenu
      au joueur humain: un clic annule donc, en pratique, la réponse de l'IA et le coup du Joueur. */
      do {
         snapshot = _undoStack.lastObject;
         [_undoStack removeLastObject];
         [self restoreUndoState:snapshot];
      } while (_undoStack.count > 0 && sideCourant != sideJoueur);

      if (maMinimax) {
         [maMinimax truncateGameHistoryToCount:[snapshot[@"gameHistoryCount"] intValue]];
      }

      ChessView *view = monConnecteur ? monConnecteur.maChessView : nil;
      view->liveBoard = self;

      // Rafraîchissement de la liste des coups et des repères de cases
      [monConnecteur MaJtxtListeCoupsPartie];
      [monConnecteur MajReperesCases];

      // Rafraîchissement de la barre d'état
      monConnecteur.lblTrait.cell.stringValue =
         (sideCourant == sideWhite) ? @"Trait : Blancs" : @"Trait : Noirs";
      monConnecteur.lblRoque.cell.stringValue =
         [NSString stringWithFormat:@"Roque : %@", self->strRoque ? self->strRoque : @"-"];
      monConnecteur.lblCibleEP.cell.stringValue =
         [NSString stringWithFormat:@"Cible EP : %@", self->strCibleEP ? self->strCibleEP : @"-"];
      monConnecteur.lbl50Coups.cell.stringValue =
         [NSString stringWithFormat:@"50 demis : %d", self->nbDemis];
      monConnecteur.lblNumCoup.cell.stringValue =
         [NSString stringWithFormat:@"n° coup : %d", self->nbEntiers];
      monConnecteur.lblEchec.cell.stringValue = @"Échec :";
      monConnecteur.lblInfo.cell.stringValue  = @"Info : dernier coup annulé";

      int restoredEval = [maMinimax EvalBoardForSide:sideWhite board:self];
      monConnecteur.lblEvalBoard.cell.title = [ChessView VisualIndicator:restoredEval];

      [view clearHintHighlight];
      [view clearIaHighlight];
      view.needsDisplay = YES;

   } // !TakeBackMove


   // Activer /Désactiver le mode de jeu Auto
   - (IBAction) PlayAutoOnOff:(id)sender {



      if (modeAuto == YES) {
         modeAuto = NO;
         _buttonAuto.title = @"MANU";

         NSMutableAttributedString *attrTitle =
         [[NSMutableAttributedString alloc] initWithAttributedString:[_buttonAuto attributedTitle]];

         [attrTitle addAttribute:NSForegroundColorAttributeName
                           value:[NSColor redColor]
                           range:NSMakeRange(0, attrTitle.length)];

         [attrTitle addAttribute:NSFontAttributeName
                           value:[NSFont fontWithName:@"Arial Bold" size:13]
                           range:NSMakeRange(0, attrTitle.length)];

         [_buttonAuto setAttributedTitle:attrTitle];

      }
      else {
         modeAuto = YES;
         _buttonAuto.title = @"AUTO";

         sideIA = sideCourant;
         [monConnecteur.maChessView MakeIAMoveForSide:sideIA Board:self];
      }

   }


@end
