// EngineBench.m
// Petit outil en ligne de commande permettant de mesurer et de vérifier le moteur
// sans lancer l'interface. Il sert de "banc d'essai" reproductible :
// même FEN, même profondeur, mêmes réglages.
//
// Compilation : voir Tools/bench.sh (à exécuter depuis le dossier Objective-Chess).
// Exemples :
//   ./Tools/bench.sh "FEN" 6 4
//   ./Tools/bench.sh selftest

#import <Foundation/Foundation.h>
#import "Minimax.h"
#import "Minimax+GenMoves.h"
#import "ChessBoard.h"
#import "ChessBoard+MakeMoves.h"
#import "Zobrist.h"
#import "Util.h"
#import "MoveToStr.h"

// ---------------------------------------------------------------------------------------------
// Petites fonctions utilitaires de lecture FEN, volontairement limitées au strict nécessaire.
// ---------------------------------------------------------------------------------------------
static int pieceTypeFromFEN(unichar c) {
    switch (c) {
        case 'p': case 'P': return Pion;
        case 'n': case 'N': return Cava;
        case 'b': case 'B': return Fou;
        case 'r': case 'R': return Tour;
        case 'q': case 'Q': return Dame;
        case 'k': case 'K': return Roi;
        default: return Invalide;
    }
}

// Charge une position FEN dans un ChessBoard et met à jour TOUT l'état moteur :
// plateau, trait, droits de roque, cible e.p., compteurs et clé Zobrist.
static void loadFEN(ChessBoard *board, NSString *fen) {
    // On repart d'un plateau vide.
    for (int x = 0; x < 8; x++) {
        for (int y = 0; y < 8; y++) {
            board->pieceCase[x][y] = nil;
        }
    }

    NSArray<NSString *> *fields = [fen componentsSeparatedByString:@" "];
    NSString *placement = fields.count > 0 ? fields[0] : @"";
    NSString *sideField = fields.count > 1 ? fields[1] : @"w";
    NSString *castleField = fields.count > 2 ? fields[2] : @"-";
    NSString *epField = fields.count > 3 ? fields[3] : @"-";

    int rank = 7;
    int file = 0;
    for (NSUInteger i = 0; i < placement.length; i++) {
        unichar c = [placement characterAtIndex:i];
        if (c == '/') {
            rank--;
            file = 0;
            continue;
        }
        if (c >= '1' && c <= '8') {
            file += (int)(c - '0');
            continue;
        }
        int type = pieceTypeFromFEN(c);
        if (type != Invalide && file >= 0 && file < 8 && rank >= 0 && rank < 8) {
            Side side = (c >= 'a' && c <= 'z') ? sideBlack : sideWhite;
            board->pieceCase[file][rank] = [[Piece alloc] initWithType:(PieceType)type side:side];
            file++;
        }
    }

    board->sideToMove = ([sideField isEqualToString:@"b"]) ? sideBlack : sideWhite;

    // Droits de roque : bit0=K, bit1=Q, bit2=k, bit3=q.
    uint8_t rights = 0;
    if ([castleField containsString:@"K"]) rights |= 0b0001;
    if ([castleField containsString:@"Q"]) rights |= 0b0010;
    if ([castleField containsString:@"k"]) rights |= 0b0100;
    if ([castleField containsString:@"q"]) rights |= 0b1000;
    board->castlingRights = rights;

    // Cible en passant : une lettre de colonne, ou "-".
    board->enPassantFile = -1;
    if (epField.length > 0 && [epField characterAtIndex:0] != '-') {
        unichar c = [epField characterAtIndex:0];
        if (c >= 'a' && c <= 'h') board->enPassantFile = (int8_t)(c - 'a');
    }

    board->nbDemis = fields.count > 4 ? [fields[4] intValue] : 0;
    board->nbEntiers = fields.count > 5 ? MAX(1, [fields[5] intValue]) : 1;

    // Le moteur utilise numMoves pour savoir si un pion peut avancer de deux cases
    // et si un roi/une tour a encore le droit de roquer. On reconstruit cette information
    // à partir de la position et des droits de roque du FEN.
    for (int x = 0; x < 8; x++) {
        for (int y = 0; y < 8; y++) {
            Piece *p = board->pieceCase[x][y];
            if (!p) continue;
            if (p.type == Pion) {
                BOOL onStartRank = (p.side == sideWhite) ? (y == 1) : (y == 6);
                p.numMoves = onStartRank ? 0 : 1;
            } else if (p.type == Roi) {
                BOOL onHome = (p.side == sideWhite) ? (x == 4 && y == 0) : (x == 4 && y == 7);
                BOOL hasRight = (p.side == sideWhite) ? ((rights & 0b0011) != 0)
                                                      : ((rights & 0b1100) != 0);
                p.numMoves = (onHome && hasRight) ? 0 : 1;
            } else if (p.type == Tour) {
                BOOL canK = (p.side == sideWhite) ? (rights & 0b0001) : (rights & 0b0100);
                BOOL canQ = (p.side == sideWhite) ? (rights & 0b0010) : (rights & 0b1000);
                BOOL homeK = (p.side == sideWhite) ? (x == 7 && y == 0) : (x == 7 && y == 7);
                BOOL homeQ = (p.side == sideWhite) ? (x == 0 && y == 0) : (x == 0 && y == 7);
                p.numMoves = ((homeK && canK) || (homeQ && canQ)) ? 0 : 1;
            } else {
                p.numMoves = 1;
            }
        }
    }

    board.lastMove = nil;

    [board recomputeZobristKey];
    [board recomputeKingSquares];
}

