// ChessBoard.h
// chess
// Initial code by Andrew Wang on 15/07/2013
// Refactoring by MortyMars early 2026


#import "MoveToStr.h"
#import "Pos.h"
#import "Util.h"
#import "Minimax.h"


@class Piece, Move, Pos;

typedef struct {
    Piece      *captured;     // pièce capturée lors du move (ou nil s'il n'y en a pas)
    PieceType  oldType;       // type de la pièce déplacée avant sa promotion
    BOOL       wasPromotion;
    BOOL       wasEnPassant;
    int        enPassantX;    // coordonnée X du pion capturé e.p.
    int        enPassantY;    // ---------- Y --------------------
   
    // ajouts TT - Zobrist
    uint8_t    oldCastleRights;  // anciens droits de roque
    int8_t     oldEnPassantFile; // ancienne colonne de prise en passant
} MoveState;


/* Déclaration de la Classe ChessBoard qui dérive de NSObject et qui adopte le protocole <NSCopying>,
ce qui permettra notamment de faire des copies d'objets ChessBoard, ...ce dont nous avons besoin  */
@interface ChessBoard : NSObject <NSCopying>

   {
      /* Variable d'instance (iVars) -tableau à 2 dimensions- désignant la pièce en case [x] [y]
      Déclarée publique pour pouvoir y accéder via l'opérateur '->' dans d'autres classes     */
      @public Piece *pieceCase[8][8];
      
      /* Autres variables d'instances, créées pour stocker les valeurs liées à la 'Status Bar' */
      @public NSString *strRoque;
      @public NSString *strCibleEP;
      @public int       nbDemis;
      @public int       nbEntiers;
   
      // Ajout d'iVars pour Table de Transposition (TT)
      @public uint64_t  zobristKey;       // clé Zobrist 64 bits
      @public uint8_t   castlingRights;   // bit1 vaut 1 : K,bit2 vaut 2 : Q, bit3 vaut 4 : k et bit4 vaut 8 : q
                                          // 15 -> qkQK
      @public int8_t    enPassantFile;    // -1 ou 0..7
      @public Side      sideToMove;

      /* Cache des positions des rois, indexé par la valeur de 'Side'
      (0 = invalid, 1 = Noirs, 2 = Blancs). Ce cache évite de reparcourir
      les 64 cases à chaque appel de IsKingInCheck, qui est très fréquent
      pendant la recherche. Il est maintenu par make/unmake et reconstruit
      automatiquement s'il devient incohérent. */
      @public int       kingX[3];
      @public int       kingY[3];
   }

   // 'lastmove' est le dernier move réalisé, déclaré ici, mais défini dans 'PerformMove'
   @property (nonatomic, strong) Move *lastMove;

   // Pile des états sauvegardés avant chaque coup réel, utilisée par 'Take Back'
   @property (nonatomic, strong) NSMutableArray<NSDictionary *> *undoStack;

   // Sauvegarde / restauration de l'état courant pour les annulations successives
   -(void)saveUndoState;
   -(void)resetUndoHistory;
   -(void)TakeBackMove:(id)sender;

   // Méthodes (d'instance)
   -(id)         init;

   -(void)       SetupPieces;

   -(Piece *)    piece_colX:(int)x
                      rangY:(int)y;

   -(Piece *)    pieceAtPos:(Pos *)pos;

   -(Piece *)    MovePieceDeStart:(Pos *)start
                            ADest:(Pos *)dest;

   -(void)       PerformMove:(Move *)move;

   -(id)         copyWithZone:(NSZone *)zone;

   -(NSString *) description;

   // Recalcule entièrement la clé Zobrist à partir du plateau et de l'état courant.
   // Utile après un chargement de FEN ou une modification directe des pièces.
   -(void)       recomputeZobristKey;

   // Reconstruit le cache des positions des rois en balayant les 64 cases.
   -(void)       recomputeKingSquares;

   -(void)       PremCoupAIBlancs;

   -(PieceType)  SelectPromoPionForSide:(Side)side;

   -(void)       CalculerStrRoque;

   -(void)       DeterminerCibleEP:(Move *)move;

   -(void)       CompterDemiCoups:(Move *)move;

   -(void)       ProposerNulle50Coups;

   -(void)       AlertePartieNulle;

   /* Vérifie la triple répétition de la position courante. Si elle est
   constatée, termine la partie comme nulle (message, liste des coups,
   arrêt de l'IA) et renvoie YES. */
   -(BOOL)       VerifierTripleRepetition;

   -(Move *)     buildMoveFrom:(Pos *)start
                            to:(Pos *)dest
                         board:(ChessBoard *)board;

   // Ajout des Méthodes IBAction liées à l'utilisation des menus et boutons
   // Modes de jeu
   -(IBAction)NewPartieJoueurBlancs:(id)sender;
   -(IBAction)NewPartieJoueurNoirs:(id)sender;
   -(IBAction)RetournerBoard:(id)sender;

   // Proposer un (bon) coup au Joueur
   -(IBAction)onHintButtonClicked:(id)sender;

   // Activer /Désactiver l'IA
   -(IBAction)PlayAutoOnOff:(id)sender;

   @property (weak) IBOutlet NSButton *buttonAuto;

@end
