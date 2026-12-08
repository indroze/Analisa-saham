import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;

class StockBar {
  final DateTime date;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  StockBar({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });
}

class BacktestResult {
  final double strategyReturnPct;
  final double buyAndHoldReturnPct;
  final double winRatePct;
  final int totalTrades;
  final double maxDrawdownPct;

  BacktestResult({
    required this.strategyReturnPct,
    required this.buyAndHoldReturnPct,
    required this.winRatePct,
    required this.totalTrades,
    required this.maxDrawdownPct,
  });
}

class HmmAnalysisResult {
  final String ticker;
  final double lastPrice;
  final int currentStateIndex; // 0: Bearish, 1: Sideways, 2: Bullish
  final int previousStateIndex;
  final String currentRegime;
  final bool isFreshBullishSignal;
  final double bullProbTomorrow;
  final double sidewaysProbTomorrow;
  final double bearProbTomorrow;
  final List<List<double>> transitionMatrix;
  final List<double> stateMeans;
  final List<double> stateVolatilities;
  final List<int> historicalStates;
  final List<StockBar> bars;
  final BacktestResult backtest;

  HmmAnalysisResult({
    required this.ticker,
    required this.lastPrice,
    required this.currentStateIndex,
    required this.previousStateIndex,
    required this.currentRegime,
    required this.isFreshBullishSignal,
    required this.bullProbTomorrow,
    required this.sidewaysProbTomorrow,
    required this.bearProbTomorrow,
    required this.transitionMatrix,
    required this.stateMeans,
    required this.stateVolatilities,
    required this.historicalStates,
    required this.bars,
    required this.backtest,
  });
}

class YahooFinanceService {
  static Future<List<StockBar>> fetchHistory(String rawTicker, {String range = '1y'}) async {
    final ticker = rawTicker.trim().toUpperCase();
    final url = Uri.parse(
      'https://query1.finance.yahoo.com/v8/finance/chart/$ticker?range=$range&interval=1d',
    );

    final response = await http.get(url, headers: {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
    }).timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw Exception('Gagal mengambil data $ticker (HTTP ${response.statusCode})');
    }

    final jsonMap = json.decode(response.body);
    final result = jsonMap['chart']?['result']?[0];
    if (result == null) {
      throw Exception('Ticker "$ticker" tidak ditemukan.');
    }

    final timestamps = List<int>.from(result['timestamp'] ?? []);
    final quote = result['indicators']['quote'][0];
    final opens = List<num?>.from(quote['open'] ?? []);
    final highs = List<num?>.from(quote['high'] ?? []);
    final lows = List<num?>.from(quote['low'] ?? []);
    final closes = List<num?>.from(quote['close'] ?? []);
    final volumes = List<num?>.from(quote['volume'] ?? []);

    List<StockBar> bars = [];
    for (int i = 0; i < timestamps.length; i++) {
      if (closes[i] != null && opens[i] != null && highs[i] != null && lows[i] != null) {
        bars.add(StockBar(
          date: DateTime.fromMillisecondsSinceEpoch(timestamps[i] * 1000),
          open: opens[i]!.toDouble(),
          high: highs[i]!.toDouble(),
          low: lows[i]!.toDouble(),
          close: closes[i]!.toDouble(),
          volume: (volumes[i] ?? 0).toDouble(),
        ));
      }
    }

    if (bars.length < 60) {
      throw Exception('Data historis $ticker kurang dari 60 hari bursa.');
    }
    return bars;
  }
}

class GaussianHmmEngine {
  final int numStates = 3; // 0: Bearish, 1: Sideways, 2: Bullish
  final int maxIterations = 50;

  double _gaussianPdf(double x, double mean, double variance) {
    final safeVar = max(variance, 1e-8);
    final denom = sqrt(2 * pi * safeVar);
    final exponent = -pow(x - mean, 2) / (2 * safeVar);
    return max(exp(exponent) / denom, 1e-300);
  }

