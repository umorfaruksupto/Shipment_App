import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../providers/ai_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../services/ai_agent_service.dart';
import '../../models/product.dart';

class AIAgentScreen extends StatefulWidget {
  final String? initialQuery;
  const AIAgentScreen({super.key, this.initialQuery});

  @override
  State<AIAgentScreen> createState() => _AIAgentScreenState();
}

class _AIAgentScreenState extends State<AIAgentScreen>
    with TickerProviderStateMixin {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocus = FocusNode();

  late AnimationController _entryAnimCtrl;
  late AnimationController _pulseCtrl;
  late AnimationController _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    _entryAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();

    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _sendMessage(widget.initialQuery!);
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _inputFocus.dispose();
    _entryAnimCtrl.dispose();
    _pulseCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    _inputController.clear();
    _inputFocus.unfocus();
    await context.read<AIProvider>().sendMessage(text);
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: Column(
        children: [
          _buildGlassAppBar(),
          Expanded(child: _buildChatArea()),
          _buildInputArea(),
        ],
      ),
    );
  }

  // ── Premium dark app bar ──
  Widget _buildGlassAppBar() {
    return Container(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A1A2E).withAlpha(40),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 16),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_ios_rounded,
                  size: 20, color: Colors.white),
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/'),
            ),
            // AI avatar with glow
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, __) => Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primaryColor
                          .withAlpha((40 + _pulseCtrl.value * 30).toInt()),
                      blurRadius: 12 + _pulseCtrl.value * 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_awesome,
                    color: Colors.white, size: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'AI Shopping Assistant',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: AppTheme.successColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.successColor.withAlpha(120),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Online \u2022 Powered by Gemini AI',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withAlpha(140),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: IconButton(
                icon: const Icon(Icons.refresh_rounded,
                    size: 20, color: Colors.white70),
                tooltip: 'New chat',
                onPressed: () => context.read<AIProvider>().clearConversation(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatArea() {
    return Consumer<AIProvider>(
      builder: (context, ai, _) {
        if (ai.messages.isEmpty) {
          return _buildWelcomeScreen(ai);
        }

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          itemCount: ai.messages.length + (ai.isProcessing ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == ai.messages.length && ai.isProcessing) {
              return _buildTypingIndicator();
            }
            final message = ai.messages[index];
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (_, val, child) => Opacity(
                opacity: val,
                child: Transform.translate(
                  offset: Offset(0, 20 * (1 - val)),
                  child: child,
                ),
              ),
              child: _buildMessageBubble(message),
            );
          },
        );
      },
    );
  }

  Widget _buildWelcomeScreen(AIProvider ai) {
    return FadeTransition(
      opacity: _entryAnimCtrl,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 16),
            _buildAnimatedAvatar(),
            const SizedBox(height: 28),
            const Text(
              'What are you looking for?',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppTheme.secondaryColor,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Describe what you want in your own words.\nI\'ll find the perfect products for you!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade500,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
            _buildExampleCards(),
            const SizedBox(height: 28),
            _buildFeatureRow(),
            const SizedBox(height: 28),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Quick searches',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: AppTheme.secondaryColor,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildSuggestionChips(ai.currentSuggestions),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimatedAvatar() {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (_, __) {
        final p = _pulseCtrl.value;
        return SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        AppTheme.primaryColor.withAlpha((20 + p * 30).toInt()),
                    width: 2,
                  ),
                ),
              ),
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        AppTheme.primaryColor.withAlpha((30 + p * 20).toInt()),
                    width: 1.5,
                  ),
                ),
              ),
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primaryColor.withAlpha(60),
                      blurRadius: 24 + p * 12,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_awesome,
                    color: Colors.white, size: 36),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildExampleCards() {
    final examples = [
      {
        'query': 'I want a white dress for a party',
        'icon': Icons.checkroom_rounded,
        'gradient': const [Color(0xFFEC4899), Color(0xFFF472B6)],
      },
      {
        'query': 'Find me a laptop under 50000 taka',
        'icon': Icons.laptop_mac_rounded,
        'gradient': const [Color(0xFF6366F1), Color(0xFF818CF8)],
      },
      {
        'query': 'Best wireless headphones for music',
        'icon': Icons.headphones_rounded,
        'gradient': const [Color(0xFF22C55E), Color(0xFF4ADE80)],
      },
    ];

    return Column(
      children: examples.map((e) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: () => _sendMessage(e['query'] as String),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(6),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient:
                          LinearGradient(colors: e['gradient'] as List<Color>),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(e['icon'] as IconData,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '"${e['query'] as String}"',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.secondaryColor,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tap to try',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade400),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_ios_rounded,
                      size: 14, color: Colors.grey.shade300),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFeatureRow() {
    final features = [
      {
        'icon': Icons.search_rounded,
        'label': 'Natural\nSearch',
        'color': AppTheme.infoColor
      },
      {
        'icon': Icons.auto_awesome,
        'label': 'AI\nRecommend',
        'color': AppTheme.primaryColor
      },
      {
        'icon': Icons.compare_arrows_rounded,
        'label': 'Compare\nProducts',
        'color': AppTheme.successColor
      },
      {
        'icon': Icons.local_offer_rounded,
        'label': 'Best\nDeals',
        'color': const Color(0xFF8B5CF6)
      },
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: features.map((f) {
        return Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: (f['color'] as Color).withAlpha(18),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(f['icon'] as IconData,
                  color: f['color'] as Color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              f['label'] as String,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
                height: 1.3,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildSuggestionChips(List<AgentSuggestion> suggestions) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: suggestions.map((s) {
        return GestureDetector(
          onTap: () => _sendMessage(s.query),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.primaryColor.withAlpha(30)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withAlpha(4),
                    blurRadius: 8,
                    offset: const Offset(0, 2)),
              ],
            ),
            child: Text(
              s.label,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryColor),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMessageBubble(ChatMessage message) {
    if (message.isUser) return _buildUserBubble(message);
    return _buildAgentBubble(message);
  }

  Widget _buildUserBubble(ChatMessage message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 48),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(4),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1A1A2E).withAlpha(30),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            message.content,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAgentBubble(ChatMessage message) {
    final response = message.agentResponse;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16, right: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.auto_awesome,
                    color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(20),
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(6),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: _buildMarkdownText(message.content),
                ),
              ),
            ],
          ),

          // Product section
          if (response != null && response.products.isNotEmpty) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(left: 44),
              child: Row(
                children: [
                  Icon(Icons.shopping_bag_outlined,
                      size: 15, color: Colors.grey.shade500),
                  const SizedBox(width: 6),
                  Text(
                    '${response.products.length} products found',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildProductScroll(response.products),
          ],

          // Suggestions
          if (response != null && response.suggestions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 44),
              child: _buildSuggestionChips(response.suggestions),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMarkdownText(String text) {
    final spans = <TextSpan>[];
    final parts = text.split(RegExp(r'(\*\*[^*]+\*\*|~~[^~]+~~|_[^_]+_)'));
    final boldPattern = RegExp(r'^\*\*(.+)\*\*$');
    final strikePattern = RegExp(r'^~~(.+)~~$');
    final italicPattern = RegExp(r'^_(.+)_$');

    for (final part in parts) {
      final boldMatch = boldPattern.firstMatch(part);
      final strikeMatch = strikePattern.firstMatch(part);
      final italicMatch = italicPattern.firstMatch(part);

      if (boldMatch != null) {
        spans.add(TextSpan(
          text: boldMatch.group(1),
          style: const TextStyle(
              fontWeight: FontWeight.w700, color: AppTheme.secondaryColor),
        ));
      } else if (strikeMatch != null) {
        spans.add(TextSpan(
          text: strikeMatch.group(1),
          style: const TextStyle(
              decoration: TextDecoration.lineThrough, color: Colors.grey),
        ));
      } else if (italicMatch != null) {
        spans.add(TextSpan(
          text: italicMatch.group(1),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ));
      } else {
        spans.add(TextSpan(text: part));
      }
    }

    return Text.rich(
      TextSpan(
        children: spans,
        style:
            TextStyle(fontSize: 14, color: Colors.grey.shade700, height: 1.5),
      ),
    );
  }

  Widget _buildProductScroll(List<Product> products) {
    return SizedBox(
      height: 245,
      child: ListView.separated(
        padding: const EdgeInsets.only(left: 44, right: 16),
        scrollDirection: Axis.horizontal,
        itemCount: products.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          return SizedBox(
            width: 165,
            child: _AIProductCard(
              product: products[index],
              rank: index + 1,
              onTap: () => context.push('/product/${products[index].id}'),
              onAddToCart: () => _addToCart(products[index]),
            ),
          );
        },
      ),
    );
  }

  void _addToCart(Product product) {
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.login_rounded, color: Colors.white, size: 18),
              SizedBox(width: 10),
              Text('Please sign in to add items to cart'),
            ],
          ),
          backgroundColor: AppTheme.warningColor,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }
    context
        .read<CartProvider>()
        .addToCart(userId: auth.userId!, productId: product.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded,
                color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text('${product.name} added to cart!')),
          ],
        ),
        backgroundColor: AppTheme.successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, right: 48),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: BorderRadius.circular(11),
            ),
            child:
                const Icon(Icons.auto_awesome, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withAlpha(6),
                    blurRadius: 12,
                    offset: const Offset(0, 4)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Searching',
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade400,
                        fontWeight: FontWeight.w500)),
                const SizedBox(width: 8),
                ...List.generate(3, (i) {
                  return AnimatedBuilder(
                    animation: _shimmerCtrl,
                    builder: (_, __) {
                      final phase = (_shimmerCtrl.value + i * 0.2) % 1.0;
                      final scale = 0.5 + (phase < 0.5 ? phase : 1 - phase);
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor
                              .withAlpha((100 + scale * 155).toInt()),
                          shape: BoxShape.circle,
                        ),
                      );
                    },
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputArea() {
    return Consumer<AIProvider>(
      builder: (context, ai, _) {
        return Container(
          padding: EdgeInsets.fromLTRB(
              16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withAlpha(8),
                  blurRadius: 20,
                  offset: const Offset(0, -6)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ai.messages.length <= 2 && ai.currentSuggestions.isNotEmpty)
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: ai.currentSuggestions.take(4).length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final s = ai.currentSuggestions[i];
                      return GestureDetector(
                        onTap: () => _sendMessage(s.query),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppTheme.primaryColor.withAlpha(8),
                                AppTheme.primaryColor.withAlpha(15)
                              ],
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: AppTheme.primaryColor.withAlpha(25)),
                          ),
                          child: Text(
                            s.label,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryColor),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              if (ai.messages.length <= 2 && ai.currentSuggestions.isNotEmpty)
                const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: TextField(
                        controller: _inputController,
                        focusNode: _inputFocus,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _sendMessage,
                        maxLines: 1,
                        style: const TextStyle(fontSize: 15),
                        decoration: InputDecoration(
                          hintText: 'Describe what you\'re looking for...',
                          hintStyle: TextStyle(
                              color: Colors.grey.shade400, fontSize: 14),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(left: 14, right: 4),
                            child: Icon(Icons.auto_awesome,
                                color: AppTheme.primaryColor.withAlpha(100),
                                size: 20),
                          ),
                          prefixIconConstraints:
                              const BoxConstraints(minWidth: 38),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: ai.isProcessing
                        ? null
                        : () => _sendMessage(_inputController.text),
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: ai.isProcessing
                            ? LinearGradient(colors: [
                                Colors.grey.shade400,
                                Colors.grey.shade500
                              ])
                            : const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFF6B35), Color(0xFFFF8F66)],
                              ),
                        shape: BoxShape.circle,
                        boxShadow: ai.isProcessing
                            ? []
                            : [
                                BoxShadow(
                                    color: AppTheme.primaryColor.withAlpha(50),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4))
                              ],
                      ),
                      child: ai.isProcessing
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.5, color: Colors.white),
                            )
                          : const Icon(Icons.send_rounded,
                              color: Colors.white, size: 22),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// AI PRODUCT CARD — Premium card for AI search results
