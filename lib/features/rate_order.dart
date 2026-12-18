import 'dart:convert';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class RateOrderScreen extends StatefulWidget {
  final String orderCode;
  final String trackingToken;
  final String restaurantName;
  final VoidCallback onSubmitted;
  final VoidCallback? onSkip;

  const RateOrderScreen({
    super.key,
    required this.orderCode,
    required this.trackingToken,
    required this.restaurantName,
    required this.onSubmitted,
    this.onSkip,
  });

  @override
  State<RateOrderScreen> createState() => _RateOrderScreenState();
}

class _RateOrderScreenState extends State<RateOrderScreen> {
  static const String _baseUrl = 'https://hub.choorluk.com/api/v1';

  final TextEditingController _commentController = TextEditingController();
  int _overallRating = 0;
  int _foodRating = 0;
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submitReview() async {
    if (_overallRating == 0) {
      setState(() => _error = 'Please select an overall star rating.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final uri = Uri.parse('$_baseUrl/orders/${widget.orderCode}/review');
      final body = <String, dynamic>{
        'token': widget.trackingToken,
        'rating': _overallRating,
        if (_foodRating > 0) 'food_rating': _foodRating,
        if (_commentController.text.trim().isNotEmpty)
          'comment': _commentController.text.trim(),
      };

      final response = await http
          .post(
        uri,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (response.statusCode == 201 || response.statusCode == 200) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Thanks for your review!')),
          );
        widget.onSubmitted();
        return;
      }

      if (response.statusCode == 409) {
        // Already rated — treat as done per API guide.
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('This order has already been rated.')),
          );
        widget.onSubmitted();
        return;
      }

      String message = 'Something went wrong, please try again.';
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['message'] is String &&
            (decoded['message'] as String).trim().isNotEmpty) {
          message = (decoded['message'] as String).trim();
        }
      } catch (_) {}

      setState(() {
        _isSubmitting = false;
        _error = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = 'Network error. Please check your connection and try again.';
      });
    }
  }

  Widget _buildStarRow({
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (index) {
        final star = index + 1;
        final isSelected = star <= value;
        return IconButton(
          onPressed: _isSubmitting ? null : () => onChanged(star),
          iconSize: 36,
          icon: Icon(
            isSelected ? Icons.star_rounded : Icons.star_outline_rounded,
            color: isSelected
                ? ChoorlukColors.accentGold
                : ChoorlukColors.lightOutlineVariant,
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ChoorlukColors.brandAlabaster,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Row(
              children: [
                if (widget.onSkip != null)
                  Material(
                    color: ChoorlukColors.lightSurfaceContainerLowest,
                    shape: const CircleBorder(
                      side: BorderSide(
                        color: ChoorlukColors.lightOutlineVariant,
                      ),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _isSubmitting ? null : widget.onSkip,
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.close,
                          size: 18,
                          color: ChoorlukColors.brandEspresso,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Rate your order',
                    style: ChoorlukTypography.headlineSm(
                      color: ChoorlukColors.brandEspresso,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    ChoorlukColors.brandBurgundy,
                    ChoorlukColors.brandEspresso,
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DELIVERED · ${widget.restaurantName.toUpperCase()}',
                    style: ChoorlukTypography.labelMd(
                      color: ChoorlukColors.accentGold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'How was your order?',
                    style: ChoorlukTypography.headlineMd(color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Order ${widget.orderCode}',
                    style: ChoorlukTypography.monoMd(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ChoorlukColors.lightSurfaceContainerLowest,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: ChoorlukColors.lightOutlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Overall rating *',
                    style: ChoorlukTypography.titleMd(
                      color: ChoorlukColors.brandEspresso,
                    ),
                  ),
                  _buildStarRow(
                    value: _overallRating,
                    onChanged: (v) => setState(() {
                      _overallRating = v;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Food quality (optional)',
                    style: ChoorlukTypography.titleMd(
                      color: ChoorlukColors.brandEspresso,
                    ),
                  ),
                  _buildStarRow(
                    value: _foodRating,
                    onChanged: (v) => setState(() => _foodRating = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _commentController,
                    maxLines: 4,
                    maxLength: 1000,
                    enabled: !_isSubmitting,
                    decoration: InputDecoration(
                      hintText: 'Share a note about your food or delivery...',
                      filled: true,
                      fillColor: ChoorlukColors.brandAlabaster,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: ChoorlukColors.lightOutlineVariant,
                        ),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: ChoorlukTypography.bodyMd(
                        color: ChoorlukColors.brandCrimson,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submitReview,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ChoorlukColors.brandCrimson,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : Text(
                        'Submit review',
                        style: ChoorlukTypography.labelLg(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  if (widget.onSkip != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: _isSubmitting ? null : widget.onSkip,
                        child: Text(
                          'Skip for now',
                          style: ChoorlukTypography.labelLg(
                            color: ChoorlukColors.lightOnSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
