import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/presentation/dashboard/widgets/seller_picture.dart';

void main() {
  Future<void> show(WidgetTester tester, String? url) => tester.pumpWidget(MaterialApp(
        home: Center(
          child: SellerPicture(url: url, size: 30, radius: 7, iconColor: Colors.green, background: Colors.grey),
        ),
      ));

  testWidgets('shows the saved shop picture', (tester) async {
    await show(tester, 'https://example.com/shop.png');
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, 'https://example.com/shop.png');
  });

  testWidgets('shows a shop icon when the picture can not be loaded', (tester) async {
    await show(tester, 'https://example.com/shop.png');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.storefront_rounded), findsOneWidget);
  });

  testWidgets('shows a shop icon when no picture is saved', (tester) async {
    await show(tester, ' ');
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.storefront_rounded), findsOneWidget);
  });
}
