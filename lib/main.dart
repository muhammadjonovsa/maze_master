import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const MazeMasterAIApp());
}

class MazeMasterAIApp extends StatefulWidget {
  const MazeMasterAIApp({super.key});

  @override
  State<MazeMasterAIApp> createState() => _MazeMasterAIAppState();
}

class _MazeMasterAIAppState extends State<MazeMasterAIApp> {
  bool _isDarkMode = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Maze Master AI',
      debugShowCheckedModeBanner: false,
      theme: _isDarkMode
          ? ThemeData.dark().copyWith(
              primaryColor: Colors.teal,
              scaffoldBackgroundColor: const Color(0xFF0D1117),
              cardColor: const Color(0xFF161B22),
              colorScheme: const ColorScheme.dark().copyWith(
                primary: Colors.teal,
                secondary: Colors.tealAccent,
              ),
            )
          : ThemeData.light().copyWith(
              primaryColor: Colors.teal,
              colorScheme: const ColorScheme.light().copyWith(
                primary: Colors.teal,
                secondary: Colors.tealAccent.shade700,
              ),
            ),
      home: MazeScreen(
        isDarkMode: _isDarkMode,
        onThemeChanged: (bool dark) => setState(() => _isDarkMode = dark),
      ),
    );
  }
}

class Point {
  final int x, y;
  const Point(this.x, this.y);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Point && x == other.x && y == other.y;

  @override
  int get hashCode => x.hashCode ^ y.hashCode;

  Point get up => Point(x - 1, y);
  Point get down => Point(x + 1, y);
  Point get left => Point(x, y - 1);
  Point get right => Point(x, y + 1);

  int manhattanDistanceTo(Point other) =>
      (x - other.x).abs() + (y - other.y).abs();

  double euclideanDistanceTo(Point other) =>
      sqrt((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y));
}

class MazeScreen extends StatefulWidget {
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  const MazeScreen({
    super.key,
    required this.isDarkMode,
    required this.onThemeChanged,
  });

  @override
  State<MazeScreen> createState() => _MazeScreenState();
}

