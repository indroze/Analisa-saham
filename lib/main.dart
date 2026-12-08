import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'hmm_engine.dart';

void main() {
  runApp(const HmmStockApp());
}

class HmmStockApp extends StatelessWidget {
  const HmmStockApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HMM Quant Scanner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        cardColor: const Color(0xFF161B22),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF2F81F7),
          secondary: Color(0xFF3FB950),
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  String _activeTicker = 'BBCA.JK';

  void _openTickerInAnalyzer(String ticker) {
    setState(() {
      _activeTicker = ticker;
      _selectedIndex = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          StockAnalyzerScreen(tickerToLoad: _activeTicker),
          ScreenerScreen(onSelectTicker: _openTickerInAnalyzer),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        backgroundColor: const Color(0xFF161B22),
        selectedItemColor: const Color(0xFF2F81F7),
        unselectedItemColor: Colors.grey,
        onTap: (idx) => setState(() => _selectedIndex = idx),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.candlestick_chart),
            label: 'Chart & Backtest',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.radar),
            label: 'Auto-Screener',
          ),
        ],
      ),
    );
  }
}

class StockAnalyzerScreen extends StatefulWidget {
  final String tickerToLoad;
  const StockAnalyzerScreen({super.key, required this.tickerToLoad});

  @override
  State<StockAnalyzerScreen> createState() => _StockAnalyzerScreenState();
}

class _StockAnalyzerScreenState extends State<StockAnalyzerScreen> {
  late TextEditingController _tickerController;
  late final WebViewController _tvController;

  bool _isLoading = false;
  String? _errorMsg;
  HmmAnalysisResult? _result;
  String _lastLoadedTicker = '';

  final List> _presets = [
    {'label': 'BBCA', 'ticker': 'BBCA.JK'},
    {'label': 'BBRI', 'ticker': 'BBRI.JK'},
    {'label': 'BMRI', 'ticker': 'BMRI.JK'},
    {'label': 'AMMN', 'ticker': 'AMMN.JK'},
    {'label': 'IHSG', 'ticker': '^JKSE'},
    {'label': 'NVDA', 'ticker': 'NVDA'},
    {'label': 'AAPL', 'ticker': 'AAPL'},
    {'label': 'MSFT', 'ticker': 'MSFT'},
    {'label': 'BTC', 'ticker': 'BTC-USD'},
  ];

