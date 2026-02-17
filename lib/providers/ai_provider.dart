import 'package:flutter/material.dart';
import '../services/ai_agent_service.dart';
import '../models/product.dart';

/// State management for the AI Shopping Assistant.
/// Manages conversation state, loading indicators, and product results.
///
/// Security: The AI processing happens server-side. This provider
/// coordinates between the UI and the secure AIAgentService.
class AIProvider extends ChangeNotifier {
  final AIAgentService _agentService = AIAgentService();

  List<ChatMessage> get messages => _agentService.conversationHistory;
  String? get conversationId => _agentService.conversationId;
  bool _isProcessing = false;
  String? _error;
  List<Product> _currentProducts = [];
  List<AgentSuggestion> _currentSuggestions = [];
  bool _isAgentVisible = false;

  bool get isProcessing => _isProcessing;
  String? get error => _error;
  List<Product> get currentProducts => _currentProducts;
  List<AgentSuggestion> get currentSuggestions => _currentSuggestions;
  bool get isAgentVisible => _isAgentVisible;
  bool get hasMessages => messages.isNotEmpty;

  /// Initialize with default suggestions
  AIProvider() {
    _currentSuggestions = [
      AgentSuggestion(label: '🔥 Trending now', query: "What's trending right now?", icon: IconType.trending),
      AgentSuggestion(label: '💰 Best deals', query: 'Show me the best deals today', icon: IconType.deal),
      AgentSuggestion(label: '📱 Electronics', query: 'Recommend best electronics', icon: IconType.category),
      AgentSuggestion(label: '👗 Fashion', query: 'Show me trending fashion', icon: IconType.category),
      AgentSuggestion(label: '🪑 Pick a table', query: 'Help me select a dining table for 4 people', icon: IconType.search),
      AgentSuggestion(label: '🎁 Gift ideas', query: 'Recommend gift ideas', icon: IconType.heart),
    ];
  }

  /// Send a message to the AI agent (routed through secure backend)
  Future<AgentResponse?> sendMessage(String input) async {
    if (input.trim().isEmpty) return null;

    _isProcessing = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _agentService.processInput(input);

      _currentProducts = response.products;
      if (response.suggestions.isNotEmpty) {
        _currentSuggestions = response.suggestions;
      }
      _error = null;

      return response;
    } catch (e) {
      _error = 'Something went wrong. Please try again.';
      return null;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  /// Toggle agent visibility (for overlay/bottom sheet)
  void toggleAgent() {
    _isAgentVisible = !_isAgentVisible;
    notifyListeners();
  }

  void showAgent() {
    _isAgentVisible = true;
    notifyListeners();
  }

  void hideAgent() {
    _isAgentVisible = false;
    notifyListeners();
  }

  /// Clear conversation and reset state
  void clearConversation() {
    _agentService.clearConversation();
    _currentProducts = [];
    _currentSuggestions = [
      AgentSuggestion(label: '🔥 Trending now', query: "What's trending right now?", icon: IconType.trending),
      AgentSuggestion(label: '💰 Best deals', query: 'Show me the best deals today', icon: IconType.deal),
      AgentSuggestion(label: '📱 Electronics', query: 'Recommend best electronics', icon: IconType.category),
      AgentSuggestion(label: '👗 Fashion', query: 'Show me trending fashion', icon: IconType.category),
      AgentSuggestion(label: '🪑 Pick a table', query: 'Help me select a dining table for 4 people', icon: IconType.search),
      AgentSuggestion(label: '🎁 Gift ideas', query: 'Recommend gift ideas', icon: IconType.heart),
    ];
    _error = null;
    notifyListeners();
  }

  /// Get quick AI suggestion for a product
  Future<String> getProductInsight(Product product) async {
    final insights = <String>[];

    if (product.hasDiscount) {
      final discount = ((1 - product.effectivePrice / product.price) * 100).toInt();
      insights.add('🔥 $discount% off — Great deal!');
    }

    if (product.rating >= 4.5) {
      insights.add('⭐ Top rated product');
    } else if (product.rating >= 4.0) {
      insights.add('👍 Highly rated by buyers');
    }

    if (product.totalSales > 100) {
      insights.add('📦 Bestseller — ${product.totalSales}+ sold');
    }

    if (!product.inStock) {
      insights.add('⚠️ Currently out of stock');
    } else if (product.stockQuantity < 10) {
      insights.add('⏰ Only ${product.stockQuantity} left!');
    }

    return insights.isNotEmpty ? insights.join('\n') : 'Great choice! This product has good reviews.';
  }
}