class _MazeScreenState extends State<MazeScreen>
    with SingleTickerProviderStateMixin {
  late List<List<int>> _maze;
  List<Point> _path = [];
  List<Point> _visited = [];
  int _pathIndex = 0;
  Timer? _animationTimer;
  bool _isSolving = false;
  bool _showFullPath = false;

  final int _gridSize = 31;
  late double _cellSize;
  final Random _random = Random();

  final Point _start = const Point(1, 1);
  final Point _end = const Point(29, 29);

  String _solveAlgorithm = 'BFS'; // BFS, DFS, A*
  String _heuristic = 'Manhattan'; // Manhattan, Euclidean
  final double _animationSpeed = 0.03; // seconds per step

  String _status = 'Ready';
  int _visitedCount = 0;
  Duration? _solveTime;

  @override
  void initState() {
    super.initState();
    _generatePerfectMaze();
  }

  @override
  void dispose() {
    _animationTimer?.cancel();
    super.dispose();
  }

  void _generatePerfectMaze() {
    _clearMaze();
    _recursiveBacktracker(1, 1);
    _maze[0][1] = 0; // entrance
    _maze[_gridSize - 1][_gridSize - 2] = 0; // exit
    setState(() {});
  }

  void _generateBinaryTreeMaze() {
    _clearMaze();
    for (int x = 1; x < _gridSize - 1; x += 2) {
      for (int y = 1; y < _gridSize - 1; y += 2) {
        _maze[x][y] = 0;
        bool carveRight = _random.nextBool();
        if (carveRight && y + 2 < _gridSize - 1) {
          _maze[x][y + 1] = 0;
        } else if (x + 2 < _gridSize - 1) {
          _maze[x + 1][y] = 0;
        }
      }
    }
    _maze[0][1] = 0;
    _maze[_gridSize - 1][_gridSize - 2] = 0;
    setState(() {});
  }

  void _recursiveBacktracker(int x, int y) {
    _maze[x][y] = 0;
    final directions = [(0, 2), (2, 0), (0, -2), (-2, 0)]..shuffle(_random);
    for (var d in directions) {
      int dx = d.$1;
      int dy = d.$2;
      int nx = x + dx;
      int ny = y + dy;
      if (nx > 0 &&
          nx < _gridSize - 1 &&
          ny > 0 &&
          ny < _gridSize - 1 &&
          _maze[nx][ny] == 1) {
        _maze[x + dx ~/ 2][y + dy ~/ 2] = 0;
        _recursiveBacktracker(nx, ny);
      }
    }
  }

  void _clearMaze() {
    _maze = List.generate(_gridSize, (_) => List.filled(_gridSize, 1));
    _path = [];
    _visited = [];
    _pathIndex = 0;
    _isSolving = false;
    _showFullPath = false;
    _status = 'Ready';
    _visitedCount = 0;
    _solveTime = null;
    _animationTimer?.cancel();
    setState(() {});
  }

  Future<void> _solve() async {
    if (_isSolving) return;
    setState(() {
      _isSolving = true;
      _status = 'Solving...';
      _path = [];
      _visited = [];
    });

    final stopwatch = Stopwatch()..start();
    final result = await _findPathWithAlgorithm();
    stopwatch.stop();

    if (!mounted) return;

    setState(() {
      _solveTime = stopwatch.elapsed;
      _isSolving = false;
    });

    if (result.path.isEmpty) {
      setState(() => _status = 'No path found!');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yoʻl topilmadi!')),
      );
      return;
    }

    setState(() {
      _path = result.path;
      _visited = result.visited;
      _visitedCount = result.visited.length;
      _pathIndex = 0;
      _status = 'Solved (${_path.length} steps)';
      if (_showFullPath) {
        _pathIndex = _path.length - 1;
      }
    });

    if (!_showFullPath) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    _animationTimer?.cancel();
    _animationTimer = Timer.periodic(
      Duration(milliseconds: (_animationSpeed * 1000).round()),
      (timer) {
        if (_pathIndex < _path.length - 1) {
          setState(() => _pathIndex++);
        } else {
          timer.cancel();
        }
      },
    );
  }

  Future<PathResult> _findPathWithAlgorithm() async {
    switch (_solveAlgorithm) {
      case 'BFS':
        return _bfs();
      case 'DFS':
        return _dfs();
      case 'A*':
        return _aStar();
      default:
        return _bfs();
    }
  }

  PathResult _bfs() {
    final queue = <Point>[];
    final cameFrom = <Point, Point>{};
    final visited = <Point>{};

    queue.add(_start);
    visited.add(_start);
    cameFrom[_start] = const Point(-1, -1);

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      if (current == _end) {
        return PathResult(
          path: _reconstructPath(cameFrom, current),
          visited: visited.toList(),
        );
      }

      for (final nb in [current.up, current.down, current.left, current.right]) {
        if (_isValid(nb) && !visited.contains(nb)) {
          queue.add(nb);
          visited.add(nb);
          cameFrom[nb] = current;
        }
      }
    }
    return PathResult.empty();
  }

  PathResult _dfs() {
    final stack = <Point>[];
    final cameFrom = <Point, Point>{};
    final visited = <Point>{};

    stack.add(_start);
    visited.add(_start);
    cameFrom[_start] = const Point(-1, -1);

    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == _end) {
        return PathResult(
          path: _reconstructPath(cameFrom, current),
          visited: visited.toList(),
        );
      }

      for (final nb in [current.up, current.down, current.left, current.right]) {
        if (_isValid(nb) && !visited.contains(nb)) {
          stack.add(nb);
          visited.add(nb);
          cameFrom[nb] = current;
        }
      }
    }
    return PathResult.empty();
  }

  PathResult _aStar() {
    final openSet = <Point>{_start};
    final cameFrom = <Point, Point>{};
    final gScore = <Point, double>{_start: 0};
    final fScore = <Point, double>{
      _start: _heuristic == 'Manhattan'
          ? _start.manhattanDistanceTo(_end).toDouble()
          : _start.euclideanDistanceTo(_end)
    };
    final visited = <Point>{};

    while (openSet.isNotEmpty) {
      Point current = openSet.reduce((a, b) =>
          (fScore[a] ?? double.infinity) < (fScore[b] ?? double.infinity)
              ? a
              : b);

      if (current == _end) {
        return PathResult(
          path: _reconstructPath(cameFrom, current),
          visited: visited.toList(),
        );
      }

      openSet.remove(current);
      visited.add(current);

      for (final neighbor in [
        current.up,
        current.down,
        current.left,
        current.right
      ]) {
        if (!_isValid(neighbor) || visited.contains(neighbor)) continue;

        final tentativeG = (gScore[current] ?? 0) + 1;
        if (!openSet.contains(neighbor) ||
            tentativeG < (gScore[neighbor] ?? double.infinity)) {
          cameFrom[neighbor] = current;
          gScore[neighbor] = tentativeG;
          fScore[neighbor] = tentativeG +
              (_heuristic == 'Manhattan'
                  ? neighbor.manhattanDistanceTo(_end).toDouble()
                  : neighbor.euclideanDistanceTo(_end));
          openSet.add(neighbor);
        }
      }
    }
    return PathResult.empty();
  }

  bool _isValid(Point p) {
    return p.x >= 0 &&
        p.x < _gridSize &&
        p.y >= 0 &&
        p.y < _gridSize &&
        _maze[p.x][p.y] == 0;
  }

  List<Point> _reconstructPath(Map<Point, Point> cameFrom, Point current) {
    final path = <Point>[];
    while (current.x != -1) {
      path.add(current);
      current = cameFrom[current] ?? const Point(-1, -1);
    }
    return path.reversed.toList();
  }

  void _toggleCell(int row, int col) {
    if (row == _start.x && col == _start.y) return;
    if (row == _end.x && col == _end.y) return;
    setState(() {
      _maze[row][col] = _maze[row][col] == 0 ? 1 : 0;
      _clearPath();
    });
  }

  Future<void> _saveMaze() async {
    final prefs = await SharedPreferences.getInstance();
    final json = jsonEncode(_maze);
    await prefs.setString('saved_maze', json);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Labirint saqlandi')),
    );
  }

  Future<void> _loadMaze() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('saved_maze');
    if (json != null) {
      if (!mounted) return;
      setState(() {
        _maze = (jsonDecode(json) as List)
            .map((row) => (row as List).cast<int>())
            .toList();
        _clearPath();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Labirint yuklandi')),
      );
    }
  }

  void _clearPath() {
    setState(() {
      _path = [];
      _visited = [];
      _pathIndex = 0;
      _showFullPath = false;
      _status = 'Ready';
      _solveTime = null;
      _visitedCount = 0;
    });
    _animationTimer?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    _cellSize = (MediaQuery.of(context).size.width - 40) / _gridSize;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Maze Master AI'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveMaze,
            tooltip: 'Saqlash',
          ),
          IconButton(
            icon: const Icon(Icons.file_open),
            onPressed: _loadMaze,
            tooltip: 'Yuklash',
          ),
          IconButton(
            icon: Icon(widget.isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => widget.onThemeChanged(!widget.isDarkMode),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildControls(),
          _buildStats(),
          Expanded(
            child: Center(
              child: GestureDetector(
                onTapDown: (details) {
                  final row = (details.localPosition.dy / _cellSize).floor();
                  final col = (details.localPosition.dx / _cellSize).floor();
                  if (row >= 0 &&
                      row < _gridSize &&
                      col >= 0 &&
                      col < _gridSize) {
                    _toggleCell(row, col);
                  }
                },
                child: CustomPaint(
                  size: Size(_cellSize * _gridSize, _cellSize * _gridSize),
                  painter: MazePainter(
                    maze: _maze,
                    path: _path,
                    visited: _visited,
                    pathIndex: _pathIndex,
                    cellSize: _cellSize,
                    start: _start,
                    end: _end,
                    showFullPath: _showFullPath,
                    showVisited: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ElevatedButton.icon(
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('Perfect'),
            onPressed: _generatePerfectMaze,
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.grid_on, size: 18),
            label: const Text('Binary'),
            onPressed: _generateBinaryTreeMaze,
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.clear),
            label: const Text('Clear'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[800]),
            onPressed: _clearMaze,
          ),
          DropdownButton<String>(
            value: _solveAlgorithm,
            items: ['BFS', 'DFS', 'A*'].map((alg) {
              return DropdownMenuItem(value: alg, child: Text(alg));
            }).toList(),
            onChanged: (v) => setState(() {
              _solveAlgorithm = v!;
              _clearPath();
            }),
          ),
          if (_solveAlgorithm == 'A*')
            DropdownButton<String>(
              value: _heuristic,
              items: ['Manhattan', 'Euclidean'].map((h) {
                return DropdownMenuItem(value: h, child: Text(h));
              }).toList(),
              onChanged: (v) => setState(() {
                _heuristic = v!;
                _clearPath();
              }),
            ),
          ElevatedButton.icon(
            icon: _isSolving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: const Text('Solve'),
            onPressed: _isSolving ? null : _solve,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Full Path', style: TextStyle(fontSize: 12)),
              Switch(
                value: _showFullPath,
                onChanged: (v) {
                  setState(() {
                    _showFullPath = v;
                    if (v && _path.isNotEmpty) _pathIndex = _path.length - 1;
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStats() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _StatItem('Steps', '${_path.length}'),
          _StatItem('Visited', '$_visitedCount'),
          _StatItem(
              'Time',
              _solveTime != null
                  ? '${_solveTime!.inMilliseconds} ms'
                  : '-'),
          _StatItem('Status', _status),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;

  const _StatItem(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }
}

class PathResult {
  final List<Point> path;
  final List<Point> visited;

  PathResult({required this.path, required this.visited});

  PathResult.empty()
      : path = [],
        visited = [];
}

class MazePainter extends CustomPainter {
  final List<List<int>> maze;
  final List<Point> path;
  final List<Point> visited;
  final int pathIndex;
  final double cellSize;
  final Point start;
  final Point end;
  final bool showFullPath;
  final bool showVisited;

  MazePainter({
    required this.maze,
    required this.path,
    required this.visited,
    required this.pathIndex,
    required this.cellSize,
    required this.start,
    required this.end,
    required this.showFullPath,
    required this.showVisited,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final wallPaint = Paint()..color = Colors.grey.shade800;
    final pathPaint = Paint()..color = Colors.teal.withValues(alpha: 0.1);
    final visitedPaint = Paint()..color = Colors.blue.withValues(alpha: 0.15);
    final startPaint = Paint()..color = Colors.greenAccent;
    final endPaint = Paint()..color = Colors.redAccent;
    final currentPaint = Paint()
      ..color = Colors.amberAccent
      ..style = PaintingStyle.fill;

    // Draw cells
    for (int i = 0; i < maze.length; i++) {
      for (int j = 0; j < maze[i].length; j++) {
        final rect =
            Rect.fromLTWH(j * cellSize, i * cellSize, cellSize, cellSize);
        if (maze[i][j] == 1) {
          canvas.drawRect(rect, wallPaint);
        } else if (showVisited && visited.any((p) => p.x == i && p.y == j)) {
          canvas.drawRect(rect, visitedPaint);
        } else {
          canvas.drawRect(rect, pathPaint);
        }
      }
    }

    // Draw start & end
    canvas.drawCircle(
      Offset(
          start.y * cellSize + cellSize / 2, start.x * cellSize + cellSize / 2),
      cellSize * 0.4,
      startPaint,
    );
    canvas.drawCircle(
      Offset(end.y * cellSize + cellSize / 2, end.x * cellSize + cellSize / 2),
      cellSize * 0.4,
      endPaint,
    );

    // Draw solving progress
    if (path.isNotEmpty && pathIndex < path.length) {
      final current = path[pathIndex];
      canvas.drawCircle(
        Offset(current.y * cellSize + cellSize / 2,
            current.x * cellSize + cellSize / 2),
        cellSize * 0.45,
        currentPaint,
      );
    }

    // Draw full path line
    if (showFullPath && path.isNotEmpty) {
      final pathPaintLine = Paint()
        ..color = Colors.tealAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = cellSize * 0.3
        ..strokeCap = StrokeCap.round;

      final p = Path();
      if (path.isNotEmpty) {
        p.moveTo(path[0].y * cellSize + cellSize / 2,
            path[0].x * cellSize + cellSize / 2);
        for (int i = 1; i < path.length; i++) {
          p.lineTo(path[i].y * cellSize + cellSize / 2,
              path[i].x * cellSize + cellSize / 2);
        }
      }
      canvas.drawPath(p, pathPaintLine);
    }
  }

  @override
  bool shouldRepaint(covariant MazePainter oldDelegate) => true;
}
