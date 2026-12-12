//  ChessTests.h
//  ChessTests
//  Created by MortyMars on 22/04/2022.
//  Updated for the current engine API (2026).


#import <XCTest/XCTest.h>
#import <Foundation/Foundation.h>

#import "Minimax.h"
#import "Minimax+GenMoves.h"
#import "ChessBoard.h"
#import "ChessBoard+MakeMoves.h"
#import "Move.h"
#import "Pos.h"
#import "RuleBook.h"
#import "MoveToStr.h"
#import "Piece.h"
#import "Util.h"
#import "Zobrist.h"


@interface ChessTests : XCTestCase

@end
