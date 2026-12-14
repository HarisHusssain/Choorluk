import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:delicious_stop/features/main_navigation_screen.dart';
import 'package:delicious_stop/features/order_tracking_screen.dart';

class OrderPlacedScreen extends StatelessWidget {
  final String orderId;
  final String trackingToken;
  final String orderType;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final int itemCount;
  final int totalAmount;
  final String specialInstructions;

  const OrderPlacedScreen({
    super.key,
    required this.orderId,
    this.trackingToken = '',
    required this.orderType,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddress,
    required this.itemCount,
    required this.totalAmount,
    this.specialInstructions = '',
  });

  static const Color bgCream = Color(0xFFFAF8F5);
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);

  void _goToTracking(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OrderTrackingScreen(
          orderId: orderId,
          trackingToken: trackingToken,
          orderType: orderType,
          customerName: customerName,
          customerPhone: customerPhone,
          deliveryAddress: deliveryAddress,
          itemCount: itemCount,
          totalAmount: totalAmount,
          specialInstructions: specialInstructions,
        ),
      ),
    );
  }

  void _backToMenu(BuildContext context) {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const MainNavigationScreen(initialIndex: 1),
      ),
          (route) => false,
    );
  }

  void _copyOrderId(BuildContext context) {
    if (orderId.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: orderId));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Order ID $orderId copied!'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _backToMenu(context);
        }
      },
      child: Scaffold(
        backgroundColor: bgCream,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 1. Soft Green Checkmark Circle
                    Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCEAD9),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF8BB883),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Color(0xFF3A8E3D),
                        size: 40,
                      ),
                    ),

                    const SizedBox(height: 22),

                    // 2. "Order placed!" Heading
                    const Text(
                      'Order placed!',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: darkCharcoal,
                      ),
                    ),

                    const SizedBox(height: 8),

                    // 3. Subtitle
                    Text(
                      'The kitchen has received your order.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                    const SizedBox(height: 20),

                    // 4. Order ID Pill (Tap to copy)
                    GestureDetector(
                      onTap: () => _copyOrderId(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.grey.shade200),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          orderId,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // 5. Red Link -> Opens live OrderTrackingScreen
                    GestureDetector(
                      onTap: () => _goToTracking(context),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                        child: Text(
                          'Track your order live',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: primaryRed,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),

                    // 6. Full-width Red "Back to menu" Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryRed,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _backToMenu(context),
                        child: const Text(
                          'Back to menu',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 30),

                    // 7. "POWERED BY چورلک" Pill Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'POWERED BY',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'چورلک',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: primaryRed,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}