// ---------------------------------------------------------------------------------------------
// Perft : compte les feuilles légales à une profondeur donnée. C'est un test de référence
// classique pour vérifier que make/unmake, les promotions, le roque et la prise e.p. sont sains.
// ---------------------------------------------------------------------------------------------
static uint64_t perft(Minimax *engine, ChessBoard *board, int depth) {
    if (depth <= 0) return 1;

    NSMutableArray<Move *> *moves = [NSMutableArray arrayWithCapacity:64];
    [engine GenMovesForSide:board->sideToMove board:board into:moves];

    uint64_t total = 0;
    for (Move *m in moves) {
        Side movingSide = board->sideToMove;
        MoveState st = [board makeMove:m];
        if (![engine IsKingInCheck:movingSide board:board]) {
            total += perft(engine, board, depth - 1);
        }
        [board unmakeMove:m state:st];
    }
    return total;
}

// ---------------------------------------------------------------------------------------------
// Auto-tests de non-régression.
// ---------------------------------------------------------------------------------------------
static int selfTestFailures = 0;

static void check(BOOL condition, NSString *label) {
    if (!condition) {
        selfTestFailures++;
        NSLog(@"❌ ÉCHEC  : %@", label);
    } else {
        NSLog(@"✅ OK     : %@", label);
    }
}

