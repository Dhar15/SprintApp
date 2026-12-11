import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../models/news_model.dart';
import '../../../core/utils/storage_service.dart';
import '../../../core/utils/app_config.dart';

class NewsSprintService {
  static const int maxArticles = 8;
  static const String _newsApiBase = 'https://newsapi.org/v2/everything';
  static const String _domains =
    'thehindu.com,hindustantimes.com,ndtv.com,timesofindia.indiatimes.com,'
    'indianexpress.com,livemint.com,business-standard.com,'
    'economictimes.indiatimes.com,moneycontrol.com,scroll.in,'
    'thewire.in,firstpost.com,news18.com,deccanherald.com,'
    'bbc.com,reuters.com,apnews.com,theguardian.com';

  Future<List<NewsArticle>> fetchArticles() async {
    final storage = StorageService.instance;
    final cached = storage.getCachedNews();
    final cachedTopic = storage.getCachedNewsTopic();
    final currentTopic = storage.getNewsTopic();
    if (cached != null && cached.isNotEmpty && cachedTopic == currentTopic) {
      return cached.map((e) => NewsArticle.fromJson(e)).toList();
    }

    try {
      final articles = await _fetchFromNewsApi();
      if (articles.isNotEmpty) {
        await storage.cacheNews(articles.map((a) => a.toJson()).toList());
        await storage.setCachedNewsTopic(currentTopic);
        return articles;
      }
    } catch (e) {
      print('NewsAPI error: $e');
    }
    return _staticFallbackArticles();
  }

  Future<List<NewsArticle>> _fetchFromNewsApi() async {
    final topic = StorageService.instance.getNewsTopic();

    final q = topic == 'all' ? 'india' : '$topic india';

    final uri = Uri.parse(_newsApiBase).replace(queryParameters: {
      'q': q,
      'domains': _domains,
      'language': 'en',
      'sortBy': 'publishedAt',
      'pageSize': maxArticles.toString(),
      'apiKey': AppConfig.newsApiKey,
    });

    print('NewsAPI URL: $uri');

    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    print('NewsAPI status: ${response.statusCode}');

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['status'] != 'ok') throw Exception('NewsAPI error: ${data['message']}');

    final articles = data['articles'] as List? ?? [];

