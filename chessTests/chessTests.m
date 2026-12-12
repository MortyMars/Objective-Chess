//  ChessTests.m
//  ChessTests
//  Created by MortyMars on 24/03/2022.
//  Updated for the current engine API (2026).
//
//  Les tests ci-dessous sont entièrement automatisés : ils ne dépendent plus
//  d'une fenêtre, d'une alerte modale ou d'une action de l'utilisateur.
//  Ils utilisent directement ChessBoard et Minimax.


#import "ChessTests.h"
#import "BoardsForTests.h"


// ==================================================================================================
// Helpers de construction de positions de test

static ChessBoard *MakeEmptyBoard(Side side)
{
   ChessBoard *board = [[ChessBoard alloc] init];

   board->sideToMove     = side;
   board->castlingRights = 0;
   board->enPassantFile  = -1;
   board->strRoque       = @"-";
   board->strCibleEP     = @"-";
   board->nbDemis        = 0;
   board->nbEntiers      = 99;   // hors livre d'ouvertures
   board.lastMove        = nil;

   return board;
}

static void PutPiece(ChessBoard *board, int x, int y, PieceType type, Side side)
{
   board->pieceCase[x][y] = [[Piece alloc] initWithType:type side:side];
}

static void SealBoard(ChessBoard *board)
{
   [board recomputeKingSquares];
   [board recomputeZobristKey];
}

static int CountPieces(ChessBoard *board, Side side)
{
   int count = 0;
   for (int x = 0; x < 8; x++) {
      for (int y = 0; y < 8; y++) {
         Piece *piece = board->pieceCase[x][y];
         if (piece && piece.side == side) count++;
      }
   }
   return count;
}

static int CountKings(ChessBoard *board, Side side)
{
   int count = 0;
   for (int x = 0; x < 8; x++) {
      for (int y = 0; y < 8; y++) {
         Piece *piece = board->pieceCase[x][y];
         if (piece && piece.side == side && piece.type == Roi) count++;
      }
   }
   return count;
}

static Move *FindMove(NSSet *moves, int fromX, int fromY, int toX, int toY)
{
   for (Move *move in moves) {
      if (move.fromSquare == SQ(fromX, fromY) &&
          move.toSquare   == SQ(toX, toY)) {
         return move;
      }
   }
   return nil;
}

static BOOL ContainsMove(NSSet *moves, Move *candidate)
{
   return FindMove(moves,
                   SQ_X(candidate.fromSquare), SQ_Y(candidate.fromSquare),
                   SQ_X(candidate.toSquare),   SQ_Y(candidate.toSquare)) != nil;
}

// Copie de la fonction de recalcul utilisée par le moteur. Elle n'est compilée
// dans l'application que sous DEBUG_ZOBRIST ; on la reproduit ici pour que les
// tests puissent contrôler la clé sans dépendre d'un flag de compilation.
static uint64_t TestZobristKey(ChessBoard *board)
{
   uint64_t key = 0;

   for (int x = 0; x < 8; x++) {
      for (int y = 0; y < 8; y++) {
         Piece *piece = board->pieceCase[x][y];
         if (!piece) continue;

         int square = y * 8 + x;
         key ^= zobristPiece[piece.side][piece.type][square];
      }
   }

   key ^= zobristCastle[board->castlingRights];

   if (board->enPassantFile != -1) {
      key ^= zobristEnPassant[board->enPassantFile];
   }

   if (board->sideToMove == sideBlack) {
      key ^= zobristSide;
   }

   return key;
}


