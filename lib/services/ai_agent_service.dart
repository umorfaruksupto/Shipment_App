import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/product.dart';
import 'product_service.dart';
import 'api_client.dart';

/// ─── Agent Intent Types ────────────────────────────────────────
enum AgentIntent {
  searchProduct,
  recommendProduct,
  compareProducts,
  selectItem,
  findDeals,
  findByCategory,
  findByBudget,
  trackOrder,
  styleAdvice,
  generalQuestion,
  greeting,
  unknown,
}

/// ─── Agent Action — represents a parsed user command ───────────
class AgentAction {
  final AgentIntent intent;
  final Map<String, dynamic> parameters;
  final double confidence;

  AgentAction({
    required this.intent,
    this.parameters = const {},
    this.confidence = 0.0,
  });
}

/// ─── Agent Response — what the AI returns to the user ──────────
class AgentResponse {
  final String message;
  final List<Product> products;
  final List<AgentSuggestion> suggestions;
  final AgentResponseType type;
  final Map<String, dynamic>? metadata;

  AgentResponse({
    required this.message,
    this.products = const [],
    this.suggestions = const [],
    this.type = AgentResponseType.text,
    this.metadata,
  });
}

enum AgentResponseType {
  text,
  productList,
  productComparison,
  recommendation,
  actionConfirmation,
  error,
}

/// ─── Quick suggestion chips for the user ───────────────────────
class AgentSuggestion {
  final String label;
  final String query;
  final IconType icon;

  AgentSuggestion({
    required this.label,
    required this.query,
    this.icon = IconType.search,
  });

  /// Parse from backend JSON
  factory AgentSuggestion.fromJson(Map<String, dynamic> json) {
    return AgentSuggestion(
      label: json['label'] as String? ?? '',
      query: json['query'] as String? ?? '',
      icon: _parseIconType(json['icon'] as String?),
    );
  }

  static IconType _parseIconType(String? icon) {
    switch (icon) {
      case 'category':
        return IconType.category;
      case 'deal':
        return IconType.deal;
      case 'trending':
        return IconType.trending;
      case 'compare':
        return IconType.compare;
      case 'style':
        return IconType.style;
      case 'cart':
        return IconType.cart;
      case 'heart':
        return IconType.heart;
      default:
        return IconType.search;
    }
  }
}

enum IconType {
  search,
  category,
  deal,
  trending,
  compare,
  style,
  cart,
  heart,
}

/// ─── Chat message model ────────────────────────────────────────
class ChatMessage {
  final String id;
  final String content;
  final bool isUser;
  final DateTime timestamp;
  final AgentResponse? agentResponse;

  ChatMessage({
    required this.id,
    required this.content,
    required this.isUser,
    required this.timestamp,
    this.agentResponse,
  });
}

/// ═══════════════════════════════════════════════════════════════
/// AI AGENT SERVICE — Backend-Powered Shopping Assistant
/// ═══════════════════════════════════════════════════════════════
///
/// SECURITY ARCHITECTURE:
/// • All AI processing happens server-side via Edge Function
/// • API keys never touch the client
/// • JWT authentication on every request
/// • Rate limiting enforced server-side
/// • Falls back to local keyword matching when offline
///
/// The service calls the `ai-agent-chat` Edge Function which:
/// 1. Authenticates the user
/// 2. Detects intent and searches products
/// 3. Calls Gemini AI for natural language responses
/// 4. Returns structured JSON with message + products + suggestions
///
class AIAgentService {
  final ApiClient _apiClient = ApiClient();
  final ProductService _productService = ProductService();
  final SupabaseClient _supabase = Supabase.instance.client;

  // Local conversation state
  final List<ChatMessage> _conversationHistory = [];
  String? _conversationId;

  List<ChatMessage> get conversationHistory => _conversationHistory;
  String? get conversationId => _conversationId;

  // ─── Process user input via backend ──────────────────────────
  Future<AgentResponse> processInput(String userInput) async {
    final input = userInput.trim();
    if (input.isEmpty) {
      return AgentResponse(
        message: "I didn't catch that. What are you looking for today?",
        type: AgentResponseType.text,
        suggestions: _getDefaultSuggestions(),
      );
    }

    // Add user message to local history
    _conversationHistory.add(ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: input,
      isUser: true,
      timestamp: DateTime.now(),
    ));

