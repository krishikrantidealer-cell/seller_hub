import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/product_seo.dart';
import 'package:seller_hub/presentation/dashboard/widgets/product_seo_card.dart';

void main() {
  test('FAQ JSON round-trips through the editor', () {
    final e = ProductSeoEditor.from(const ProductSeo(
      faqs: [ProductFaq(question: 'Dose?', answer: '2 ml per litre')],
    ));
    expect(e.faqJson.text, contains('"FAQPage"'));
    expect(e.validate(), isNull);
    expect(e.toSeo().faqs.single.answer, '2 ml per litre');
  });

  test('pasted Shopify script tag is accepted, broken JSON is rejected', () {
    final e = ProductSeoEditor.from(null);
    e.faqJson.text = '<script type="application/ld+json">{"@context":"https://schema.org","@type":"FAQPage",'
        '"mainEntity":[{"@type":"Question","name":"Q1","acceptedAnswer":{"@type":"Answer","text":"A1"}}]}</script>';
    expect(e.validate(), isNull);
    expect(e.faqs.single.question, 'Q1');

    e.faqJson.text = '{"@type": "FAQPage", ';
    expect(e.validate(), startsWith('FAQ Schema'));
  });

  test('limits and duration are validated', () {
    final e = ProductSeoEditor.from(null);
    e.metaDescription.text = 'x' * 161;
    expect(e.validate(), contains('160'));
    e.metaDescription.text = 'ok';
    e.videoDuration.text = 'two minutes';
    expect(e.validate(), contains('duration'));
    e.videoDuration.text = '2:30';
    expect(e.validate(), isNull);
  });

  testWidgets('cards render in edit mode with metafield rows', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final e = ProductSeoEditor.from(const ProductSeo(metaTitle: 'Neem oil'));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            ProductSeoCard(
              editor: e,
              isEditing: true,
              isDark: false,
              decoration: const BoxDecoration(),
              currentTitle: () => 'Neem Oil 1L',
              currentDescription: () => '<p>Organic</p>',
              productId: 'abc',
            ),
            ProductMetafieldsCard(editor: e, isEditing: true, isDark: false, decoration: const BoxDecoration()),
          ]),
        ),
      ),
    ));
    expect(find.text('Search engine listing'), findsOneWidget);
    expect(find.text('Meta description'), findsOneWidget);
    expect(find.text('8 of 70 characters used'), findsOneWidget);
    expect(find.text('product/'), findsOneWidget);
    expect(find.text('Product metafields'), findsOneWidget);
    expect(find.text('FAQ Schema'), findsOneWidget);
    expect(find.text('YouTube Video ID'), findsOneWidget);
  });
}