    return articles
      .where((a) {
        final title = a['title'] as String? ?? '';
        final desc = a['description'] as String? ?? '';
        if (title == '[Removed]' || title.isEmpty) return false;
        if (desc.isEmpty) return false;
        if (title.length < 15) return false;
        if (RegExp(r'^\d{1,2}/\d{1,2}/\d{4}').hasMatch(title)) return false;
        return true;
      })
      .take(maxArticles)
      .map((a) => NewsArticle(
            id: a['url'] ?? a['title'],
            title: a['title'] as String,
            summary: _summarize((a['description'] ?? a['content'] ?? '') as String),
            source: (a['source']?['name'] ?? 'News') as String,
            imageUrl: a['urlToImage'] as String?,
            category: topic,
            publishedAt: DateTime.tryParse(a['publishedAt'] ?? '') ?? DateTime.now(),
            originalUrl: a['url'] as String?,
          ))
      .toList();
    }

  String _summarize(String text) {
    if (text.isEmpty) return 'Read more for details.';
    if (text.length <= 280) return text;
    final truncated = text.substring(0, 280);
    final lastPeriod = truncated.lastIndexOf('.');
    if (lastPeriod > 100) return truncated.substring(0, lastPeriod + 1);
    return '$truncated...';
  }

  Future<List<NewsQuizQuestion>> generateQuiz(List<NewsArticle> articles) async {
    final futures = articles.map((a) => _generateQuestionForArticle(a)).toList();
    final results = await Future.wait(futures);
    return results.whereType<NewsQuizQuestion>().toList();
  }

  /// Pulls the JSON object out of a model reply, tolerating ```json fences
  /// or stray text around it.
  String _extractJson(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) {
      throw const FormatException('No JSON object found in model reply');
    }
    return raw.substring(start, end + 1);
  }

  Future<NewsQuizQuestion?> _generateQuestionForArticle(NewsArticle article) async {
    final sw = Stopwatch()..start();
    final tag = article.title.length > 50
        ? '${article.title.substring(0, 50)}...'
        : article.title;

    try {
      const systemPrompt = '''
You write multiple-choice questions for a daily news quiz. The goal is to test whether someone actually read the news item, not whether they can guess from the headline.

Rules:
1. The question must be answerable ONLY from the summary text. Someone who saw just the headline must not be able to answer it.
2. Test a specific detail from the summary: a figure, date or deadline, a named person, organisation or place, a cause or reason, a consequence, or a decision taken.
3. Never ask what the story is "about" or its "main topic", and never ask anything the headline already answers.
4. Use only facts stated in the summary. Do not invent details or rely on outside knowledge.
5. Word the question so it makes sense on its own, without the headline in view.
6. Give exactly 4 options. Wrong options must be plausible and the same kind of thing as the correct answer (for example other figures in a similar range, other officials, other agencies) and similar in length. The correct option must not be the longest or most detailed one.
7. Keep every option under 12 words.
8. The explanation is ONE sentence pointing to the detail in the summary that settles the answer.

Reply with a single JSON object and nothing else:
{"question": "...", "options": ["<correct answer>", "<wrong>", "<wrong>", "<wrong>"], "explanation": "..."}
The correct answer is ALWAYS the first option. The app shuffles the options afterwards.
''';

      final userPrompt = 'Headline: ${article.title}\nSummary: ${article.summary}';

      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': AppConfig.groqApiKey,
        },
        body: jsonEncode({
          'model': AppConfig.groqModel,
          'temperature': 0.4,
          'max_completion_tokens': 2000,
          'reasoning_effort': 'low',
          'response_format': {'type': 'json_object'},
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userPrompt},
          ],
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        print('[NewsQuiz] HTTP ${response.statusCode} for "$tag" '
            'after ${sw.elapsedMilliseconds}ms: ${response.body}');
        return _fallbackQuestion(article);
      }

      final data = jsonDecode(response.body);
      final choice = data['choices'][0];
      final finish = choice['finish_reason'];
      final text = (choice['message']['content'] as String?) ?? '';
      print('[NewsQuiz] "$tag" ${sw.elapsedMilliseconds}ms '
          'finish=$finish chars=${text.length}');

      if (text.trim().isEmpty) {
        print('[NewsQuiz] Empty reply for "$tag" (finish=$finish). '
            'If finish=length, raise max_completion_tokens.');
        return _fallbackQuestion(article);
      }

      final parsed = jsonDecode(_extractJson(text)) as Map<String, dynamic>;
      final options = List<String>.from(parsed['options']);
      if (options.length != 4) {
        throw FormatException('Expected 4 options, got ${options.length}');
      }

      final correctAnswer = options[0];
      options.shuffle(Random());
      final correctIdx = options.indexOf(correctAnswer);

      return NewsQuizQuestion(
        article: article,
        question: parsed['question'] as String,
        options: options,
        correctIndex: correctIdx,
        explanation: parsed['explanation'] as String? ?? '',
      );
    } catch (e) {
      print('[NewsQuiz] Failed for "$tag" after ${sw.elapsedMilliseconds}ms: $e');
      return _fallbackQuestion(article);
    }
  }

  NewsQuizQuestion _fallbackQuestion(NewsArticle article) {
    return NewsQuizQuestion(
      article: article,
      question: 'What is the main topic of this news story?',
      options: [
        article.title.length > 60 ? '${article.title.substring(0, 60)}...' : article.title,
        'A story about global financial markets and trade',
        'A report on scientific research and discoveries',
        'An update on sports events and competitions',
      ],
      correctIndex: 0,
      explanation: 'This story is about: ${article.title}',
    );
  }

  List<NewsArticle> _staticFallbackArticles() {
    return [
      NewsArticle(
        id: 'f1',
        title: 'Global Climate Summit Reaches Historic Agreement',
        summary: 'World leaders gathered in Geneva reached a landmark agreement on carbon emissions, pledging to cut greenhouse gases by 45% before 2035. The deal, signed by 192 nations, includes financial commitments to support developing countries in their transition to clean energy.',
        source: 'World News',
        category: 'environment',
        publishedAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      NewsArticle(
        id: 'f2',
        title: 'AI Breakthrough: New Model Solves Complex Protein Structures',
        summary: 'Researchers at a leading tech firm announced a new artificial intelligence system capable of predicting protein structures with 98% accuracy. The breakthrough could accelerate drug discovery and transform the treatment of diseases like Alzheimer\'s and cancer.',
        source: 'Tech Today',
        category: 'technology',
        publishedAt: DateTime.now().subtract(const Duration(hours: 4)),
      ),
      NewsArticle(
        id: 'f3',
        title: 'Central Banks Signal Coordinated Rate Cuts Ahead',
        summary: 'The Federal Reserve and European Central Bank signaled a coordinated pivot toward interest rate reductions amid cooling inflation. Markets rallied on the news, with the S&P 500 gaining over 2% as investors anticipate cheaper borrowing costs in the second half of the year.',
        source: 'Finance Wire',
        category: 'business',
        publishedAt: DateTime.now().subtract(const Duration(hours: 6)),
      ),
      NewsArticle(
        id: 'f4',
        title: 'Space Agency Confirms Water Ice Discovery on Moon',
        summary: 'A space agency confirmed the presence of substantial water ice deposits in permanently shadowed craters near the lunar south pole. The finding strengthens the case for establishing a permanent lunar base and could provide resources for future deep-space missions to Mars.',
        source: 'Science Daily',
        category: 'science',
        publishedAt: DateTime.now().subtract(const Duration(hours: 8)),
      ),
      NewsArticle(
        id: 'f5',
        title: 'Major Trade Deal Reshapes Asia-Pacific Commerce',
        summary: 'Fifteen Asia-Pacific nations signed a sweeping trade agreement eliminating tariffs on thousands of goods and establishing common digital commerce standards. Economists project the deal will add \$500 billion to regional GDP over the next decade while creating millions of jobs.',
        source: 'Global Trade',
        category: 'business',
        publishedAt: DateTime.now().subtract(const Duration(hours: 10)),
      ),
      NewsArticle(
        id: 'f6',
        title: 'Breakthrough in Quantum Computing Achieved',
        summary: 'Scientists demonstrated a quantum computer solving in four minutes a problem that would take classical supercomputers ten thousand years. The milestone, called quantum supremacy in a real-world application, opens new possibilities for materials science and cryptography.',
        source: 'Tech Wire',
        category: 'technology',
        publishedAt: DateTime.now().subtract(const Duration(hours: 12)),
      ),
      NewsArticle(
        id: 'f7',
        title: 'Global Health Organization Issues Pandemic Preparedness Update',
        summary: 'The World Health Organization released updated global pandemic preparedness guidelines, calling on member states to invest in early-warning surveillance systems and vaccine manufacturing capacity. The report cited lessons from recent outbreaks and called for greater international cooperation.',
        source: 'Health News',
        category: 'health',
        publishedAt: DateTime.now().subtract(const Duration(hours: 14)),
      ),
      NewsArticle(
        id: 'f8',
        title: 'Renewable Energy Surpasses Fossil Fuels in EU Grid',
        summary: 'For the first time, renewable energy sources generated more than half of the European Union\'s electricity over a full calendar year. Solar and wind power led the surge, while coal usage dropped to a historic low, marking a significant step toward the bloc\'s 2050 net-zero goals.',
        source: 'Energy Report',
        category: 'environment',
        publishedAt: DateTime.now().subtract(const Duration(hours: 16)),
      ),
    ];
  }
}