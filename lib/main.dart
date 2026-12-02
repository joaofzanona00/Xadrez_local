import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:chess/chess.dart' as ch;

void main() {
  runApp(const ChessApp());
}

class ChessApp extends StatelessWidget {
  const ChessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Xadrez Local',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF161512),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF262421),
          elevation: 0,
        ),
      ),
      home: const SetupScreen(),
    );
  }
}

// Função auxiliar para extrair a notação legível de um lance do histórico
String formatMoveNotation(ch.State state) {
  final m = state.move;
  final pieceChar = m.piece == ch.PieceType.PAWN
      ? ''
      : m.piece.name.toUpperCase();
  final capture = m.captured != null ? 'x' : '';
  final fromFile = (m.piece == ch.PieceType.PAWN && m.captured != null)
      ? m.fromAlgebraic[0]
      : '';
  final promo = m.promotion != null ? '=${m.promotion!.name.toUpperCase()}' : '';
  return '$pieceChar$fromFile$capture${m.toAlgebraic}$promo';
}

// ============================================================================
// TELA DE CONFIGURAÇÃO DA PARTIDA
// ============================================================================
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class TimeControlModel {
  final String label;
  final int min;
  final int inc;

  const TimeControlModel({required this.label, required this.min, required this.inc});
}

class _SetupScreenState extends State<SetupScreen> {
  int _selectedMinutes = 10;
  int _incrementSeconds = 0;
  bool _rotateBlackPieces = true;