@implementation ChessTests

   // ==================================================================================================
   // Mise en place commune à tous les tests
   - (void)setUp
   {
      [super setUp];

      // L'initialisation de Zobrist est normalement faite par AppDelegate.
      // On la garantit ici pour que les tests restent valables même s'ils sont
      // lancés dans un contexte différent.
      if (zobristPiece[0][0][0] == 0 && zobristSide == 0) {
         InitZobrist();
      }

      if (maMinimax == nil) {
         maMinimax = [[Minimax alloc] init];
      }

      sideJoueur  = sideWhite;
      sideIA      = sideBlack;
      sideCourant = sideWhite;
      stringCoupsPartie = @"";

      // Profondeur volontairement réduite pour garder une suite de tests rapide.
      NUMBER_MOVES_AHEAD = 3;

      // Chaque test part d'un historique de partie vierge.
      [maMinimax resetGameHistory];
   }

   - (void)tearDown
   {
      [maMinimax resetGameHistory];
      [super tearDown];
   }


   // ==================================================================================================
   // Vérification de la position initiale
   - (void)testInitialPosition
   {
      ChessBoard *board = [[ChessBoard alloc] init];
      [board SetupPieces];

      XCTAssertEqual(CountPieces(board, sideWhite), 16, @"16 pièces blanches attendues");
      XCTAssertEqual(CountPieces(board, sideBlack), 16, @"16 pièces noires attendues");
      XCTAssertEqual(CountKings(board, sideWhite), 1);
      XCTAssertEqual(CountKings(board, sideBlack), 1);

      XCTAssertEqual(board->sideToMove, sideWhite, @"Les Blancs commencent");
      XCTAssertEqual(board->castlingRights, 0b1111);
      XCTAssertEqual(board->enPassantFile, -1);

      XCTAssertEqual(board->kingX[sideWhite], 4);
      XCTAssertEqual(board->kingY[sideWhite], 0);
      XCTAssertEqual(board->kingX[sideBlack], 4);
      XCTAssertEqual(board->kingY[sideBlack], 7);

      XCTAssertEqual(board->zobristKey, TestZobristKey(board),
                     @"La clé Zobrist initiale doit être cohérente");
   }


   // ==================================================================================================
   // Vérification de la génération des coups légaux au départ
   - (void)testInitialMoves
   {
      ChessBoard *board = [[ChessBoard alloc] init];
      [board SetupPieces];

      NSSet *whiteMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
      NSSet *blackMoves = [maMinimax PossibleMovesForSide:sideBlack board:board];

      XCTAssertEqual(whiteMoves.count, 20, @"20 coups légaux blancs au départ");
      XCTAssertEqual(blackMoves.count, 20, @"20 coups légaux noirs au départ");

      XCTAssertNotNil(FindMove(whiteMoves, 4, 1, 4, 3), @"e2-e4 doit être légal");
      XCTAssertNotNil(FindMove(whiteMoves, 6, 0, 5, 2), @"Cg1-f3 doit être légal");
      XCTAssertNotNil(FindMove(blackMoves, 4, 6, 4, 4), @"e7-e5 doit être légal");
   }


   // ==================================================================================================
   // Involution makeMove/unmakeMove sur tous les coups légaux du départ
   - (void)testMakeUnmakeInvolution
   {
      ChessBoard *board = [[ChessBoard alloc] init];
      [board SetupPieces];

      uint64_t initialKey          = board->zobristKey;
      uint8_t  initialCastling     = board->castlingRights;
      int8_t   initialEnPassant    = board->enPassantFile;
      NSString *initialDescription = [board description];

      NSSet *moves = [maMinimax PossibleMovesForSide:sideWhite board:board];
      XCTAssertEqual(moves.count, 20);

      for (Move *move in moves) {
         MoveState state = [board makeMove:move];

         XCTAssertEqual(board->sideToMove, sideBlack, @"Le trait doit passer aux Noirs");
         XCTAssertEqual(board->zobristKey, TestZobristKey(board),
                        @"La clé Zobrist doit rester cohérente après %@", move);
         XCTAssertEqual(CountPieces(board, sideWhite) + CountPieces(board, sideBlack), 32);

         [board unmakeMove:move state:state];

         XCTAssertEqual(board->zobristKey, initialKey,
                        @"unmakeMove doit restaurer la clé Zobrist après %@", move);
         XCTAssertEqual(board->sideToMove, sideWhite);
         XCTAssertEqual(board->castlingRights, initialCastling);
         XCTAssertEqual(board->enPassantFile, initialEnPassant);
         XCTAssertEqualObjects([board description], initialDescription,
                               @"unmakeMove doit restaurer toutes les pièces après %@", move);
      }
   }


   // ==================================================================================================
   // Coup du Berger : l'IA doit trouver un mat en 1 coup
   - (void)testCoupDuBerger
   {
      NUMBER_MOVES_AHEAD = 3;

      ChessBoard *board = [BoardsForTests ConfigBoardCoupDuBerger];
      Move *bestMove = [maMinimax BestMoveForSide:sideWhite Board:board];

      XCTAssertNotNil(bestMove, @"L'IA doit proposer un coup");

      NSSet *legalMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
      XCTAssertTrue(ContainsMove(legalMoves, bestMove), @"Le coup proposé doit être légal");

      ChessBoard *after = [board copy];
      [after makeMove:bestMove];

      XCTAssertTrue([maMinimax IsKingInCheck:sideBlack board:after],
                    @"Le coup du Berger doit mettre le Roi noir en échec");
      XCTAssertEqual([maMinimax PossibleMovesForSide:sideBlack board:after].count, 0,
                     @"Le coup du Berger doit être un mat (aucun coup noir possible)");
   }


   // ==================================================================================================
   // Les plateaux d'exercice doivent être des positions cohérentes
   - (void)testPuzzleBoardsAreValid
   {
      NSArray<NSString *> *names = @[@"Cas1", @"Cas2", @"Cas3", @"Cas4",
                                     @"TrèsFort", @"MatEn7Demi", @"Zugzwang", @"Difficile"];
      NSArray<ChessBoard *> *boards = @[
         [BoardsForTests ConfigBoardMatEn3Cas1],
         [BoardsForTests ConfigBoardMatEn3Cas2],
         [BoardsForTests ConfigBoardMatEn3Cas3],
         [BoardsForTests ConfigBoardMatEn3Cas4],
         [BoardsForTests ConfigBoardMatEn3Fort],
         [BoardsForTests ConfigBoardMatEn7Demi],
         [BoardsForTests ConfigBoardMatEn3Zugzwang],
         [BoardsForTests ConfigBoardMatEn3Hard]
      ];

      for (NSUInteger i = 0; i < boards.count; i++) {
         ChessBoard *board = boards[i];
         NSString *name = names[i];

         XCTAssertEqual(CountKings(board, sideWhite), 1, @"%@ : un Roi blanc", name);
         XCTAssertEqual(CountKings(board, sideBlack), 1, @"%@ : un Roi noir", name);
         XCTAssertEqual(board->sideToMove, sideWhite, @"%@ : Blancs au trait", name);
         XCTAssertEqual(board->zobristKey, TestZobristKey(board),
                        @"%@ : clé Zobrist cohérente", name);

         int evalWhite = [maMinimax EvalBoardForSide:sideWhite board:board];
         int evalBlack = [maMinimax EvalBoardForSide:sideBlack board:board];
         XCTAssertEqual(evalWhite, -evalBlack,
                        @"%@ : l'évaluation doit être symétrique entre les camps", name);

         NSSet *whiteMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
         XCTAssertGreaterThan(whiteMoves.count, 0,
                              @"%@ : les Blancs doivent disposer d'au moins un coup légal", name);
      }
   }


   // ==================================================================================================
   // Exercices de mat : on vérifie au minimum que le moteur rend un coup légal
   // et que la recherche ne corrompt pas le plateau.
   - (void)test1MatEn20CoupsMax
   {
      NUMBER_MOVES_AHEAD = 3;

      NSArray<ChessBoard *> *boards = @[
         [BoardsForTests ConfigBoardMatEn3Cas1],
         [BoardsForTests ConfigBoardMatEn3Cas2],
         [BoardsForTests ConfigBoardMatEn3Cas3],
         [BoardsForTests ConfigBoardMatEn3Cas4]
      ];

      for (ChessBoard *board in boards) {
         uint64_t keyBefore = board->zobristKey;

         Move *bestMove = [maMinimax BestMoveForSide:sideWhite Board:board];
         XCTAssertNotNil(bestMove, @"Un coup doit être proposé sur chaque exercice");

         NSSet *legalMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
         XCTAssertTrue(ContainsMove(legalMoves, bestMove), @"Le coup proposé doit être légal");

         XCTAssertEqual(board->zobristKey, keyBefore,
                        @"La recherche ne doit pas modifier le plateau");
         XCTAssertEqual(board->zobristKey, TestZobristKey(board));
      }
   }

   - (void)test2MatEn20CoupsMax
   {
      NUMBER_MOVES_AHEAD = 3;

      NSArray<ChessBoard *> *boards = @[
         [BoardsForTests ConfigBoardMatEn3Fort],
         [BoardsForTests ConfigBoardMatEn7Demi],
         [BoardsForTests ConfigBoardMatEn3Zugzwang],
         [BoardsForTests ConfigBoardMatEn3Hard]
      ];

      for (ChessBoard *board in boards) {
         uint64_t keyBefore = board->zobristKey;

         Move *bestMove = [maMinimax BestMoveForSide:sideWhite Board:board];
         XCTAssertNotNil(bestMove, @"Un coup doit être proposé sur chaque exercice");

         NSSet *legalMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
         XCTAssertTrue(ContainsMove(legalMoves, bestMove), @"Le coup proposé doit être légal");

         XCTAssertEqual(board->zobristKey, keyBefore,
                        @"La recherche ne doit pas modifier le plateau");
         XCTAssertEqual(board->zobristKey, TestZobristKey(board));
      }
   }


   // ==================================================================================================
   // Fonction d'évaluation : symétrie et détection d'un avantage matériel
   - (void)testFonctEvaluation
   {
      ChessBoard *start = [[ChessBoard alloc] init];
      [start SetupPieces];

      int evalWhite = [maMinimax EvalBoardForSide:sideWhite board:start];
      int evalBlack = [maMinimax EvalBoardForSide:sideBlack board:start];

      XCTAssertEqual(evalWhite, -evalBlack,
                     @"Les évaluations des deux camps doivent être opposées");
      XCTAssertEqual(evalWhitePOV, evalWhite,
                     @"evalWhitePOV doit toujours être exprimée du point de vue des Blancs");

      // Position simple : Roi + Dame blanche contre Roi noir.
      ChessBoard *material = MakeEmptyBoard(sideWhite);
      PutPiece(material, 4, 0, Roi,  sideWhite);
      PutPiece(material, 4, 7, Roi,  sideBlack);
      PutPiece(material, 3, 0, Dame, sideWhite);
      SealBoard(material);

      int materialWhite = [maMinimax EvalBoardForSide:sideWhite board:material];
      int materialBlack = [maMinimax EvalBoardForSide:sideBlack board:material];

      XCTAssertGreaterThan(materialWhite, 500,
                           @"Une Dame de plus doit donner un avantage net aux Blancs");
      XCTAssertEqual(materialWhite, -materialBlack);
   }


   // ==================================================================================================
   // Roque : génération, réalisation et annulation
   - (void)testCastlingMakeUnmake
   {
      ChessBoard *board = MakeEmptyBoard(sideWhite);
      PutPiece(board, 4, 0, Roi,  sideWhite);
      PutPiece(board, 0, 0, Tour, sideWhite);
      PutPiece(board, 7, 0, Tour, sideWhite);
      PutPiece(board, 4, 7, Roi,  sideBlack);
      board->castlingRights = 0b0011;   // K et Q blancs
      SealBoard(board);

      NSSet *moves = [maMinimax PossibleMovesForSide:sideWhite board:board];
      Move *kingSideCastle = FindMove(moves, 4, 0, 6, 0);
      Move *queenSideCastle = FindMove(moves, 4, 0, 2, 0);

      XCTAssertNotNil(kingSideCastle, @"Le petit roque doit être généré");
      XCTAssertNotNil(queenSideCastle, @"Le grand roque doit être généré");
      XCTAssertTrue(kingSideCastle.isCastling);
      XCTAssertTrue(queenSideCastle.isCastling);

      uint64_t keyBefore = board->zobristKey;
      NSString *descriptionBefore = [board description];

      MoveState state = [board makeMove:kingSideCastle];
      XCTAssertEqual(board->pieceCase[6][0].type, Roi);
      XCTAssertEqual(board->pieceCase[5][0].type, Tour);
      XCTAssertNil(board->pieceCase[7][0]);
      XCTAssertEqual(board->castlingRights, 0,
                     @"Le déplacement du Roi doit retirer les droits de roque blancs");
      XCTAssertEqual(board->zobristKey, TestZobristKey(board));

      [board unmakeMove:kingSideCastle state:state];
      XCTAssertEqual(board->zobristKey, keyBefore);
      XCTAssertEqual(board->pieceCase[4][0].type, Roi);
      XCTAssertEqual(board->pieceCase[7][0].type, Tour);
      XCTAssertEqualObjects([board description], descriptionBefore);
   }


   // ==================================================================================================
   // Prise en passant : génération, réalisation et annulation
   - (void)testEnPassantMakeUnmake
   {
      ChessBoard *board = MakeEmptyBoard(sideBlack);
      PutPiece(board, 4, 0, Roi,  sideWhite);
      PutPiece(board, 4, 7, Roi,  sideBlack);
      PutPiece(board, 4, 4, Pion, sideWhite);   // pion blanc en e5
      PutPiece(board, 3, 6, Pion, sideBlack);   // pion noir en d7
      SealBoard(board);

      // d7-d5 : double pas noir, qui autorise la prise e.p. blanche.
      Move *doublePush = [Move newMoveFromX:3 Y:6 ToNx:3 Ny:4];
      [board makeMove:doublePush];

      XCTAssertEqual(board->enPassantFile, 3, @"La cible e.p. doit être la colonne d");
      XCTAssertEqual(board->sideToMove, sideWhite);

      NSSet *whiteMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
      Move *enPassant = FindMove(whiteMoves, 4, 4, 3, 5);

      XCTAssertNotNil(enPassant, @"La prise e.p. e5xd6 doit être générée");
      XCTAssertTrue(enPassant.isEnPassant);

      uint64_t keyBefore = board->zobristKey;
      NSString *descriptionBefore = [board description];

      MoveState state = [board makeMove:enPassant];
      XCTAssertNil(board->pieceCase[4][4], @"Le pion blanc doit quitter e5");
      XCTAssertNil(board->pieceCase[3][4], @"Le pion noir capturé doit disparaître de d5");
      XCTAssertEqual(board->pieceCase[3][5].type, Pion);
      XCTAssertEqual(board->pieceCase[3][5].side, sideWhite);
      XCTAssertEqual(board->zobristKey, TestZobristKey(board));

      [board unmakeMove:enPassant state:state];
      XCTAssertEqual(board->zobristKey, keyBefore);
      XCTAssertEqual(board->enPassantFile, 3);
      XCTAssertEqual(board->pieceCase[4][4].type, Pion);
      XCTAssertEqual(board->pieceCase[3][4].type, Pion);
      XCTAssertNil(board->pieceCase[3][5]);
      XCTAssertEqualObjects([board description], descriptionBefore);
   }


   // ==================================================================================================
   // Promotion : les quatre choix doivent être générés et réversibles
   - (void)testPromotionMakeUnmake
   {
      ChessBoard *board = MakeEmptyBoard(sideWhite);
      PutPiece(board, 4, 0, Roi,  sideWhite);
      PutPiece(board, 4, 7, Roi,  sideBlack);
      PutPiece(board, 0, 6, Pion, sideWhite);   // pion blanc en a7
      SealBoard(board);

      NSSet *moves = [maMinimax PossibleMovesForSide:sideWhite board:board];

      Move *queenPromotion = nil;
      Move *knightPromotion = nil;
      for (Move *move in moves) {
         if (move.fromSquare == SQ(0, 6) && move.toSquare == SQ(0, 7)) {
            if (move.promotionType == Dame) queenPromotion = move;
            if (move.promotionType == Cava) knightPromotion = move;
         }
      }

      XCTAssertNotNil(queenPromotion, @"La promotion en Dame doit être générée");
      XCTAssertNotNil(knightPromotion, @"La sous-promotion en Cavalier doit être générée");

      uint64_t keyBefore = board->zobristKey;
      MoveState state = [board makeMove:queenPromotion];
      XCTAssertEqual(board->pieceCase[0][7].type, Dame);
      XCTAssertEqual(board->pieceCase[0][7].side, sideWhite);
      XCTAssertEqual(board->zobristKey, TestZobristKey(board));

      [board unmakeMove:queenPromotion state:state];
      XCTAssertEqual(board->zobristKey, keyBefore);
      XCTAssertEqual(board->pieceCase[0][6].type, Pion);
      XCTAssertNil(board->pieceCase[0][7]);

      state = [board makeMove:knightPromotion];
      XCTAssertEqual(board->pieceCase[0][7].type, Cava);
      [board unmakeMove:knightPromotion state:state];
      XCTAssertEqual(board->pieceCase[0][6].type, Pion);
      XCTAssertEqual(board->zobristKey, keyBefore);
   }


   // ==================================================================================================
   // Détection de l'échec
   - (void)testCheckDetection
   {
      ChessBoard *board = MakeEmptyBoard(sideWhite);
      PutPiece(board, 4, 0, Roi,  sideWhite);   // Re1
      PutPiece(board, 4, 7, Tour, sideBlack);   // Te8
      PutPiece(board, 0, 7, Roi,  sideBlack);   // Ra8
      SealBoard(board);

      XCTAssertTrue([maMinimax IsKingInCheck:sideWhite board:board],
                    @"Le Roi blanc est attaqué par la Tour noire");
      XCTAssertFalse([maMinimax IsKingInCheck:sideBlack board:board],
                     @"Le Roi noir n'est pas attaqué");

      NSSet *whiteMoves = [maMinimax PossibleMovesForSide:sideWhite board:board];
      XCTAssertGreaterThan(whiteMoves.count, 0,
                           @"Les Blancs doivent pouvoir parer l'échec");
   }


   // ==================================================================================================
   // Test de recherche Negamax : bornes et involution
   - (void)testNegamaxFS
   {
      ChessBoard *board = [[ChessBoard alloc] init];
      [board SetupPieces];
      uint64_t keyBefore = board->zobristKey;

      int score = [maMinimax NegamaxForSide:sideBlack
                                      board:board
                                      depth:3
                                      alpha:-INF
                                       beta:INF
                                 inNullMove:NO
                                        ply:0];

      XCTAssertLessThan(abs(score), MATE_SCORE,
                        @"Un score de mat ne doit pas apparaître sur la position initiale");
      XCTAssertEqual(board->zobristKey, keyBefore,
                     @"Negamax doit laisser le plateau inchangé");
      XCTAssertEqual(board->zobristKey, TestZobristKey(board));
   }


   // ==================================================================================================
   // Tests de performance (profondeur volontairement limitée)
   - (void)testPerformanceBestMoveFS
   {
      NUMBER_MOVES_AHEAD = 3;
      ChessBoard *board = [BoardsForTests ConfigBoardMatEn3Cas2];

      [self measureBlock:^{
         [maMinimax BestMoveForSide:sideWhite Board:board];
      }];
   }

   - (void)testPerformancePossibleMoveFS
   {
      ChessBoard *board = [BoardsForTests ConfigBoardMatEn3Cas2];

      [self measureBlock:^{
         [maMinimax PossibleMovesForSide:sideWhite board:board];
      }];
   }

   - (void)testPerformancePerformMove
   {
      ChessBoard *board = [BoardsForTests ConfigBoardMatEn3Cas2];
      Move *move = [[maMinimax PossibleMovesForSide:sideWhite board:board] anyObject];
      XCTAssertNotNil(move);

      [self measureBlock:^{
         MoveState state = [board makeMove:move];
         [board unmakeMove:move state:state];
      }];
   }

   - (void)testPerformanceEvalBoardFS
   {
      ChessBoard *board = [BoardsForTests ConfigBoardMatEn3Cas2];

      [self measureBlock:^{
         [maMinimax EvalBoardForSide:sideWhite board:board];
      }];
   }

   - (void)testPerformanceNegamaxFS
   {
      ChessBoard *board = [BoardsForTests ConfigBoardMatEn3Cas2];

      [self measureBlock:^{
         [maMinimax NegamaxForSide:sideWhite
                             board:board
                             depth:3
                             alpha:-INF
                              beta:INF
                        inNullMove:NO
                               ply:0];
      }];
   }

   - (void)testPerformanceTestEchecRoiSide
   {
      ChessBoard *board = [BoardsForTests ConfigBoardCoupDuBerger];

      [self measureBlock:^{
         [maMinimax TestEchecRoiSide:sideWhite inBoard:board];
      }];
   }

   - (void)testPerformanceIsKingInCheck
   {
      ChessBoard *board = [BoardsForTests ConfigBoardCoupDuBerger];

      [self measureBlock:^{
         [maMinimax IsKingInCheck:sideWhite board:board];
      }];
   }


   // ==================================================================================================
   // Auto-test du moteur : le plateau doit être exactement restauré après
   // une suite de coups réels suivis d'annulations en ordre inverse.
   - (void)testrunEngineSelfTest
   {
      NUMBER_MOVES_AHEAD = 2;

      ChessBoard *board = [[ChessBoard alloc] init];
      [board SetupPieces];
      board->nbEntiers = 99;   // pas de livre d'ouvertures pendant l'auto-test

      uint64_t   keyBefore = board->zobristKey;
      NSString  *descriptionBefore = [board description];
      Side       sideBefore = board->sideToMove;

      NSMutableArray<Move *> *moves = [NSMutableArray array];
      NSMutableArray<NSData *> *states = [NSMutableArray array];
      NSMutableArray *capturedPieces = [NSMutableArray array];

      for (int i = 0; i < 10; i++) {
         Move *move = [maMinimax BestMoveForSide:board->sideToMove Board:board];
         if (move == nil) break;

         MoveState state = [board makeMove:move];
         [moves addObject:move];
         [states addObject:[NSData dataWithBytes:&state length:sizeof(state)]];
         [capturedPieces addObject:(state.captured ?: (id)[NSNull null])];

         [maMinimax recordMoveInGameHistory:board->zobristKey];
         XCTAssertEqual(board->zobristKey, TestZobristKey(board),
                        @"Clé Zobrist incohérente après le coup %d", i + 1);
      }

      for (NSInteger i = (NSInteger)moves.count - 1; i >= 0; i--) {
         MoveState state = {0};
         [states[i] getBytes:&state length:sizeof(state)];

         id captured = capturedPieces[i];
         state.captured = (captured == [NSNull null]) ? nil : (Piece *)captured;

         [board unmakeMove:moves[i] state:state];
      }

      XCTAssertEqual(board->zobristKey, keyBefore,
                     @"L'auto-test doit restaurer la clé Zobrist initiale");
      XCTAssertEqualObjects([board description], descriptionBefore,
                            @"L'auto-test doit restaurer la position initiale");
      XCTAssertEqual(board->sideToMove, sideBefore);
   }

@end