// ═══════════════════════════════════════════════════════════════
class _AIProductCard extends StatelessWidget {
  final Product product;
  final int rank;
  final VoidCallback onTap;
  final VoidCallback onAddToCart;

  const _AIProductCard({
    required this.product,
    required this.rank,
    required this.onTap,
    required this.onAddToCart,
  });

  @override
  Widget build(BuildContext context) {
    final hasDiscount = product.hasDiscount;
    final discountPercent = hasDiscount
        ? ((1 - product.effectivePrice / product.price) * 100).toInt()
        : 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withAlpha(8),
                blurRadius: 16,
                offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image area
            Stack(
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(16)),
                  child: Container(
                    height: 115,
                    width: double.infinity,
                    color: const Color(0xFFF3F4F6),
                    child: product.primaryImageUrl != null
                        ? Image.network(
                            product.primaryImageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Center(
                                child: Icon(Icons.image_outlined,
                                    size: 36, color: Colors.grey.shade300)),
                          )
                        : Center(
                            child: Icon(Icons.image_outlined,
                                size: 36, color: Colors.grey.shade300)),
                  ),
                ),
                // Rank badge
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: rank == 1
                          ? const LinearGradient(
                              colors: [Color(0xFFFFD700), Color(0xFFFFA500)])
                          : rank == 2
                              ? const LinearGradient(colors: [
                                  Color(0xFFC0C0C0),
                                  Color(0xFF999999)
                                ])
                              : rank == 3
                                  ? const LinearGradient(colors: [
                                      Color(0xFFCD7F32),
                                      Color(0xFFA0522D)
                                    ])
                                  : AppTheme.primaryGradient,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withAlpha(25),
                            blurRadius: 4,
                            offset: const Offset(0, 2))
                      ],
                    ),
                    child: Text(
                      rank <= 3
                          ? ['\u{1F947}', '\u{1F948}', '\u{1F949}'][rank - 1]
                          : '#$rank',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                // Discount badge
                if (hasDiscount)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        '-$discountPercent%',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                // Cart button
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: onAddToCart,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withAlpha(15),
                              blurRadius: 6,
                              offset: const Offset(0, 2))
                        ],
                      ),
                      child: const Icon(Icons.add_shopping_cart_rounded,
                          size: 16, color: AppTheme.primaryColor),
                    ),
                  ),
                ),
              ],
            ),
            // Product info
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: AppTheme.secondaryColor),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '\u09F3${product.effectivePrice.toInt()}',
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryColor),
                            ),
                            if (hasDiscount) ...[
                              const SizedBox(width: 4),
                              Text(
                                '\u09F3${product.price.toInt()}',
                                style: TextStyle(
                                    fontSize: 11,
                                    decoration: TextDecoration.lineThrough,
                                    color: Colors.grey.shade400),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.star_rounded,
                                size: 13, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 3),
                            Text(
                              product.rating.toStringAsFixed(1),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade600,
                                  fontWeight: FontWeight.w600),
                            ),
                            Text(
                              ' (${product.totalReviews})',
                              style: TextStyle(
                                  fontSize: 10, color: Colors.grey.shade400),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
