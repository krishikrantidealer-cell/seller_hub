import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/product.dart';

void main() {
  group('ProductSeo', () {
    test('parses backend seo block and keeps it on update payload', () {
      final product = Product.fromJson({
        'id': '64b7f0c2a1b2c3d4e5f60718',
        'title': 'Flowie Booster',
        'seo': {
          'metaTitle': 'Nitrobenzene 35% Flowering Booster',
          'metaDescription': 'Dose 35–40 ml per pump.',
          'urlHandle': 'nitrobenzene-35-flowering-booster',
          'faqs': [
            {'question': 'Dose?', 'answer': '35 ml'},
          ],
          'youtubeVideoId': 'dQw4w9WgXcQ',
          'videoDuration': 'PT2M30S',
          'videoUploadDate': '2026-12-01',
        },
      });

      expect(product.seo, isNotNull);
      expect(product.seo!.faqs.single.question, 'Dose?');
      final payload = product.toAdminUpdatePayload();
      expect((payload['seo'] as Map)['urlHandle'], 'nitrobenzene-35-flowering-booster');
      expect(Product.fromJson(product.toJson()).seo, product.seo);
    });

    test('product without seo never sends one', () {
      final product = Product.fromJson({'id': '64b7f0c2a1b2c3d4e5f60718', 'title': 'Plain'});
      expect(product.seo, isNull);
      expect(product.toAdminUpdatePayload().containsKey('seo'), isFalse);
      expect(product.toAdminCreatePayload().containsKey('seo'), isFalse);
    });

    test('handleize and duration helpers', () {
      expect(ProductSeo.handleize('Nitrobenzene 35% Booster & Flowie!'), 'nitrobenzene-35-booster-and-flowie');
      expect(ProductSeo.durationToClock('PT2M30S'), '2:30');
      expect(ProductSeo.durationToClock('PT1H2M5S'), '1:02:05');
    });

    test('reads FAQs from Shopify FAQPage JSON-LD', () {
      final jsonLd = jsonDecode('''
      {
        "@context": "https://schema.org",
        "@type": "FAQPage",
        "mainEntity": [
          {"@type": "Question", "name": "What is the dose?",
           "acceptedAnswer": {"@type": "Answer", "text": "<p>35–40 ml per 15 L pump.</p>"}},
          {"@type": "Question", "name": "When to spray?",
           "acceptedAnswer": {"@type": "Answer", "text": "Before flowering."}}
        ]
      }''');
      final faqs = ProductSeo.faqsFromJsonLd(jsonLd);
      expect(faqs.length, 2);
      expect(faqs.first.answer, '35–40 ml per 15 L pump.');
    });
  });
}