    try {
      // Check if user is authenticated
      final session = _supabase.auth.currentSession;
      if (session == null) {
        // Not logged in — use offline fallback
        return await _offlineFallback(input);
      }

      // Call backend Edge Function
      final response = await _apiClient.invoke('ai-agent-chat', {
        'message': input,
        'conversationId': _conversationId,
      });

      // Parse conversation ID
      _conversationId = response['conversationId'] as String?;

      // Parse products
      final productList = <Product>[];
      if (response['products'] != null) {
        for (final pJson in (response['products'] as List)) {
          try {
            productList
                .add(_parseBackendProduct(pJson as Map<String, dynamic>));
          } catch (e) {
            debugPrint('Failed to parse product: $e');
          }
        }
      }

      // Parse suggestions
      final suggestions = <AgentSuggestion>[];
      if (response['suggestions'] != null) {
        for (final sJson in (response['suggestions'] as List)) {
          try {
            suggestions
                .add(AgentSuggestion.fromJson(sJson as Map<String, dynamic>));
          } catch (e) {
            debugPrint('Failed to parse suggestion: $e');
          }
        }
      }

      // Determine response type
      final type = _parseResponseType(response['type'] as String?);

      final agentResponse = AgentResponse(
        message: response['message'] as String? ?? 'Something went wrong.',
        products: productList,
        suggestions:
            suggestions.isNotEmpty ? suggestions : _getDefaultSuggestions(),
        type: type,
        metadata: response['metadata'] as Map<String, dynamic>?,
      );

      // Add agent response to local history
      _conversationHistory.add(ChatMessage(
        id: '${DateTime.now().millisecondsSinceEpoch}_agent',
        content: agentResponse.message,
        isUser: false,
        timestamp: DateTime.now(),
        agentResponse: agentResponse,
      ));

      return agentResponse;
    } on ApiException catch (e) {
      debugPrint('AI Agent API error: $e');

      if (e.isRateLimited) {
        return _errorResponse(
          "You're sending messages too fast! Please wait a moment and try again. ⏳",
        );
      }

      if (e.isUnauthorized) {
        // Fall back to offline mode
        return await _offlineFallback(input);
      }

      // For other errors, try offline fallback
      return await _offlineFallback(input);
    } catch (e) {
      debugPrint('AI Agent error: $e');
      // Network error or unexpected — use offline fallback
      return await _offlineFallback(input);
    }
  }

  // ─── Parse backend product response to Product model ─────────
  Product _parseBackendProduct(Map<String, dynamic> json) {
    final name = json['name'] as String? ?? 'Unknown Product';
    return Product(
      id: json['id'] as String,
      name: name,
      slug: name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
      description: '',
      price: (json['price'] as num?)?.toDouble() ?? 0,
      discountPrice: (json['discount_price'] as num?)?.toDouble(),
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: (json['total_reviews'] as num?)?.toInt() ?? 0,
      stockQuantity: (json['stock_quantity'] as num?)?.toInt() ?? 0,
      categoryId: '',
      sellerId: '',
      shopId: '',
      isActive: true,
      approvalStatus: 'approved',
      images: json['primary_image_url'] != null
          ? [
              ProductImage(
                id: 'ai_${json['id']}',
                productId: json['id'] as String,
                imageUrl: json['primary_image_url'] as String,
                isPrimary: true,
              ),
            ]
          : [],
    );
  }

  // ─── Parse response type string ──────────────────────────────
  AgentResponseType _parseResponseType(String? type) {
    switch (type) {
      case 'productList':
        return AgentResponseType.productList;
      case 'productComparison':
        return AgentResponseType.productComparison;
      case 'recommendation':
        return AgentResponseType.recommendation;
      case 'actionConfirmation':
        return AgentResponseType.actionConfirmation;
      case 'error':
        return AgentResponseType.error;
      default:
        return AgentResponseType.text;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  // OFFLINE FALLBACK — Smart local matching when backend is down
  // ═══════════════════════════════════════════════════════════════

  /// Extract meaningful search keywords from natural language input
  String _extractSearchKeywords(String input) {
    final lower = input.toLowerCase();

    // Remove common filler words to get product keywords
    final stopWords = {
      'i',
      'want',
      'need',
      'find',
      'show',
      'me',
      'a',
      'an',
      'the',
      'some',
      'any',
      'get',
      'looking',
      'for',
      'search',
      'order',
      'buy',
      'please',
      'can',
      'you',
      'help',
      'recommend',
      'suggest',
      'best',
      'good',
      'nice',
      'great',
      'awesome',
      'like',
      'something',
      'give',
      'have',
      'do',
      'does',
      'is',
      'are',
      'was',
      'were',
      'what',
      'which',
      'where',
      'how',
      'that',
      'this',
      'it',
      'to',
      'of',
      'in',
      'on',
      'with',
      'and',
      'or',
      'but',
      'not',
      'my',
      'would',
      'could',
      'should',
      'will',
      'shall',
      'may',
      'might',
      'then',
      'boom',
      'just',
      'really',
      'very',
      'so',
      'too',
      'also',
    };

    final words = lower
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1 && !stopWords.contains(w))
        .toList();

    return words.join(' ');
  }

  /// Extract budget from natural language (e.g. "under 5000", "below 2000 taka")
  double? _extractBudget(String input) {
    final budgetPatterns = [
      RegExp(r'under\s*৳?\s*(\d[\d,]*)', caseSensitive: false),
      RegExp(r'below\s*৳?\s*(\d[\d,]*)', caseSensitive: false),
      RegExp(r'within\s*৳?\s*(\d[\d,]*)', caseSensitive: false),
      RegExp(r'budget\s*(is|of)?\s*৳?\s*(\d[\d,]*)', caseSensitive: false),
      RegExp(r'(\d[\d,]*)\s*(taka|bdt|tk)', caseSensitive: false),
      RegExp(r'৳\s*(\d[\d,]*)', caseSensitive: false),
    ];

    for (final pattern in budgetPatterns) {
      final match = pattern.firstMatch(input);
      if (match != null) {
        final numStr = (match.groupCount >= 2 ? match.group(2) : match.group(1))
            ?.replaceAll(',', '');
        if (numStr != null) {
          final val = double.tryParse(numStr);
          if (val != null && val > 0) return val;
        }
      }
    }
    return null;
  }

  Future<AgentResponse> _offlineFallback(String input) async {
    debugPrint('[AIAgent] Using offline fallback for: $input');
    final lower = input.toLowerCase();

    // Simple greeting check
    final greetings = ['hi', 'hello', 'hey', 'assalamu', 'salam', 'sup', 'yo'];
    if (greetings.any((g) => lower.startsWith(g))) {
      final response = AgentResponse(
        message: "Hello! 👋 Welcome to **BongoPortus**!\n\n"
            "I'm your AI shopping assistant. Just tell me what you're looking for "
            "— like **\"a white dress\"** or **\"blue sneakers under 3000\"** "
            "— and I'll find it for you!\n\n"
            "What can I help you find?",
        type: AgentResponseType.text,
        suggestions: _getDefaultSuggestions(),
      );
      _addAgentMessage(response);
      return response;
    }

    // Extract keywords and budget for smarter search
    final keywords = _extractSearchKeywords(input);
    final budget = _extractBudget(input);

    // Try to search products locally with extracted keywords
    try {
      // Try keyword search first, then fall back to raw input
      List<Product> products = [];
      if (keywords.isNotEmpty) {
        products = await _productService.searchProducts(keywords, limit: 10);
      }
      if (products.isEmpty) {
        products = await _productService.searchProducts(input, limit: 10);
      }

      // Apply budget filter locally
      if (budget != null && products.isNotEmpty) {
        products = products.where((p) => p.effectivePrice <= budget).toList();
      }

      if (products.isNotEmpty) {
        // Sort by rating for recommendations
        products.sort((a, b) => b.rating.compareTo(a.rating));

        final top = products.first;
        final budgetStr = budget != null ? ' under **৳${budget.toInt()}**' : '';
        final hasDiscount = products.any((p) => p.hasDiscount);

        String message =
            "🔍 Found **${products.length} products**$budgetStr:\n\n"
            "🏆 **Top Pick:** ${top.name}\n"
            "   ৳${top.effectivePrice.toInt()}";

        if (top.hasDiscount) {
          final disc = ((1 - top.effectivePrice / top.price) * 100).toInt();
          message += " ~~৳${top.price.toInt()}~~ ($disc% OFF!)";
        }
        message +=
            " | ${top.rating.toStringAsFixed(1)}⭐ (${top.totalReviews} reviews)";

        if (products.length > 1) {
          message +=
              "\n\nPlus **${products.length - 1}** more options below! 👇";
        }

        final suggestions = <AgentSuggestion>[
          if (hasDiscount)
            AgentSuggestion(
              label: '🔥 Best deals',
              query: 'Show me the best deals',
              icon: IconType.deal,
            ),
          AgentSuggestion(
            label: '⭐ Top rated',
            query: 'Show highest rated products',
            icon: IconType.trending,
          ),
          if (budget == null)
            AgentSuggestion(
              label: '💰 Under ৳5000',
              query: 'Find products under 5000 BDT',
              icon: IconType.deal,
            ),
          AgentSuggestion(
            label: '🔄 More options',
            query: 'Show me more similar products',
            icon: IconType.search,
          ),
        ];

        final response = AgentResponse(
          message: message,
          products: products.take(8).toList(),
          type: AgentResponseType.productList,
          suggestions: suggestions.take(4).toList(),
        );
        _addAgentMessage(response);
        return response;
      }
    } catch (e) {
      debugPrint('Offline search failed: $e');
    }

    // No products found fallback
    final response = AgentResponse(
      message: "I couldn't find products matching **\"$input\"**.\n\n"
          "💡 **Try:**\n"
          "• Use simpler keywords like **\"red shoes\"** or **\"laptop\"**\n"
          "• Browse our categories below\n"
          "• Sign in for AI-powered smart search!",
      type: AgentResponseType.text,
      suggestions: [
        AgentSuggestion(
            label: '📱 Electronics',
            query: 'Show me electronics',
            icon: IconType.category),
        AgentSuggestion(
            label: '👗 Fashion',
            query: 'Show me fashion items',
            icon: IconType.category),
        AgentSuggestion(
            label: '🏠 Home & Living',
            query: 'Show me home products',
            icon: IconType.category),
        AgentSuggestion(
            label: '🔥 Trending',
            query: "What's trending right now?",
            icon: IconType.trending),
      ],
    );
    _addAgentMessage(response);
    return response;
  }

  // ─── Helper: add agent message to history ────────────────────
  void _addAgentMessage(AgentResponse response) {
    _conversationHistory.add(ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}_agent',
      content: response.message,
      isUser: false,
      timestamp: DateTime.now(),
      agentResponse: response,
    ));
  }

  // ─── Helper: error response ──────────────────────────────────
  AgentResponse _errorResponse(String message) {
    final response = AgentResponse(
      message: message,
      type: AgentResponseType.error,
      suggestions: _getDefaultSuggestions(),
    );
    _addAgentMessage(response);
    return response;
  }

  // ─── Default suggestions ─────────────────────────────────────
  List<AgentSuggestion> _getDefaultSuggestions() {
    return [
      AgentSuggestion(
          label: '🔥 Trending now',
          query: "What's trending right now?",
          icon: IconType.trending),
      AgentSuggestion(
          label: '💰 Best deals',
          query: 'Show me the best deals today',
          icon: IconType.deal),
      AgentSuggestion(
          label: '📱 Electronics',
          query: 'Recommend best electronics',
          icon: IconType.category),
      AgentSuggestion(
          label: '👗 Fashion',
          query: 'Show me trending fashion',
          icon: IconType.category),
      AgentSuggestion(
          label: '🪑 Pick a table',
          query: 'Help me select a dining table for 4 people',
          icon: IconType.search),
      AgentSuggestion(
          label: '🎁 Gift ideas',
          query: 'Recommend gift ideas',
          icon: IconType.heart),
    ];
  }

  // ─── Clear conversation ──────────────────────────────────────
  void clearConversation() {
    _conversationHistory.clear();
    _conversationId = null;
  }
}