static void runSelfTests(Minimax *engine) {
    // 1) Perft de la position initiale.
    ChessBoard *b = [[ChessBoard alloc] init];
    loadFEN(b, @"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1");
    uint64_t p = perft(engine, b, 4);
    check(p == 197281, [NSString stringWithFormat:@"Perft(4) initial = 197281 (obtenu %llu)", p]);

    // 2) Perft de Kiwipete (roque, e.p., clouages).
    loadFEN(b, @"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1");
    uint64_t kp = perft(engine, b, 3);
    check(kp == 97862, [NSString stringWithFormat:@"Perft(3) Kiwipete = 97862 (obtenu %llu)", kp]);

    // 2bis) Trois autres positions de référence de Chess Programming Wiki.
    loadFEN(b, @"8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1");
    uint64_t p3 = perft(engine, b, 3);
    check(p3 == 2812, [NSString stringWithFormat:@"Perft(3) position 3 = 2812 (obtenu %llu)", p3]);

    loadFEN(b, @"r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1");
    uint64_t p4 = perft(engine, b, 3);
    check(p4 == 9467, [NSString stringWithFormat:@"Perft(3) position 4 = 9467 (obtenu %llu)", p4]);

    loadFEN(b, @"rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8");
    uint64_t p5 = perft(engine, b, 3);
    check(p5 == 62379, [NSString stringWithFormat:@"Perft(3) position 5 = 62379 (obtenu %llu)", p5]);

    // 3) Promotion : quatre choix générés + clé Zobrist exacte après make/unmake.
    loadFEN(b, @"4k3/P7/8/8/8/8/8/4K3 w - - 0 1");
    uint64_t keyBeforePromo = b->zobristKey;
    NSMutableArray<Move *> *promos = [NSMutableArray arrayWithCapacity:16];
    [engine GenMovesForSide:sideWhite board:b into:promos];

    int promoCount = 0;
    Move *underPromo = nil;
    for (Move *m in promos) {
        if (m.isPromotion && m.fromSquare == SQ(0, 6) && m.toSquare == SQ(0, 7)) {
            promoCount++;
            if (m.promotionType == Cava) underPromo = m;
        }
    }
    check(promoCount == 4, [NSString stringWithFormat:@"Quatre promotions générées (obtenu %d)", promoCount]);
    check(underPromo != nil, @"Promotion en Cavalier présente");

    if (underPromo) {
        MoveState st = [b makeMove:underPromo];
        uint64_t keyAfterMake = b->zobristKey;
        [b recomputeZobristKey];
        check(keyAfterMake == b->zobristKey, @"Clé Zobrist correcte après sous-promotion");
        [b unmakeMove:underPromo state:st];
        check(b->zobristKey == keyBeforePromo, @"Clé Zobrist restaurée après unmake de promotion");
    }

    // 4) Coup nul : le trait bascule, l'e.p. disparaît, la clé est cohérente, puis tout revient.
    loadFEN(b, @"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1");
    uint64_t keyBeforeNull = b->zobristKey;
    Side sideBeforeNull = b->sideToMove;
    int8_t epBeforeNull = b->enPassantFile;

    MoveState nullState = [b makeNullMove];
    check(b->sideToMove != sideBeforeNull, @"Coup nul : bascule du trait");
    check(b->enPassantFile == -1, @"Coup nul : cible e.p. effacée");
    uint64_t keyAfterNull = b->zobristKey;
    [b recomputeZobristKey];
    check(keyAfterNull == b->zobristKey, @"Coup nul : clé Zobrist cohérente");
    [b unmakeNullMove:nullState];
    check(b->zobristKey == keyBeforeNull, @"Coup nul : clé restaurée");
    check(b->sideToMove == sideBeforeNull, @"Coup nul : trait restauré");
    check(b->enPassantFile == epBeforeNull, @"Coup nul : cible e.p. restaurée");

    // 5) FEN avec trait aux Noirs : le moteur doit respecter le trait.
    loadFEN(b, @"4k3/8/8/8/8/8/8/4K2R b - - 0 1");
    check(b->sideToMove == sideBlack, @"FEN : trait aux Noirs respecté");

    // 6) Triple répétition : la position de départ compte comme une occurrence.
    uint64_t repKey = 0x1234567890ABCDEFULL;
    [engine resetGameHistoryWithPosition:repKey];
    check(![engine isThreefoldRepetition:repKey],
          @"Répétition : une occurrence ne suffit pas");
    [engine recordMoveInGameHistory:repKey];
    check(![engine isThreefoldRepetition:repKey],
          @"Répétition : deux occurrences ne suffisent pas");
    [engine recordMoveInGameHistory:repKey];
    check([engine isThreefoldRepetition:repKey],
          @"Répétition : trois occurrences = partie nulle");
    [engine resetGameHistory];

    // 7) Numérotation de la liste des coups : elle doit repartir du numéro
    // demandé (cas d'un diagramme) et non continuer la partie précédente.
    sideCourant = sideWhite;
    stringCoupsPartie = @"";
    numCoup = 5;
    [MoveToStr MettreEnFormeChaine:@"e4" Protagoniste:@"B"];
    check([stringCoupsPartie hasPrefix:@"5."],
          @"Numérotation : le 1er coup Blancs porte le n° demandé");
    check(numCoup == 6,
          @"Numérotation : le coup Blancs suivant portera 6");
    sideCourant = sideBlack;
    [MoveToStr MettreEnFormeChaine:@"e5" Protagoniste:@"N"];
    check([stringCoupsPartie rangeOfString:@"\t\t"].location != NSNotFound,
          @"Numérotation : le coup Noirs est aligné sans nouveau numéro");
    sideCourant = sideWhite;
    [MoveToStr MettreEnFormeChaine:@"Nf3" Protagoniste:@"B"];
    check([stringCoupsPartie rangeOfString:@"\n6."].location != NSNotFound,
          @"Numérotation : le coup Blancs suivant porte le n° 6");
    check(numCoup == 7,
          @"Numérotation : le compteur avance d'un coup complet");
    stringCoupsPartie = @"";
    numCoup = 30;
    sideCourant = sideBlack;
    [MoveToStr MettreEnFormeChaine:@"e5" Protagoniste:@"N"];
    check([stringCoupsPartie hasPrefix:@"30."],
          @"Numérotation : diagramme avec trait aux Noirs affiche son n°");
    check(numCoup == 31,
          @"Numérotation : le coup Blancs suivant portera 31");
    stringCoupsPartie = @"";
    numCoup = 1;
    sideCourant = sideWhite;

    NSLog(@"---------------------------------------------------------");
    if (selfTestFailures == 0) {
        NSLog(@"🎉 Tous les auto-tests sont passés.");
    } else {
        NSLog(@"⚠️ %d auto-test(s) en échec.", selfTestFailures);
    }
}