  @override
  void initState() {
    super.initState();
    _tickerController = TextEditingController(text: widget.tickerToLoad);
    _tvController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0D1117));
    _runAnalysis(widget.tickerToLoad);
  }

  @override
  void didUpdateWidget(covariant StockAnalyzerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tickerToLoad != _lastLoadedTicker) {
      _tickerController.text = widget.tickerToLoad;
      _runAnalysis(widget.tickerToLoad);
    }
  }

  String _mapToTradingViewSymbol(String yfTicker) {
    final t = yfTicker.trim().toUpperCase();
    if (t.endsWith('.JK')) {
      return 'IDX:${t.replaceAll('.JK', '')}';
    } else if (t == '^JKSE') {
      return 'IDX:COMPOSITE';
    } else if (t == '^GSPC') {
      return 'SP:SPX';
    } else if (t == 'BTC-USD') {
      return 'BINANCE:BTCUSDT';
    }
    return t;
  }

  void _loadTradingViewChart(String yfTicker) {
    final tvSymbol = _mapToTradingViewSymbol(yfTicker);
    final htmlContent = '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <style>
    body, html { margin: 0; padding: 0; height: 100%; background-color: #0D1117; overflow: hidden; }
  </style>
</head>
<body>
  <div class="tradingview-widget-container" style="height:100%;width:100%">
    <div id="tradingview_chart" style="height:100%;width:100%"></div>
    <script type="text/javascript" src="https://s3.tradingview.com/tv.js"></script>
    <script type="text/javascript">
      new TradingView.widget({
        "autosize": true,
        "symbol": "$tvSymbol",
        "interval": "D",
        "timezone": "Asia/Jakarta",
        "theme": "dark",
        "style": "1",
        "locale": "id",
        "toolbar_bg": "#161B22",
        "enable_publishing": false,
        "hide_side_toolbar": true,
        "allow_symbol_change": true,
        "container_id": "tradingview_chart"
      });
    </script>
  </div>
</body>
</html>
''';
    _tvController.loadHtmlString(htmlContent);
  }

  Future<void> _runAnalysis(String ticker) async {
    final cleanTicker = ticker.trim().toUpperCase();
    if (cleanTicker.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
      _lastLoadedTicker = cleanTicker;
    });

    _loadTradingViewChart(cleanTicker);

    try {
      final bars = await YahooFinanceService.fetchHistory(cleanTicker, range: '1y');
      final engine = GaussianHmmEngine();
      final analysis = engine.analyze(cleanTicker, bars);

      setState(() {
        _result = analysis;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMsg = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Color _getRegimeColor(int stateIndex) {
    if (stateIndex == 2) return const Color(0xFF3FB950);
    if (stateIndex == 0) return const Color(0xFFF85149);
    return const Color(0xFFD29922);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HMM Quant Analyzer', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF161B22),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tickerController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: 'Kode Saham (BBCA.JK / NVDA)',
                      filled: true,
                      fillColor: const Color(0xFF161B22),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onSubmitted: _runAnalysis,
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : () => _runAnalysis(_tickerController.text),
                  icon: const Icon(Icons.analytics),
                  label: const Text('Analisa'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = _presets[index];
                  return ActionChip(
                    label: Text(item['label']!, style: const TextStyle(fontSize: 12)),
                    backgroundColor: const Color(0xFF21262D),
                    onPressed: () {
                      _tickerController.text = item['ticker']!;
                      _runAnalysis(item['ticker']!);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Container(
              height: 300,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              clipBehavior: Clip.antiAlias,
              child: WebViewWidget(controller: _tvController),
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else if (_errorMsg != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: Text(_errorMsg!, style: const TextStyle(color: Colors.redAccent)),
              )
            else if (_result != null)
              _buildHmmReport(_result!),
          ],
        ),
      ),
    );
  }

  Widget _buildHmmReport(HmmAnalysisResult res) {
    final regimeColor = _getRegimeColor(res.currentStateIndex);
    final bt = res.backtest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF161B22),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: regimeColor, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(res.ticker, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      if (res.isFreshBullishSignal) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3FB950),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('NEW BULL SIGNAL',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
                        ),
                      ],
                    ],
                  ),
                  Text('Close: ${res.lastPrice.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 15, color: Colors.white70)),
                ],
              ),
              const SizedBox(height: 8),
              Text(res.currentRegime,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: regimeColor)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF161B22),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF30363D)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.history_edu, size: 18, color: Color(0xFF2F81F7)),
                  SizedBox(width: 6),
                  Text('Backtest Strategi HMM (1 Tahun, Long-Only)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricBox(
                      'HMM Return',
                      '${bt.strategyReturnPct >= 0 ? '+' : ''}${bt.strategyReturnPct.toStringAsFixed(1)}%',
                      bt.strategyReturnPct >= 0 ? const Color(0xFF3FB950) : const Color(0xFFF85149),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricBox(
                      'Buy & Hold',
                      '${bt.buyAndHoldReturnPct >= 0 ? '+' : ''}${bt.buyAndHoldReturnPct.toStringAsFixed(1)}%',
                      bt.buyAndHoldReturnPct >= 0 ? Colors.white : const Color(0xFFF85149),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricBox(
                      'Win Rate',
                      '${bt.winRatePct.toStringAsFixed(0)}% (${bt.totalTrades}x)',
                      const Color(0xFF2F81F7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Max Drawdown Strategi: -${bt.maxDrawdownPct.toStringAsFixed(1)}% (Keluar otomatis saat regime Bearish/Sideways)',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF161B22),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Proyeksi Probabilitas Regime Hari Bursa Berikutnya',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 12),
              _buildProbBar('Bullish (Uptrend)', res.bullProbTomorrow, const Color(0xFF3FB950)),
              const SizedBox(height: 8),
              _buildProbBar('Sideways (Netral)', res.sidewaysProbTomorrow, const Color(0xFFD29922)),
              const SizedBox(height: 8),
              _buildProbBar('Bearish (Downtrend)', res.bearProbTomorrow, const Color(0xFFF85149)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetricBox(String title, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: valueColor)),
        ],
      ),
    );
  }

  Widget _buildProbBar(String label, double prob, Color color) {
    final pct = (prob * 100).clamp(0.0, 100.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13)),
            Text('${pct.toStringAsFixed(1)}%', style: TextStyle(fontWeight: FontWeight.bold, color: color)),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: prob.clamp(0.0, 1.0),
          backgroundColor: const Color(0xFF21262D),
          color: color,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }
}

class ScreenerScreen extends StatefulWidget {
  final Function(String ticker) onSelectTicker;
  const ScreenerScreen({super.key, required this.onSelectTicker});

  @override
  State<ScreenerScreen> createState() => _ScreenerScreenState();
}

class _ScreenerScreenState extends State<ScreenerScreen> {
  String _selectedMarket = 'IDX';
  bool _isScanning = false;
  int _scannedCount = 0;
  List<HmmAnalysisResult> _scanResults = [];

  final List<String> _idxWatchlist = [
    'BBCA.JK', 'BBRI.JK', 'BMRI.JK', 'BBNI.JK', 'TLKM.JK',
    'ASII.JK', 'AMMN.JK', 'BREN.JK', 'ADRO.JK', 'ICBP.JK',
    'UNTR.JK', 'GOTO.JK', 'INDF.JK', 'KLBF.JK', 'PGAS.JK',
  ];

  final List<String> _globalWatchlist = [
    'NVDA', 'AAPL', 'MSFT', 'AMZN', 'GOOGL',
    'META', 'TSLA', 'AMD', 'NFLX', 'JPM',
    'XOM', 'GLD', 'BTC-USD', 'ETH-USD',
  ];

  Future<void> _startScan() async {
    final targetList = _selectedMarket == 'IDX' ? _idxWatchlist : _globalWatchlist;

    setState(() {
      _isScanning = true;
      _scannedCount = 0;
      _scanResults = [];
    });

    final engine = GaussianHmmEngine();
    List<HmmAnalysisResult> tempResults = [];

    for (int i = 0; i < targetList.length; i += 3) {
      if (!mounted) return;
      final batch = targetList.skip(i).take(3);

      await Future.wait(batch.map((ticker) async {
        try {
          final bars = await YahooFinanceService.fetchHistory(ticker, range: '1y');
          final res = engine.analyze(ticker, bars);
          tempResults.add(res);
        } catch (_) {
        } finally {
          if (mounted) {
            setState(() => _scannedCount++);
          }
        }
      }));

      await Future.delayed(const Duration(milliseconds: 250));
    }

    tempResults.sort((a, b) {
      if (a.isFreshBullishSignal != b.isFreshBullishSignal) {
        return a.isFreshBullishSignal ? -1 : 1;
      }
      return b.bullProbTomorrow.compareTo(a.bullProbTomorrow);
    });

    if (mounted) {
      setState(() {
        _scanResults = tempResults;
        _isScanning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalTarget = _selectedMarket == 'IDX' ? _idxWatchlist.length : _globalWatchlist.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('HMM Regime Screener', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF161B22),
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'IDX', label: Text('Bursa Indonesia')),
                      ButtonSegment(value: 'GLOBAL', label: Text('Bursa Dunia')),
                    ],
                    selected: {_selectedMarket},
                    onSelectionChanged: _isScanning
                        ? null
                        : (val) => setState(() => _selectedMarket = val.first),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _isScanning ? null : _startScan,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Scan'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2F81F7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_isScanning) ...[
              LinearProgressIndicator(value: _scannedCount / totalTarget),
              const SizedBox(height: 6),
              Text('Memindai & melatih HMM: $_scannedCount / $totalTarget emiten...',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 10),
            ],
            Expanded(
              child: _scanResults.isEmpty && !_isScanning
                  ? const Center(
                      child: Text(
                        'Tekan "Scan" untuk mendeteksi saham dengan transisi regime Bullish berdasarkan HMM.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _scanResults.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = _scanResults[index];
                        final stateColor = item.currentStateIndex == 2
                            ? const Color(0xFF3FB950)
                            : (item.currentStateIndex == 0 ? const Color(0xFFF85149) : const Color(0xFFD29922));

                        return ListTile(
                          tileColor: const Color(0xFF161B22),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: item.isFreshBullishSignal ? const Color(0xFF3FB950) : const Color(0xFF30363D),
                              width: item.isFreshBullishSignal ? 1.5 : 1,
                            ),
                          ),
                          title: Row(
                            children: [
                              Text(item.ticker, style: const TextStyle(fontWeight: FontWeight.bold)),
                              if (item.isFreshBullishSignal) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF3FB950),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('FRESH BULL',
                                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.black)),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            'Prob Bull Besok: ${(item.bullProbTomorrow * 100).toStringAsFixed(1)}% • Backtest: ${item.backtest.strategyReturnPct >= 0 ? '+' : ''}${item.backtest.strategyReturnPct.toStringAsFixed(1)}%',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(item.lastPrice.toStringAsFixed(2),
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text(
                                item.currentStateIndex == 2
                                    ? 'BULLISH'
                                    : (item.currentStateIndex == 0 ? 'BEARISH' : 'SIDEWAYS'),
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: stateColor),
                              ),
                            ],
                          ),
                          onTap: () => widget.onSelectTicker(item.ticker),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
