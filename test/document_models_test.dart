import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shipping_system/models/document_models.dart';
import 'package:shipping_system/services/amount_to_words.dart';

void main() {
  group('ShippingInvoice', () {
    test('calculates subtotal and total after discount', () {
      const invoice = ShippingInvoice(
        chargeLines: [
          ChargeLine(payee: 'أجور شحن', description: 'حاوية', amount: '120.00'),
          ChargeLine(payee: 'رسوم', description: 'مناولة', amount: '30'),
        ],
        discount: '5.00',
      );

      expect(invoice.subtotal, 150);
      expect(invoice.total, 145);
    });

    test('round-trips invoice and charge lines through JSON', () {
      const invoice = ShippingInvoice(
        invoiceNumber: '878',
        invoiceDate: '03/11/2026',
        customerName: 'عميل تجريبي',
        chargeLines: [
          ChargeLine(
            payee: 'أجور شحن',
            description: 'حاوية',
            amount: '34484.00',
          ),
        ],
      );

      final decoded =
          jsonDecode(jsonEncode(invoice.toJson())) as Map<String, dynamic>;
      final restored = ShippingInvoice.fromJson(decoded);

      expect(restored.invoiceNumber, invoice.invoiceNumber);
      expect(restored.customerName, invoice.customerName);
      expect(restored.chargeLines.single.payee, 'أجور شحن');
      expect(restored.total, 34484);
    });
  });

  group('CompanyProfile and linked receipt', () {
    test('round-trips company identity, logo and signature labels', () {
      const profile = CompanyProfile(
        arabicName: 'شركة جديدة',
        englishName: 'New Shipping Co.',
        email: 'sales@example.com',
        website: 'www.example.com',
        paymentDetails: 'بن حدير للصرافة',
        logoPath: r'C:\company\logo.png',
        invoiceSignatureLabel: 'المحاسب / الختم',
        signature1Label: 'المستلم',
        signature2Label: 'المحاسب',
        signature3Label: '',
      );

      final decoded =
          jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>;
      final restored = CompanyProfile.fromJson(decoded);

      expect(restored.arabicName, profile.arabicName);
      expect(restored.englishName, profile.englishName);
      expect(restored.email, 'sales@example.com');
      expect(restored.website, 'www.example.com');
      expect(restored.paymentDetails, 'بن حدير للصرافة');
      expect(restored.invoiceSignatureLabel, 'المحاسب / الختم');
      expect(restored.logoPath, profile.logoPath);
      expect(restored.receiptSignatureLabels, ['المستلم', 'المحاسب', '']);
    });

    test('provides defaults when loading legacy company profile JSON', () {
      final restored = CompanyProfile.fromJson({'arabicName': 'شركة قديمة'});

      expect(restored.arabicName, 'شركة قديمة');
      expect(restored.email, '');
      expect(restored.website, 'www.ceramshipping.com');
      expect(restored.paymentDetails, 'بن حدير للصرافة');
      expect(restored.invoiceSignatureLabel, 'التوقيع والختم / المحاسب');
    });

    test('round-trips the source invoice number on a receipt', () {
      const receipt = ReceiptVoucher(
        receiptNumber: 'R-2',
        sourceInvoiceNumber: 'INV-7',
      );

      final decoded =
          jsonDecode(jsonEncode(receipt.toJson())) as Map<String, dynamic>;
      final restored = ReceiptVoucher.fromJson(decoded);

      expect(restored.sourceInvoiceNumber, 'INV-7');
    });
  });

  group('AmountToWordsArabic', () {
    test('includes currency and wraps the amount with the standard phrase', () {
      final words = AmountToWordsArabic.convert(34484, 'USD');

      expect(words, contains('دولار أمريكي'));
      expect(words, contains('ألف'));
      expect(words, startsWith('فقط '));
      expect(words, endsWith('لا غير'));
    });

    test('includes minor units when the amount contains cents', () {
      final words = AmountToWordsArabic.convert(12.50, 'USD');

      expect(words, contains('سنت'));
    });

    test('uses natural Arabic grammar for thousand scales', () {
      expect(AmountToWordsArabic.convert(1000, 'USD'), 'فقط ألف دولار أمريكي لا غير');
      expect(AmountToWordsArabic.convert(2000, 'USD'), 'فقط ألفان دولار أمريكي لا غير');
      expect(
        AmountToWordsArabic.convert(35005, 'USD'),
        'فقط خمسة وثلاثون ألف وخمسة دولار أمريكي لا غير',
      );
    });

    test('handles formatted and Arabic-Indic decimal input in parseAmount', () {
      expect(parseAmount('34,484.00'), 34484);
      expect(parseAmount('١٢٬٣٤٥٫٥٠'), 12345.5);
    });
  });
}