static void runDivide(Minimax *engine, ChessBoard *board, int depth) {
    NSMutableArray<Move *> *moves = [NSMutableArray arrayWithCapacity:64];
    [engine GenMovesForSide:board->sideToMove board:board into:moves];
    uint64_t total = 0;
    for (Move *m in moves) {
        Side movingSide = board->sideToMove;
        MoveState st = [board makeMove:m];
        uint64_t n = 0;
        if (![engine IsKingInCheck:movingSide board:board]) {
            n = perft(engine, board, depth - 1);
        }
        [board unmakeMove:m state:st];
        total += n;
        NSLog(@"%@ : %llu", m, n);
    }
    NSLog(@"TOTAL : %llu", total);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        InitZobrist();

        sideJoueur = sideWhite;
        sideIA = sideBlack;
        sideCourant = sideWhite;
        modeAuto = NO;
        partieLancee = YES;
        monConnecteur = nil;
        maMinimax = [[Minimax alloc] init];

        if (argc > 1 && strcmp(argv[1], "selftest") == 0) {
            runSelfTests(maMinimax);
            return selfTestFailures == 0 ? 0 : 1;
        }

        if (argc > 1 && strcmp(argv[1], "divide") == 0) {
            NSString *dFen = argc > 2 ? [NSString stringWithUTF8String:argv[2]]
                                      : @"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1";
            int dDepth = argc > 3 ? atoi(argv[3]) : 3;
            ChessBoard *db = [[ChessBoard alloc] init];
            loadFEN(db, dFen);
            runDivide(maMinimax, db, dDepth);
            return 0;
        }

        NSString *fen = @"r2q1rk1/pp2ppbp/2np1np1/8/3NP3/2N1BP2/PPPQ2PP/2KR3R w - - 0 11";
        int depth = 5;
        int perftDepth = 0;

        if (argc > 1) fen = [NSString stringWithUTF8String:argv[1]];
        if (argc > 2) depth = atoi(argv[2]);
        if (argc > 3) perftDepth = atoi(argv[3]);

        ChessBoard *board = [[ChessBoard alloc] init];
        loadFEN(board, fen);
        NUMBER_MOVES_AHEAD = depth;

        NSLog(@"FEN       : %@", fen);
        NSLog(@"Trait     : %@", board->sideToMove == sideWhite ? @"Blancs" : @"Noirs");
        NSLog(@"Zobrist   : %llx", board->zobristKey);

        if (perftDepth > 0) {
            NSDate *t0 = [NSDate date];
            uint64_t nodes = perft(maMinimax, board, perftDepth);
            double sec = -[t0 timeIntervalSinceNow];
            NSLog(@"Perft(%d) : %llu nœuds en %.3f s (%.0f n/s)",
                  perftDepth, nodes, sec, sec > 0 ? nodes / sec : 0);
        }

        NSDate *t0 = [NSDate date];
        Move *best = [maMinimax BestMoveForSide:board->sideToMove Board:board];
        double sec = -[t0 timeIntervalSinceNow];
        NSLog(@"Meilleur coup : %@ (score=%d)", best, maMinimax->_idBestScore);
        NSLog(@"Temps : %.3f s, nœuds : %llu, NPS : %.0f",
              sec, maMinimax->nodes, sec > 0 ? maMinimax->nodes / sec : 0);
    }
    return 0;
}