  HmmAnalysisResult analyze(String ticker, List<StockBar> bars) {
    List<double> obs = [];
    for (int i = 1; i < bars.length; i++) {
      obs.add(log(bars[i].close / bars[i - 1].close));
    }
    int T = obs.length;

    List<double> sortedObs = List.from(obs)..sort();
    List<double> means = [
      sortedObs[(T * 0.15).floor()],
      sortedObs[(T * 0.50).floor()],
      sortedObs[(T * 0.85).floor()],
    ];

    double globalVar = obs.map((e) => pow(e, 2)).reduce((a, b) => a + b) / T;
    List<double> variances = [globalVar * 1.5, globalVar * 0.5, globalVar * 1.2];
    List<double> piProb = [0.2, 0.5, 0.3];

    List<List<double>> A = [
      [0.80, 0.15, 0.05],
      [0.10, 0.80, 0.10],
      [0.05, 0.15, 0.80],
    ];

    List<List<double>> gamma = List.generate(T, (_) => List.filled(numStates, 0.0));

    for (int iter = 0; iter < maxIterations; iter++) {
      List<List<double>> alpha = List.generate(T, (_) => List.filled(numStates, 0.0));
      List<double> scale = List.filled(T, 0.0);

      for (int i = 0; i < numStates; i++) {
        alpha[0][i] = piProb[i] * _gaussianPdf(obs[0], means[i], variances[i]);
        scale[0] += alpha[0][i];
      }
      scale[0] = max(scale[0], 1e-300);
      for (int i = 0; i < numStates; i++) {
        alpha[0][i] /= scale[0];
      }

      for (int t = 1; t < T; t++) {
        for (int j = 0; j < numStates; j++) {
          double sum = 0.0;
          for (int i = 0; i < numStates; i++) {
            sum += alpha[t - 1][i] * A[i][j];
          }
          alpha[t][j] = sum * _gaussianPdf(obs[t], means[j], variances[j]);
          scale[t] += alpha[t][j];
        }
        scale[t] = max(scale[t], 1e-300);
        for (int j = 0; j < numStates; j++) {
          alpha[t][j] /= scale[t];
        }
      }

      List<List<double>> beta = List.generate(T, (_) => List.filled(numStates, 0.0));
      for (int i = 0; i < numStates; i++) {
        beta[T - 1][i] = 1.0 / scale[T - 1];
      }

      for (int t = T - 2; t >= 0; t--) {
        for (int i = 0; i < numStates; i++) {
          double sum = 0.0;
          for (int j = 0; j < numStates; j++) {
            sum += A[i][j] * _gaussianPdf(obs[t + 1], means[j], variances[j]) * beta[t + 1][j];
          }
          beta[t][i] = sum / scale[t];
        }
      }

      List<List<List<double>>> xi = List.generate(
        T - 1,
        (_) => List.generate(numStates, (_) => List.filled(numStates, 0.0)),
      );

      for (int t = 0; t < T; t++) {
        double denom = 0.0;
        for (int i = 0; i < numStates; i++) {
          gamma[t][i] = alpha[t][i] * beta[t][i];
          denom += gamma[t][i];
        }
        denom = max(denom, 1e-300);
        for (int i = 0; i < numStates; i++) {
          gamma[t][i] /= denom;
        }
      }

      for (int t = 0; t < T - 1; t++) {
        double denom = 0.0;
        for (int i = 0; i < numStates; i++) {
          for (int j = 0; j < numStates; j++) {
            xi[t][i][j] = alpha[t][i] *
                A[i][j] *
                _gaussianPdf(obs[t + 1], means[j], variances[j]) *
                beta[t + 1][j];
            denom += xi[t][i][j];
          }
        }
        denom = max(denom, 1e-300);
        for (int i = 0; i < numStates; i++) {
          for (int j = 0; j < numStates; j++) {
            xi[t][i][j] /= denom;
          }
        }
      }

      for (int i = 0; i < numStates; i++) {
        piProb[i] = gamma[0][i];

        double gammaSum = 0.0;
        for (int t = 0; t < T - 1; t++) {
          gammaSum += gamma[t][i];
        }
        gammaSum = max(gammaSum, 1e-300);

        for (int j = 0; j < numStates; j++) {
          double xiSum = 0.0;
          for (int t = 0; t < T - 1; t++) {
            xiSum += xi[t][i][j];
          }
          A[i][j] = xiSum / gammaSum;
        }

        double fullGammaSum = gammaSum + gamma[T - 1][i];
        double newMean = 0.0;
        for (int t = 0; t < T; t++) {
          newMean += gamma[t][i] * obs[t];
        }
        means[i] = newMean / fullGammaSum;

        double newVar = 0.0;
        for (int t = 0; t < T; t++) {
          newVar += gamma[t][i] * pow(obs[t] - means[i], 2);
        }
        variances[i] = max(newVar / fullGammaSum, 1e-7);
      }
    }

    List<int> order = [0, 1, 2];
    order.sort((a, b) => means[a].compareTo(means[b]));

    List<double> sortedMeans = order.map((idx) => means[idx]).toList();
    List<double> sortedVols = order.map((idx) => sqrt(variances[idx])).toList();
    List<List<double>> sortedA = List.generate(
      numStates,
      (i) => List.generate(numStates, (j) => A[order[i]][order[j]]),
    );

    List<int> decodedStates = [];
    for (int t = 0; t < T; t++) {
      int bestOriginalState = 0;
      double bestProb = -1.0;
      for (int i = 0; i < numStates; i++) {
        if (gamma[t][i] > bestProb) {
          bestProb = gamma[t][i];
          bestOriginalState = i;
        }
      }
      decodedStates.add(order.indexOf(bestOriginalState));
    }

    List<double> lastGammaSorted = order.map((idx) => gamma[T - 1][idx]).toList();
    List<double> nextDayProbs = [0.0, 0.0, 0.0];
    for (int j = 0; j < numStates; j++) {
      for (int i = 0; i < numStates; i++) {
        nextDayProbs[j] += lastGammaSorted[i] * sortedA[i][j];
      }
    }

    int currentState = decodedStates.last;
    int prevState = decodedStates.length >= 2 ? decodedStates[decodedStates.length - 2] : currentState;
    bool isFreshBull = (currentState == 2 && prevState != 2);

    String regimeLabel = currentState == 2
        ? 'BULLISH (Uptrend / Akumulasi)'
        : (currentState == 1 ? 'SIDEWAYS (Konsolidasi)' : 'BEARISH (Downtrend / Volatil)');

    final btResult = _runBacktest(bars, decodedStates);

    return HmmAnalysisResult(
      ticker: ticker.toUpperCase(),
      lastPrice: bars.last.close,
      currentStateIndex: currentState,
      previousStateIndex: prevState,
      currentRegime: regimeLabel,
      isFreshBullishSignal: isFreshBull,
      bearProbTomorrow: nextDayProbs[0],
      sidewaysProbTomorrow: nextDayProbs[1],
      bullProbTomorrow: nextDayProbs[2],
      transitionMatrix: sortedA,
      stateMeans: sortedMeans,
      stateVolatilities: sortedVols,
      historicalStates: decodedStates,
      bars: bars,
      backtest: btResult,
    );
  }