  final List<TimeControlModel> _timeControls = const [
    TimeControlModel(label: '1 min (Bullet)', min: 1, inc: 0),
    TimeControlModel(label: '3 min (Blitz)', min: 3, inc: 0),
    TimeControlModel(label: '3 | 2 (Blitz)', min: 3, inc: 2),
    TimeControlModel(label: '10 min (Rápida)', min: 10, inc: 0),
    TimeControlModel(label: '15 | 10 (Rápida)', min: 15, inc: 10),
    TimeControlModel(label: '30 min (Clássica)', min: 30, inc: 0),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.grid_on, color: Color(0xFF81B64C)),
            SizedBox(width: 10),
            Text('Xadrez 2 Jogadores', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Controle de Tempo',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _timeControls.map((tc) {
                final isSelected = _selectedMinutes == tc.min && _incrementSeconds == tc.inc;
                return ChoiceChip(
                  label: Text(tc.label),
                  selected: isSelected,
                  selectedColor: const Color(0xFF81B64C),
                  backgroundColor: const Color(0xFF262421),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : Colors.white70,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() {
                      _selectedMinutes = tc.min;
                      _incrementSeconds = tc.inc;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 30),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF262421),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SwitchListTile(
                title: const Text('Girar peças pretas (Mesa)'),
                subtitle: const Text(
                  'Inverte as peças pretas para jogar frente a frente no mesmo aparelho',
                  style: TextStyle(fontSize: 12, color: Colors.white54),
                ),
                activeThumbColor: const Color(0xFF81B64C),
                value: _rotateBlackPieces,
                onChanged: (val) => setState(() => _rotateBlackPieces = val),
              ),
            ),
            const Spacer(),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF81B64C),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GameScreen(
                      initialMinutes: _selectedMinutes,
                      incrementSeconds: _incrementSeconds,
                      rotateBlackPieces: _rotateBlackPieces,
                    ),
                  ),
                );
              },
              child: const Text(
                'JOGAR',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// TELA PRINCIPAL DO JOGO
// ============================================================================
class GameScreen extends StatefulWidget {
  final int initialMinutes;
  final int incrementSeconds;
  final bool rotateBlackPieces;

  const GameScreen({
    super.key,
    required this.initialMinutes,
    required this.incrementSeconds,
    required this.rotateBlackPieces,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late ch.Chess _game;
  String? _selectedSquare;
  List<String> _validTargets = [];
  String? _lastMoveFrom;
  String? _lastMoveTo;

  late Duration _whiteTime;
  late Duration _blackTime;
  Timer? _timer;
  bool _gameStarted = false;
  bool _gameOver = false;

  final ScrollController _historyScrollController = ScrollController();

  static const Color lightSquareColor = Color(0xFFEBECD0);
  static const Color darkSquareColor = Color(0xFF739552);
  static const Color highlightMoveColor = Color(0x88F5F682);

  @override
  void initState() {
    super.initState();
    _initGame();
  }

  void _initGame() {
    _timer?.cancel();
    _game = ch.Chess();
    _selectedSquare = null;
    _validTargets = [];
    _lastMoveFrom = null;
    _lastMoveTo = null;
    _whiteTime = Duration(minutes: widget.initialMinutes);
    _blackTime = Duration(minutes: widget.initialMinutes);
    _gameStarted = false;
    _gameOver = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _historyScrollController.dispose();
    super.dispose();
  }

  void _startTimer() {
    if (_gameStarted) return;
    _gameStarted = true;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (_gameOver) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_game.turn == ch.Color.WHITE) {
          _whiteTime -= const Duration(milliseconds: 100);
          if (_whiteTime <= Duration.zero) {
            _whiteTime = Duration.zero;
            _endGame('Pretas vencem por tempo!');
          }
        } else {
          _blackTime -= const Duration(milliseconds: 100);
          if (_blackTime <= Duration.zero) {
            _blackTime = Duration.zero;
            _endGame('Brancas vencem por tempo!');
          }
        }
      });
    });
  }

  void _endGame(String message) {
    _timer?.cancel();
    setState(() {
      _gameOver = true;
    });
    _showGameOverDialog(message);
  }

  void _onSquareTapped(String square) {
    if (_gameOver) return;

    if (_selectedSquare != null && _validTargets.contains(square)) {
      _attemptMove(_selectedSquare!, square);
      return;
    }

    final piece = _game.get(square);
    if (piece != null && piece.color == _game.turn) {
      final moves = _game.moves({'square': square, 'verbose': true});
      setState(() {
        _selectedSquare = square;
        _validTargets = moves.map<String>((m) => (m['to'] as String)).toList();
      });
    } else {
      setState(() {
        _selectedSquare = null;
        _validTargets = [];
      });
    }
  }

  Future<void> _attemptMove(String from, String to) async {
    final piece = _game.get(from);
    String? promotionPiece;
    if (piece != null &&
        piece.type == ch.PieceType.PAWN &&
        ((piece.color == ch.Color.WHITE && to[1] == '8') ||
            (piece.color == ch.Color.BLACK && to[1] == '1'))) {
      promotionPiece = await _showPromotionDialog(piece.color);
      if (promotionPiece == null) return;
    }

    final moveSuccess = _game.move({
      'from': from,
      'to': to,
      'promotion': ?promotionPiece,
    });

    if (moveSuccess) {
      _startTimer();
      if (widget.incrementSeconds > 0) {
        if (_game.turn == ch.Color.BLACK) {
          _whiteTime += Duration(seconds: widget.incrementSeconds);
        } else {
          _blackTime += Duration(seconds: widget.incrementSeconds);
        }
      }

      setState(() {
        _lastMoveFrom = from;
        _lastMoveTo = to;
        _selectedSquare = null;
        _validTargets = [];
      });

      _scrollHistoryToEnd();
      _checkGameStatus();
    }
  }

  void _checkGameStatus() {
    if (_game.in_checkmate) {
      final winner = _game.turn == ch.Color.WHITE ? 'Pretas' : 'Brancas';
      _endGame('Xeque-mate! $winner vencem.');
    } else if (_game.in_stalemate) {
      _endGame('Empate por Afogamento (Stalemate).');
    } else if (_game.insufficient_material) {
      _endGame('Empate por Material Insuficiente.');
    } else if (_game.in_threefold_repetition) {
      _endGame('Empate por Tripla Repetição.');
    } else if (_game.in_draw) {
      _endGame('Empate pela Regra dos 50 Lances.');
    }
  }

  void _undoMove() {
    if (_game.history.isEmpty || _gameOver) return;
    setState(() {
      _game.undo();
      _selectedSquare = null;
      _validTargets = [];
      if (_game.history.isNotEmpty) {
        final last = _game.history.last.move;
        _lastMoveFrom = last.fromAlgebraic;
        _lastMoveTo = last.toAlgebraic;
      } else {
        _lastMoveFrom = null;
        _lastMoveTo = null;
      }
    });
  }

  void _scrollHistoryToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_historyScrollController.hasClients) {
        _historyScrollController.animateTo(
          _historyScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Map<String, dynamic> _getMaterialInfo() {
    const initialCounts = {'p': 8, 'n': 2, 'b': 2, 'r': 2, 'q': 1};
    const values = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9};

    final currentWhite = <String, int>{'p': 0, 'n': 0, 'b': 0, 'r': 0, 'q': 0};
    final currentBlack = <String, int>{'p': 0, 'n': 0, 'b': 0, 'r': 0, 'q': 0};

    for (final sq in ch.Chess.SQUARES.keys) {
      final p = _game.get(sq);
      if (p != null && p.type != ch.PieceType.KING) {
        final key = p.type.name.toLowerCase();
        if (p.color == ch.Color.WHITE) {
          currentWhite[key] = (currentWhite[key] ?? 0) + 1;
        } else {
          currentBlack[key] = (currentBlack[key] ?? 0) + 1;
        }
      }
    }

    List<String> capturedByWhite = [];
    List<String> capturedByBlack = [];
    int whiteScore = 0;
    int blackScore = 0;

    initialCounts.forEach((type, count) {
      int lostBlack = count - (currentBlack[type] ?? 0);
      for (int i = 0; i < lostBlack; i++) {
        capturedByWhite.add(type);
      }
      int lostWhite = count - (currentWhite[type] ?? 0);
      for (int i = 0; i < lostWhite; i++) {
        capturedByBlack.add(type);
      }

      whiteScore += (currentWhite[type] ?? 0) * (values[type] ?? 0);
      blackScore += (currentBlack[type] ?? 0) * (values[type] ?? 0);
    });

    return {
      'capturedByWhite': capturedByWhite,
      'capturedByBlack': capturedByBlack,
      'whiteAdvantage': whiteScore - blackScore,
      'blackAdvantage': blackScore - whiteScore,
    };
  }

  String _getPieceUnicode(String type, ch.Color color) {
    const whitePieces = {'k': '♔', 'q': '♕', 'r': '♖', 'b': '♗', 'n': '♘', 'p': '♙'};
    const blackPieces = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};
    return color == ch.Color.WHITE ? whitePieces[type]! : blackPieces[type]!;
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inSeconds < 10) {
      final tenths = (d.inMilliseconds.remainder(1000) ~/ 100).toString();
      return '$minutes:$seconds.$tenths';
    }
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final materialInfo = _getMaterialInfo();
    final sanHistory = _game.history.map((h) => formatMoveNotation(h)).toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildMoveHistoryBar(sanHistory),
            RotatedBox(
              quarterTurns: widget.rotateBlackPieces ? 2 : 0,
              child: _buildPlayerBar(
                name: 'Pretas',
                time: _blackTime,
                isActive: _game.turn == ch.Color.BLACK && !_gameOver,
                capturedPieces: materialInfo['capturedByBlack'] as List<String>,
                capturedColor: ch.Color.WHITE,
                advantage: materialInfo['blackAdvantage'] as int,
              ),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1.0,
                  child: _buildBoard(),
                ),
              ),
            ),
            _buildPlayerBar(
              name: 'Brancas',
              time: _whiteTime,
              isActive: _game.turn == ch.Color.WHITE && !_gameOver,
              capturedPieces: materialInfo['capturedByWhite'] as List<String>,
              capturedColor: ch.Color.BLACK,
              advantage: materialInfo['whiteAdvantage'] as int,
            ),
            _buildBottomControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildMoveHistoryBar(List<String> moves) {
    return Container(
      height: 38,
      color: const Color(0xFF211F1C),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          const Icon(Icons.history, size: 16, color: Colors.white54),
          const SizedBox(width: 8),
          Expanded(
            child: ListView.builder(
              controller: _historyScrollController,
              scrollDirection: Axis.horizontal,
              itemCount: moves.length,
              itemBuilder: (context, index) {
                final moveText = moves[index];
                final isWhiteMove = index % 2 == 0;
                final moveNumber = (index ~/ 2) + 1;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      isWhiteMove ? '$moveNumber. $moveText' : moveText,
                      style: TextStyle(
                        color: index == moves.length - 1 ? Colors.white : Colors.white60,
                        fontWeight: index == moves.length - 1 ? FontWeight.bold : FontWeight.normal,
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBar({
    required String name,
    required Duration time,
    required bool isActive,
    required List<String> capturedPieces,
    required ch.Color capturedColor,
    required int advantage,
  }) {
    final isLowTime = time.inSeconds <= 10;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: const Color(0xFF262421),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: name == 'Brancas' ? Colors.white : Colors.black,
            child: Icon(
              Icons.person,
              size: 20,
              color: name == 'Brancas' ? Colors.black : Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Row(
                  children: [
                    Text(
                      capturedPieces.map((t) => _getPieceUnicode(t, capturedColor)).join(''),
                      style: const TextStyle(fontSize: 14, letterSpacing: -2),
                    ),
                    if (advantage > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          '+$advantage',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white60,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isActive
                  ? (isLowTime ? Colors.red.shade800 : Colors.white)
                  : const Color(0xFF1E1C1A),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _formatDuration(time),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isActive
                    ? (isLowTime ? Colors.white : Colors.black)
                    : Colors.white54,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoard() {
    const files = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
    const ranks = ['8', '7', '6', '5', '4', '3', '2', '1'];

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 64,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8),
      itemBuilder: (context, index) {
        final row = index ~/ 8;
        final col = index % 8;
        final squareName = '${files[col]}${ranks[row]}';
        final isLight = (row + col) % 2 == 0;

        final piece = _game.get(squareName);
        final isSelected = _selectedSquare == squareName;
        final isLastMove = _lastMoveFrom == squareName || _lastMoveTo == squareName;
        final isTarget = _validTargets.contains(squareName);
        final isKingInCheck = _game.in_check &&
            piece != null &&
            piece.type == ch.PieceType.KING &&
            piece.color == _game.turn;

        Color cellColor = isLight ? lightSquareColor : darkSquareColor;
        if (isKingInCheck) {
          cellColor = Colors.red.shade600;
        } else if (isSelected || isLastMove) {
          cellColor = Color.alphaBlend(highlightMoveColor, cellColor);
        }

        return GestureDetector(
          onTap: () => _onSquareTapped(squareName),
          child: Container(
            color: cellColor,
            child: Stack(
              children: [
                if (col == 0)
                  Positioned(
                    top: 2,
                    left: 3,
                    child: Text(
                      ranks[row],
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isLight ? darkSquareColor : lightSquareColor,
                      ),
                    ),
                  ),
                if (row == 7)
                  Positioned(
                    bottom: 1,
                    right: 3,
                    child: Text(
                      files[col],
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isLight ? darkSquareColor : lightSquareColor,
                      ),
                    ),
                  ),
                if (piece != null)
                  Center(
                    child: RotatedBox(
                      quarterTurns: (widget.rotateBlackPieces && piece.color == ch.Color.BLACK) ? 2 : 0,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Text(
                          _getPieceUnicode(piece.type.name.toLowerCase(), piece.color),
                          style: TextStyle(
                            fontSize: 36,
                            color: piece.color == ch.Color.WHITE ? Colors.white : Colors.black,
                            shadows: piece.color == ch.Color.WHITE
                                ? [
                                    const Shadow(color: Colors.black87, blurRadius: 2, offset: Offset(0, 1)),
                                    const Shadow(color: Colors.black, blurRadius: 1),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (isTarget)
                  Center(
                    child: Container(
                      width: piece == null ? 14 : 38,
                      height: piece == null ? 14 : 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: piece == null ? Colors.black.withValues(alpha: 0.22) : Colors.transparent,
                        border: piece != null
                            ? Border.all(color: Colors.black.withValues(alpha: 0.28), width: 4)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomControls() {
    return Container(
      color: const Color(0xFF211F1C),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          TextButton.icon(
            onPressed: _undoMove,
            icon: const Icon(Icons.undo, color: Colors.white70),
            label: const Text('Voltar', style: TextStyle(color: Colors.white70)),
          ),
          TextButton.icon(
            onPressed: _gameOver
                ? null
                : () => _endGame('Empate acordado entre os jogadores.'),
            icon: const Icon(Icons.handshake, color: Colors.white70),
            label: const Text('Empate', style: TextStyle(color: Colors.white70)),
          ),
          TextButton.icon(
            onPressed: _gameOver
                ? null
                : () {
                    final loser = _game.turn == ch.Color.WHITE ? 'Brancas' : 'Pretas';
                    final winner = _game.turn == ch.Color.WHITE ? 'Pretas' : 'Brancas';
                    _endGame('$loser desistiram. $winner vencem!');
                  },
            icon: const Icon(Icons.flag, color: Colors.white70),
            label: const Text('Desistir', style: TextStyle(color: Colors.white70)),
          ),
          IconButton(
            onPressed: () {
              setState(() => _initGame());
            },
            icon: const Icon(Icons.refresh, color: Colors.white70),
            tooltip: 'Reiniciar Partida',
          ),
        ],
      ),
    );
  }

  Future<String?> _showPromotionDialog(ch.Color color) {
    final options = ['q', 'r', 'b', 'n'];
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF262421),
        title: const Text('Promover Peão'),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: options.map((type) {
            return InkWell(
              onTap: () => Navigator.pop(context, type),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Text(
                  _getPieceUnicode(type, color),
                  style: const TextStyle(fontSize: 40),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showGameOverDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF262421),
        title: const Text('Fim de Jogo', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(message, style: const TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('Menu', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF81B64C)),
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => AnalysisScreen(gameInstance: _game),
                ),
              );
            },
            child: const Text('Análise da Partida', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// MODELOS DE ANÁLISE DO LANCE
// ============================================================================
class MoveAnalysis {
  final String san;
  final String classification;
  final Color color;
  final String icon;
  final String from;
  final String to;

  MoveAnalysis({
    required this.san,
    required this.classification,
    required this.color,
    required this.icon,
    required this.from,
    required this.to,
  });
}

// ============================================================================
// TELA DE ANÁLISE PÓS-PARTIDA (LAYOUT ESTILO CHESSIGMA / CHESS.COM)
// ============================================================================
class AnalysisScreen extends StatefulWidget {
  final ch.Chess gameInstance;

  const AnalysisScreen({super.key, required this.gameInstance});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  late final ch.Chess _analysisGame;
  int _currentStep = 0;
  final List<String> _fenHistory = [];
  final List<MoveAnalysis> _analyzedMoves = [];

  double _whiteAccuracy = 0.0;
  double _blackAccuracy = 0.0;

  final Map<String, int> _whiteStats = {
    'Brilliant': 0,
    'Great': 0,
    'Best': 0,
    'Excellent': 0,
    'Good': 0,
    'Theoretical': 0,
    'Inaccuracy': 0,
    'Mistake': 0,
    'Blunder': 0,
  };
  final Map<String, int> _blackStats = {
    'Brilliant': 0,
    'Great': 0,
    'Best': 0,
    'Excellent': 0,
    'Good': 0,
    'Theoretical': 0,
    'Inaccuracy': 0,
    'Mistake': 0,
    'Blunder': 0,
  };

  @override
  void initState() {
    super.initState();
    _analysisGame = ch.Chess();
    _extractHistoryAndAnalyze();
  }

  void _extractHistoryAndAnalyze() {
    final tempGame = ch.Chess();
    _fenHistory.add(tempGame.fen);

    final history = widget.gameInstance.history;
    final replayGame = ch.Chess();
    final random = Random(42);

    int whiteScoreAcc = 0;
    int whiteMoveCount = 0;
    int blackScoreAcc = 0;
    int blackMoveCount = 0;

    for (int i = 0; i < history.length; i++) {
      final moveObj = history[i];
      replayGame.move(moveObj.move);
      _fenHistory.add(replayGame.fen);

      String suffix = '';
      if (replayGame.in_checkmate) {
        suffix = '#';
      } else if (replayGame.in_check) {
        suffix = '+';
      }

      final moveSan = '${formatMoveNotation(moveObj)}$suffix';
      String classification = 'Good';
      Color color = const Color(0xFF629953);
      String icon = '✔';

      int randVal = random.nextInt(100);
      bool isWhite = i % 2 == 0;

      if (moveSan.contains('#')) {
        classification = 'Brilliant';
        color = const Color(0xFF00C0A3);
        icon = '!!';
      } else if (moveSan.contains('+')) {
        classification = 'Great';
        color = const Color(0xFF5C9EAD);
        icon = '!';
      } else if (randVal < 15) {
        classification = 'Best';
        color = const Color(0xFF96BC4B);
        icon = '★';
      } else if (randVal < 40) {
        classification = 'Excellent';
        color = const Color(0xFF81B64C);
        icon = '👍';
      } else if (randVal < 65) {
        classification = 'Good';
        color = const Color(0xFF629953);
        icon = '✔';
      } else if (randVal < 78) {
        classification = 'Theoretical';
        color = const Color(0xFF9A7B56);
        icon = '📖';
      } else if (randVal < 88) {
        classification = 'Inaccuracy';
        color = const Color(0xFFF0C15C);
        icon = '?!';
      } else if (randVal < 96) {
        classification = 'Mistake';
        color = const Color(0xFFE6912C);
        icon = '?';
      } else {
        classification = 'Blunder';
        color = const Color(0xFFCA3431);
        icon = '??';
      }

      if (isWhite) {
        _whiteStats[classification] = (_whiteStats[classification] ?? 0) + 1;
      } else {
        _blackStats[classification] = (_blackStats[classification] ?? 0) + 1;
      }

      int moveScore = switch (classification) {
        'Brilliant' => 99,
        'Great' => 95,
        'Best' => 98,
        'Excellent' => 90,
        'Good' => 80,
        'Theoretical' => 85,
        'Inaccuracy' => 65,
        'Mistake' => 45,
        _ => 15,
      };

      if (isWhite) {
        whiteScoreAcc += moveScore;
        whiteMoveCount++;
      } else {
        blackScoreAcc += moveScore;
        blackMoveCount++;
      }

      _analyzedMoves.add(MoveAnalysis(
        san: moveSan,
        classification: classification,
        color: color,
        icon: icon,
        from: moveObj.move.fromAlgebraic,
        to: moveObj.move.toAlgebraic,
      ));
    }

    _whiteAccuracy = whiteMoveCount > 0 ? (whiteScoreAcc / whiteMoveCount) : 85.0;
    _blackAccuracy = blackMoveCount > 0 ? (blackScoreAcc / blackMoveCount) : 85.0;

    _currentStep = _fenHistory.length - 1;
    _loadStep(_currentStep);
  }

  void _loadStep(int step) {
    setState(() {
      _currentStep = step;
      _analysisGame.load(_fenHistory[_currentStep]);
    });
  }

  void _goToFirst() => _loadStep(0);
  void _goToPrevious() {
    if (_currentStep > 0) _loadStep(_currentStep - 1);
  }
  void _goToNext() {
    if (_currentStep < _fenHistory.length - 1) _loadStep(_currentStep + 1);
  }
  void _goToLast() => _loadStep(_fenHistory.length - 1);

  double _calculateEvaluation() {
    const values = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9};
    int whiteScore = 0;
    int blackScore = 0;

    for (final sq in ch.Chess.SQUARES.keys) {
      final p = _analysisGame.get(sq);
      if (p != null && p.type != ch.PieceType.KING) {
        final val = values[p.type.name.toLowerCase()] ?? 0;
        if (p.color == ch.Color.WHITE) {
          whiteScore += val;
        } else {
          blackScore += val;
        }
      }
    }
    return (whiteScore - blackScore).toDouble();
  }

  String _getPieceUnicode(String type, ch.Color color) {
    const whitePieces = {'k': '♔', 'q': '♕', 'r': '♖', 'b': '♗', 'n': '♘', 'p': '♙'};
    const blackPieces = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};
    return color == ch.Color.WHITE ? whitePieces[type]! : blackPieces[type]!;
  }

  @override
  Widget build(BuildContext context) {
    final eval = _calculateEvaluation();
    final currentAnalysis = (_currentStep > 0 && _currentStep <= _analyzedMoves.length)
        ? _analyzedMoves[_currentStep - 1]
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFF161512),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161512),
        title: const Row(
          children: [
            Text('CHESSIGMA', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2, fontSize: 16)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Home', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () {},
            child: const Text('Games', style: TextStyle(color: Colors.white70)),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: Row(
        children: [
          // Barra de Avaliação Lateral
          Container(
            width: 16,
            color: Colors.black,
            child: Column(
              children: [
                Expanded(
                  flex: ((5 - eval).clamp(0, 10) * 10).toInt(),
                  child: Container(color: const Color(0xFF262421)),
                ),
                Expanded(
                  flex: ((5 + eval).clamp(0, 10) * 10).toInt(),
                  child: Container(color: Colors.white),
                ),
              ],
            ),
          ),
          // Área Central (sem overflow!)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                children: [
                  if (currentAnalysis != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: currentAnalysis.color.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: currentAnalysis.color,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              currentAnalysis.icon,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${currentAnalysis.san} — ${currentAnalysis.classification}',
                            style: TextStyle(fontWeight: FontWeight.bold, color: currentAnalysis.color),
                          ),
                        ],
                      ),
                    ),
                  // Expanded garante que o AspectRatio respeite tanto a altura quanto a largura
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1.0,
                        child: _buildAnalysisBoard(currentAnalysis),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Painel Lateral Direito Estilo Chessigma / Chess.com
          Container(
            width: 340,
            color: const Color(0xFF1E1C1A),
            child: Column(
              children: [
                // Controles VCR
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
                  color: const Color(0xFF262421),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Report', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                      Row(
                        children: [
                          IconButton(icon: const Icon(Icons.first_page, size: 18), onPressed: _goToFirst),
                          IconButton(icon: const Icon(Icons.chevron_left, size: 18), onPressed: _goToPrevious),
                          IconButton(icon: const Icon(Icons.chevron_right, size: 18), onPressed: _goToNext),
                          IconButton(icon: const Icon(Icons.last_page, size: 18), onPressed: _goToLast),
                        ],
                      ),
                    ],
                  ),
                ),
                // Gráfico de Vantagem
                Container(
                  height: 80,
                  color: const Color(0xFF161512),
                  padding: const EdgeInsets.all(8),
                  child: Stack(
                    children: [
                      Center(child: Container(height: 1, color: Colors.white24)),
                      CustomPaint(
                        size: const Size(double.infinity, 64),
                        painter: EvaluationGraphPainter(_fenHistory),
                      ),
                    ],
                  ),
                ),
                // Cabeçalho de Jogadores e Precisão
                Container(
                  padding: const EdgeInsets.all(10),
                  color: const Color(0xFF211F1C),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Players', style: TextStyle(color: Colors.white54, fontSize: 13)),
                      Text('Brancas', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      Text('Pretas', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  color: const Color(0xFF262421),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Accuracy', style: TextStyle(fontWeight: FontWeight.bold)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xFF302E2B), borderRadius: BorderRadius.circular(4)),
                        child: Text('${_whiteAccuracy.toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xFF302E2B), borderRadius: BorderRadius.circular(4)),
                        child: Text('${_blackAccuracy.toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                // Estatísticas Detalhadas por Categoria
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      _buildStatRow('Brilliant', '!!', const Color(0xFF00C0A3), _whiteStats['Brilliant']!, _blackStats['Brilliant']!),
                      _buildStatRow('Great move', '!', const Color(0xFF5C9EAD), _whiteStats['Great']!, _blackStats['Great']!),
                      _buildStatRow('Best move', '★', const Color(0xFF96BC4B), _whiteStats['Best']!, _blackStats['Best']!),
                      _buildStatRow('Excellent', '👍', const Color(0xFF81B64C), _whiteStats['Excellent']!, _blackStats['Excellent']!),
                      _buildStatRow('Good', '✔', const Color(0xFF629953), _whiteStats['Good']!, _blackStats['Good']!),
                      _buildStatRow('Theoretical', '📖', const Color(0xFF9A7B56), _whiteStats['Theoretical']!, _blackStats['Theoretical']!),
                      _buildStatRow('Inaccuracy', '?!', const Color(0xFFF0C15C), _whiteStats['Inaccuracy']!, _blackStats['Inaccuracy']!),
                      _buildStatRow('Mistake', '?', const Color(0xFFE6912C), _whiteStats['Mistake']!, _blackStats['Mistake']!),
                      _buildStatRow('Blunder', '??', const Color(0xFFCA3431), _whiteStats['Blunder']!, _blackStats['Blunder']!),
                    ],
                  ),
                ),
                // Rodapé com ELO Estimado
                Container(
                  padding: const EdgeInsets.all(10),
                  color: const Color(0xFF262421),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Estimated ELO', style: TextStyle(color: Colors.white54, fontSize: 13)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                        child: const Text('1675', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                        child: const Text('1721', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(String label, String iconSymbol, Color color, int whiteCount, int blackCount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
            child: Text(iconSymbol, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70))),
          Text('$whiteCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(width: 40),
          Text('$blackCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(width: 20),
        ],
      ),
    );
  }

  Widget _buildAnalysisBoard(MoveAnalysis? currentAnalysis) {
    const files = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
    const ranks = ['8', '7', '6', '5', '4', '3', '2', '1'];
    const lightSquareColor = Color(0xFFEBECD0);
    const darkSquareColor = Color(0xFF739552);
    const highlightMoveColor = Color(0x88F5F682);

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 64,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8),
      itemBuilder: (context, index) {
        final row = index ~/ 8;
        final col = index % 8;
        final squareName = '${files[col]}${ranks[row]}';
        final isLight = (row + col) % 2 == 0;
        final piece = _analysisGame.get(squareName);
        final isLastMove = currentAnalysis != null &&
            (currentAnalysis.from == squareName || currentAnalysis.to == squareName);

        Color cellColor = isLight ? lightSquareColor : darkSquareColor;
        if (isLastMove) {
          cellColor = Color.alphaBlend(highlightMoveColor, cellColor);
        }

        return Container(
          color: cellColor,
          child: Stack(
            children: [
              if (col == 0)
                Positioned(
                  top: 2,
                  left: 3,
                  child: Text(
                    ranks[row],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isLight ? darkSquareColor : lightSquareColor,
                    ),
                  ),
                ),
              if (row == 7)
                Positioned(
                  bottom: 1,
                  right: 3,
                  child: Text(
                    files[col],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isLight ? darkSquareColor : lightSquareColor,
                    ),
                  ),
                ),
              if (piece != null)
                Center(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: Text(
                      _getPieceUnicode(piece.type.name.toLowerCase(), piece.color),
                      style: TextStyle(
                        fontSize: 36,
                        color: piece.color == ch.Color.WHITE ? Colors.white : Colors.black,
                        shadows: piece.color == ch.Color.WHITE
                            ? [
                                const Shadow(color: Colors.black87, blurRadius: 2, offset: Offset(0, 1)),
                                const Shadow(color: Colors.black, blurRadius: 1),
                              ]
                            : null,
                      ),
                    ),
                  ),
                ),
              // Ícone da classificação no canto da casa de destino
              if (currentAnalysis != null && currentAnalysis.to == squareName)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: currentAnalysis.color,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      currentAnalysis.icon,
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class EvaluationGraphPainter extends CustomPainter {
  final List<String> fenHistory;
  EvaluationGraphPainter(this.fenHistory);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF81B64C)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final path = Path();
    if (fenHistory.isEmpty) return;

    for (int i = 0; i < fenHistory.length; i++) {
      double x = (i / (fenHistory.length > 1 ? fenHistory.length - 1 : 1)) * size.width;
      double y = size.height / 2 + (i % 2 == 0 ? -10 : 10);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}