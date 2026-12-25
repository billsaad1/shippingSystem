import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shipping_system/data/local_database.dart';
import 'package:shipping_system/models/document_models.dart';
import 'package:shipping_system/services/logo_image_helper.dart';
import 'package:shipping_system/services/pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('detects blank and NA placeholders accurately', () {
    expect(PdfService.isBlankOrNa(''), isTrue);
    expect(PdfService.isBlankOrNa('   '), isTrue);
    expect(PdfService.isBlankOrNa('NA'), isTrue);
    expect(PdfService.isBlankOrNa('n/a'), isTrue);
    expect(PdfService.isBlankOrNa('N.A.'), isTrue);
    expect(PdfService.isBlankOrNa('none'), isTrue);
    expect(PdfService.isBlankOrNa('-'), isTrue);
    expect(PdfService.isBlankOrNa('—'), isTrue);
    expect(PdfService.isBlankOrNa('BL-001'), isFalse);

    expect(PdfService.displayOrDash('NA'), '—');
    expect(PdfService.displayOrDash('  '), '—');
    expect(PdfService.displayOrDash(' 2026-0029 '), '2026-0029');
  });

  test('splits mixed Arabic and Latin runs cleanly', () {
    final runs = PdfService.splitBidiRuns('NANSHA, CHINA نانشا، الصين');
    expect(runs.length, 2);
    expect(runs[0].isLtr, isTrue);
    expect(runs[0].text, 'NANSHA, CHINA');
    expect(runs[1].isLtr, isFalse);
    expect(runs[1].text, ' نانشا، الصين');
  });

  test('trims large light margins from logo images', () {
    final canvas = img.Image(width: 200, height: 120, numChannels: 4);
    img.fill(canvas, color: img.ColorRgba8(248, 246, 244, 255));
    img.fillRect(
      canvas,
      x1: 70,
      y1: 35,
      x2: 130,
      y2: 85,
      color: img.ColorRgba8(11, 37, 69, 255),
    );
    final raw = Uint8List.fromList(img.encodePng(canvas));
    final trimmedBytes = LogoImageHelper.trimAndNormalizeLogo(raw);
    final trimmed = img.decodeImage(trimmedBytes)!;

    expect(trimmed.width, lessThan(80));
    expect(trimmed.height, lessThan(70));
    expect(trimmed.getPixel(0, 0).a, 0);
  });

  test('generates a landscape shipping invoice PDF', () async {
    final bytes = await PdfService.invoice(
      const ShippingInvoice(
        invoiceNumber: '2026-0029',
        invoiceDate: '25/12/2026',
        customerName: 'AL AZZANY TRADING CENTER',
        customerNumber: '2026-0453',
        billOfLadingNumber: 'GGZ3338862',
        releaseMethod: 'NA',
        transportName: 'CMA CGM AMAZONIA',
        voyageNumber: 'RX2090W19',
        portOfLoading: 'NANSHA, CHINA نانشا، الصين',
        portOfDischarge: 'ADEN, YEMEN - عدن، اليمن',
        arrivalDate: '(حسب إشعار الوصول أو الموعد المتوقع)',
        containerCount: '2X40HC + 3X20ST إجمالي 5 حاويات',
        quantity: '6,544 ROLLS (رولات)',
        weight: '137,640KG إجمالي البضاعة: 137.64 طن',
        weightUnit: 'طن',
        currency: 'USD',
        paymentDetails: 'بن حدير للصرافة - حساب USD',
        chargeLines: [
          ChargeLine(
            description: 'أجور شحن حاويات 40 قدم (40HC)',
            quantity: '2',
            unitPrice: '8621.00',
          ),
          ChargeLine(
            description: 'أجور شحن حاويات 20 قدم (20ST)',
            quantity: '3',
            unitPrice: '5921.00',
          ),
        ],
      ),
      company: const CompanyProfile(
        arabicName: 'سيرام آيلند إنترناشونال لخدمات الشحن',
        arabicCountry: 'اليمن',
        arabicAddress: 'محافظة الحديدة',
        arabicPhone: '731019102',
        arabicFax: 'NA',
        arabicPostBox: 'Sales@ceramshipping.com',
        englishName: 'CERAM ISLAND INTERNATIONAL SHIPPING SERVICES',
        englishCountry: 'Yemen',
        englishAddress: 'Al Hodaydah',
        englishPhone: '+967 731 019 102',
        englishFax: 'NA',
        englishExtraLine: 'Sales@ceramshipping.com',
      ),
    );

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(1000));
    await File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}shipping-system-invoice-test.pdf',
    ).writeAsBytes(bytes);
  });

  test('generates invoice PDF with cleared paymentDetails cleanly', () async {
    final bytes = await PdfService.invoice(
      const ShippingInvoice(
        invoiceNumber: '2026-0030',
        invoiceDate: '25/12/2026',
        customerName: 'Test Customer',
        currency: 'USD',
        paymentDetails: '',
        chargeLines: [
          ChargeLine(
            description: 'Shipping fee',
            quantity: '1',
            unitPrice: '1500.00',
          ),
        ],
      ),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(1000));
  });

  test('generates a landscape receipt PDF', () async {
    final bytes = await PdfService.receipt(
      const ReceiptVoucher(
        receiptNumber: '2026-0014',
        receiptDate: '25/12/2026',
        bankNumber: 'NA',
        customerName: 'AL AZZANY TRADING CENTER',
        amount: '35005.00',
        currency: 'USD',
        bankName: 'بن حدير للصرافة',
        chequeNumber: 'CHK-10',
        referenceNumber: 'NA',
        dueDate: '25/12/2026',
        description: 'سداد فاتورة أجور الشحن رقم 2026-0029 (USD)',
        sourceInvoiceNumber: '2026-0029',
      ),
      company: const CompanyProfile(
        arabicName: 'سيرام آيلند إنترناشونال لخدمات الشحن',
        arabicCountry: 'اليمن',
        arabicAddress: 'محافظة الحديدة',
        arabicPhone: '731019102',
        arabicFax: 'NA',
        englishName: 'CERAM ISLAND INTERNATIONAL SHIPPING SERVICES',
        englishCountry: 'Yemen',
        englishAddress: 'Al Hodaydah',
        englishPhone: '+967 731 019 102',
        englishFax: 'NA',
        email: 'Sales@ceramshipping.com',
        signature1Label: 'المستلم',
        signature2Label: 'المراجع',
        signature3Label: 'مدير الحسابات',
      ),
    );

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(1000));
    await File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}shipping-system-receipt-test.pdf',
    ).writeAsBytes(bytes);
  });

  test('stores and retrieves invoices and receipts in SQLite', () async {
    final database = await LocalDatabase.openInMemory();
    try {
      const invoice = ShippingInvoice(
        invoiceNumber: 'DB-1',
        invoiceDate: '03/11/2026',
        customerName: 'عميل قاعدة البيانات',
      );
      const receipt = ReceiptVoucher(
        receiptNumber: 'DB-2',
        receiptDate: '03/11/2026',
        customerName: 'مستلم تجريبي',
        amount: '55.50',
        sourceInvoiceNumber: 'DB-1',
      );
      const profile = CompanyProfile(
        arabicName: 'شركة قاعدة البيانات',
        englishName: 'Database Shipping Co.',
        email: 'db@example.com',
        website: 'www.example.com',
        paymentDetails: 'بن حدير للصرافة',
        invoiceSignatureLabel: 'المحاسب',
      );

      await database.saveInvoice(invoice);
      await database.saveReceipt(receipt);
      await database.saveCompanyProfile(profile);

      expect((await database.recentInvoices()).single.invoiceNumber, 'DB-1');
      expect((await database.recentReceipts()).single.numericAmount, 55.5);
      expect(
        (await database.recentReceipts()).single.sourceInvoiceNumber,
        'DB-1',
      );
      final savedProfile = await database.getCompanyProfile();
      expect(savedProfile.arabicName, 'شركة قاعدة البيانات');
      expect(savedProfile.email, 'db@example.com');
      expect(savedProfile.invoiceSignatureLabel, 'المحاسب');
    } finally {
      await database.close();
    }
  });
}