  BacktestResult _runBacktest(List<StockBar> bars, List<int> states) {
    double equity = 1.0;
    double peakEquity = 1.0;
    double maxDrawdown = 0.0;

    int totalTrades = 0;
    int winningTrades = 0;
    double? entryPrice;

    for (int t = 0; t < states.length - 1; t++) {
      int signalState = states[t];
      double todayClose = bars[t + 1].close;
      double tomorrowClose = bars[t + 2].close;

      if (signalState == 2) {
        entryPrice ??= todayClose;
        double dailyRet = tomorrowClose / todayClose;
        equity *= dailyRet;
      } else {
        if (entryPrice != null) {
          totalTrades++;
          if (todayClose > entryPrice) {
            winningTrades++;
          }
          entryPrice = null;
        }
      }

      if (equity > peakEquity) {
        peakEquity = equity;
      }
      double dd = (peakEquity - equity) / peakEquity;
      if (dd > maxDrawdown) {
        maxDrawdown = dd;
      }
    }

    if (entryPrice != null) {
      totalTrades++;
      if (bars.last.close > entryPrice) {
        winningTrades++;
      }
    }

    double strategyReturn = (equity - 1.0) * 100.0;
    double buyAndHoldReturn = ((bars.last.close / bars[1].close) - 1.0) * 100.0;
    double winRate = totalTrades > 0 ? (winningTrades / totalTrades) * 100.0 : 0.0;

    return BacktestResult(
      strategyReturnPct: strategyReturn,
      buyAndHoldReturnPct: buyAndHoldReturn,
      winRatePct: winRate,
      totalTrades: totalTrades,
      maxDrawdownPct: maxDrawdown * 100.0,
    );
  }
}
