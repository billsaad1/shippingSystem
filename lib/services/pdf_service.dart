import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/document_models.dart';
import 'amount_to_words.dart';
import 'logo_image_helper.dart';

class PdfService {
  static const _navy = PdfColor.fromInt(0xFF0B2545);
  static const _navySoft = PdfColor.fromInt(0xFF1D4E7A);
  static const _tintBg = PdfColor.fromInt(0xFFF3F6FA);
  static const _zebraBg = PdfColor.fromInt(0xFFF8FAFC);
  static const _borderGrey = PdfColor.fromInt(0xFFB8C7D9);
  static const _mutedText = PdfColor.fromInt(0xFF64748B);
  static const _red = PdfColor.fromInt(0xFF9E2A2B);

  static const _defaultLogoAsset = 'assets/images/company_mark.png';
  static const _defaultInvoiceSignatureLabel = 'التوقيع والختم / المحاسب';

  static final _arabicCharPattern = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

  static final _ltrRunPattern = RegExp(
    r'(?:\([A-Za-z0-9$€£¥%+\-.,/:@_ ]+\)|(?:[$€£¥]\s*)?[A-Za-z0-9][A-Za-z0-9@._/:+\-,%$€£¥]*(?:\s+(?:[+&\-/:,$€£¥×xX*]\s*)?[A-Za-z0-9][A-Za-z0-9@._/:+\-,%$€£¥]*)*)',
  );

  static const _naTokens = {
    '',
    'na',
    'n/a',
    'n.a',
    'n.a.',
    'none',
    'null',
    '-',
    '—',
  };

  @visibleForTesting
  static bool isBlankOrNa(String value) =>
      _naTokens.contains(value.trim().toLowerCase());

  @visibleForTesting
  static String displayOrDash(String value) =>
      isBlankOrNa(value) ? '—' : value.trim();

  @visibleForTesting
  static List<({String text, bool isLtr})> splitBidiRuns(String input) {
    if (input.isEmpty) return const [];
    final runs = <({String text, bool isLtr})>[];
    var cursor = 0;
    for (final match in _ltrRunPattern.allMatches(input)) {
      if (match.start > cursor) {
        runs.add((text: input.substring(cursor, match.start), isLtr: false));
      }
      runs.add((text: match.group(0)!, isLtr: true));
      cursor = match.end;
    }
    if (cursor < input.length) {
      runs.add((text: input.substring(cursor), isLtr: false));
    }
    return runs;
  }

  static String _mirrorBrackets(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      switch (rune) {
        case 0x28: // (
          buffer.write(')');
        case 0x29: // )
          buffer.write('(');
        case 0x5B: // [
          buffer.write(']');
        case 0x5D: // ]
          buffer.write('[');
        case 0x7B: // {
          buffer.write('}');
        case 0x7D: // }
          buffer.write('{');
        default:
          buffer.write(String.fromCharCode(rune));
      }
    }
    return buffer.toString();
  }

  static Future<Uint8List> invoice(
    ShippingInvoice data, {
    CompanyProfile? company,
  }) async {
    final profile = company ?? const CompanyProfile.defaults();
    final assets = await _loadAssets(logoPath: profile.logoPath);
    final document = pw.Document();
    final theme = pw.ThemeData.withFont(
      base: assets.regular,
      bold: assets.bold,
      fontFallback: [assets.latinRegular, assets.latinBold],
    );

    final rawPayment = data.paymentDetails ?? profile.paymentDetails;
    final paymentChannel = isBlankOrNa(rawPayment) ? '' : rawPayment.trim();
    final website = isBlankOrNa(profile.website) ? '' : profile.website.trim();
    final signatureLabel = isBlankOrNa(profile.invoiceSignatureLabel)
        ? _defaultInvoiceSignatureLabel
        : profile.invoiceSignatureLabel.trim();

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(18),
        theme: theme,
        build: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _navy, width: 1.0),
          ),
          padding: const pw.EdgeInsets.all(10),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _companyHeader(
                assets,
                profile: profile,
                title: isBlankOrNa(profile.invoiceTitle)
                    ? 'فاتورة أجور شحن'
                    : profile.invoiceTitle.trim(),
                compact: false,
              ),
              pw.SizedBox(height: 8),
              _invoiceTopLine(data, assets),
              pw.SizedBox(height: 6),
              _invoiceDetails(data, assets),
              pw.SizedBox(height: 7),
              _invoiceCharges(data, assets),
              pw.SizedBox(height: 6),
              _invoiceTotals(data, assets),
              pw.SizedBox(height: 6),
              _amountInWordsBox(
                AmountToWordsArabic.convert(data.total, data.currency),
                assets,
              ),
              if (data.chargeLines.length <= 6)
                pw.Spacer()
              else
                pw.SizedBox(height: 10),
              _invoiceFooter(
                data,
                assets,
                paymentChannel: paymentChannel,
                website: website,
                signatureLabel: signatureLabel,
              ),
            ],
          ),
        ),
      ),
    );
    return document.save();
  }

  static Future<Uint8List> receipt(
    ReceiptVoucher data, {
    CompanyProfile? company,
  }) async {
    final profile = company ?? const CompanyProfile.defaults();
    final assets = await _loadAssets(logoPath: profile.logoPath);
    final document = pw.Document();
    final theme = pw.ThemeData.withFont(
      base: assets.regular,
      bold: assets.bold,
      fontFallback: [assets.latinRegular, assets.latinBold],
    );

    final website = isBlankOrNa(profile.website)
        ? ''
        : profile.website.trim();

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5.landscape,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(14),
        theme: theme,
        build: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _navy, width: 1.0),
          ),
          padding: const pw.EdgeInsets.all(8),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _companyHeader(
                assets,
                profile: profile,
                title: isBlankOrNa(profile.receiptTitle)
                    ? 'سند قبض - شيك'
                    : profile.receiptTitle.trim(),
                compact: true,
              ),
              pw.SizedBox(height: 6),
              _receiptTopLine(data, assets),
              pw.SizedBox(height: 6),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: _receiptDetails([
                      ('استلمنا من', data.customerName, false),
                      ('رقم البنك', data.bankNumber, true),
                      ('اسم البنك', data.bankName, false),
                    ], assets),
                  ),
                  pw.Container(
                    width: 0.6,
                    height: 62,
                    margin: const pw.EdgeInsets.symmetric(horizontal: 10),
                    color: _borderGrey,
                  ),
                  pw.Expanded(
                    child: _receiptDetails([
                      ('رقم الشيك', data.chequeNumber, true),
                      ('رقم المرجع', data.referenceNumber, true),
                      ('تاريخ الاستحقاق', data.dueDate, true),
                    ], assets),
                  ),
                ],
              ),
              pw.SizedBox(height: 7),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 7,
                ),
                decoration: pw.BoxDecoration(
                  color: _tintBg,
                  border: pw.Border.all(color: _navy, width: 0.7),
                  borderRadius: pw.BorderRadius.circular(3),
                ),
                child: pw.Row(
                  children: [
                    _text('المبلغ:', assets, size: 9.5, bold: true, color: _navy),
                    pw.SizedBox(width: 6),
                    _textLtr(
                      _formatAmount(data.numericAmount),
                      assets,
                      size: 11.5,
                      bold: true,
                      color: _red,
                    ),
                    pw.SizedBox(width: 5),
                    _text(
                      _currencyLabel(data.currency),
                      assets,
                      size: 9.5,
                      bold: true,
                      color: _red,
                    ),
                    pw.Container(
                      width: 0.6,
                      height: 16,
                      margin: const pw.EdgeInsets.symmetric(horizontal: 10),
                      color: _borderGrey,
                    ),
                    _text('البيان:', assets, size: 9.5, bold: true, color: _navy),
                    pw.SizedBox(width: 6),
                    pw.Expanded(
                      child: _fieldValue(
                        data.description,
                        assets,
                        size: 9.2,
                        align: pw.TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),
              _amountInWordsBox(
                isBlankOrNa(data.amountInWords)
                    ? AmountToWordsArabic.convert(
                        data.numericAmount,
                        data.currency,
                      )
                    : data.amountInWords.trim(),
                assets,
                compact: true,
              ),
              pw.Spacer(),
              if (profile.receiptSignatureLabels
                  .where((label) => !isBlankOrNa(label))
                  .isNotEmpty)
                _signatureRow(profile.receiptSignatureLabels, assets),
              if (website.isNotEmpty) ...[
                pw.SizedBox(height: 5),
                pw.Container(
                  padding: const pw.EdgeInsets.only(top: 3),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      top: pw.BorderSide(color: _borderGrey, width: 0.4),
                    ),
                  ),
                  alignment: pw.Alignment.center,
                  child: _textLtr(
                    website,
                    assets,
                    size: 7.5,
                    color: _navySoft,
                    align: pw.TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return document.save();
  }

  static Future<_PdfAssets> _loadAssets({String? logoPath}) async {
    final regularData = await rootBundle.load(
      'assets/fonts/NotoNaskhArabic-Regular.ttf',
    );
    final boldData = await rootBundle.load(
      'assets/fonts/NotoNaskhArabic-Bold.ttf',
    );
    final latinRegularData = await rootBundle.load(
      'assets/fonts/NotoSans-Regular.ttf',
    );
    final latinBoldData = await rootBundle.load(
      'assets/fonts/NotoSans-Bold.ttf',
    );

    pw.ImageProvider? logo;
    final path = logoPath?.trim() ?? '';
    final extension = path.split('.').last.toLowerCase();
    if (path.isNotEmpty &&
        (extension == 'png' || extension == 'jpg' || extension == 'jpeg')) {
      try {
        final trimmed = await LogoImageHelper.loadTrimmedFile(path);
        if (trimmed != null && trimmed.isNotEmpty) {
          logo = pw.MemoryImage(trimmed);
        }
      } on Object {
        logo = null;
      }
    }
    if (logo == null) {
      try {
        final assetData = await rootBundle.load(_defaultLogoAsset);
        final assetBytes = assetData.buffer.asUint8List(
          assetData.offsetInBytes,
          assetData.lengthInBytes,
        );
        if (assetBytes.isNotEmpty) {
          logo = pw.MemoryImage(assetBytes);
        }
      } on Object {
        logo = null;
      }
    }

    return _PdfAssets(
      regular: pw.Font.ttf(regularData),
      bold: pw.Font.ttf(boldData),
      latinRegular: pw.Font.ttf(latinRegularData),
      latinBold: pw.Font.ttf(latinBoldData),
      logo: logo,
    );
  }

  static pw.Widget _companyHeader(
    _PdfAssets assets, {
    required CompanyProfile profile,
    required String title,
    required bool compact,
  }) {
    final arabicSize = compact ? 8.0 : 9.0;
    final arabicNameSize = compact ? 10.5 : 11.5;
    final englishSize = compact ? 7.6 : 8.4;
    final englishNameSize = compact ? 8.4 : 9.4;

    final postBoxAr = profile.arabicPostBox.trim();
    final emailTrim = profile.email.trim();
    final hasPostBoxAr = !isBlankOrNa(postBoxAr);
    final postBoxArIsEmail = hasPostBoxAr && postBoxAr.contains('@');

    final arabicLines = <pw.Widget?>[
      _optionalArabic(
        profile.arabicName,
        assets,
        size: arabicNameSize,
        bold: true,
        color: _navy,
      ),
      _optionalArabic(
        profile.arabicCountry,
        assets,
        size: arabicSize,
        bold: true,
      ),
      _optionalArabic(
        profile.arabicAddress,
        assets,
        size: arabicSize,
        bold: true,
      ),
      _optionalArabicContactLine(profile, assets, size: arabicSize),
      if (hasPostBoxAr)
        _labeledLtrLineArabic(
          postBoxArIsEmail ? 'البريد الإلكتروني:' : 'صندوق البريد:',
          postBoxAr,
          assets,
          size: arabicSize,
        ),
      if (!isBlankOrNa(emailTrim) &&
          emailTrim.toLowerCase() != postBoxAr.toLowerCase())
        _labeledLtrLineArabic(
          'البريد الإلكتروني:',
          emailTrim,
          assets,
          size: arabicSize,
        ),
      _optionalArabic(profile.arabicExtraLine, assets, size: arabicSize),
    ].whereType<pw.Widget>().toList();

    final postBoxEn = profile.englishPostBox.trim();
    final hasPostBoxEn = !isBlankOrNa(postBoxEn);
    final postBoxEnIsEmail = hasPostBoxEn && postBoxEn.contains('@');
    final extraEn = profile.englishExtraLine.trim();
    final emailAlreadyInEnglish =
        !isBlankOrNa(emailTrim) &&
        (postBoxEn.toLowerCase() == emailTrim.toLowerCase() ||
            extraEn.toLowerCase().contains(emailTrim.toLowerCase()));

    final englishLines = <pw.Widget?>[
      _optionalEnglish(
        profile.englishName,
        assets,
        size: englishNameSize,
        bold: true,
        color: _navy,
      ),
      _optionalEnglish(profile.englishCountry, assets, size: englishSize),
      _optionalEnglish(profile.englishAddress, assets, size: englishSize),
      _optionalEnglishContactLine(profile, assets, size: englishSize),
      if (hasPostBoxEn)
        _optionalEnglish(
          postBoxEnIsEmail ? 'Email: $postBoxEn' : 'P.O. Box: $postBoxEn',
          assets,
          size: englishSize,
        ),
      if (!isBlankOrNa(emailTrim) && !emailAlreadyInEnglish)
        _optionalEnglish('Email: $emailTrim', assets, size: englishSize),
      _optionalEnglish(profile.englishExtraLine, assets, size: englishSize),
    ].whereType<pw.Widget>().toList();

    final logoWidth = compact ? 115.0 : 155.0;
    final logoHeight = compact ? 64.0 : 84.0;

    return pw.Column(
      children: [
        pw.Container(
          padding: pw.EdgeInsets.symmetric(
            horizontal: 10,
            vertical: compact ? 5 : 6,
          ),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _navy, width: 1.0),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: arabicLines,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.SizedBox(
                width: logoWidth,
                height: logoHeight,
                child: assets.logo == null
                    ? pw.SizedBox()
                    : pw.Center(
                        child: pw.Image(
                          assets.logo!,
                          fit: pw.BoxFit.contain,
                        ),
                      ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: englishLines,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: compact ? 5 : 6),
        pw.Container(
          width: compact ? 210 : 250,
          padding: pw.EdgeInsets.symmetric(
            vertical: compact ? 4 : 5,
            horizontal: 18,
          ),
          decoration: pw.BoxDecoration(
            color: _navy,
            borderRadius: pw.BorderRadius.circular(14),
          ),
          child: _text(
            title,
            assets,
            size: compact ? 11 : 12,
            bold: true,
            color: PdfColors.white,
            align: pw.TextAlign.center,
          ),
        ),
      ],
    );
  }

  static pw.Widget? _optionalArabic(
    String value,
    _PdfAssets assets, {
    double size = 9,
    bool bold = false,
    PdfColor? color,
  }) {
    if (isBlankOrNa(value)) return null;
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      padding: const pw.EdgeInsets.symmetric(vertical: 0.4),
      child: _textValue(
        value.trim(),
        assets,
        size: size,
        bold: bold,
        color: color,
        align: pw.TextAlign.right,
      ),
    );
  }

  static pw.Widget _labeledLtrLineArabic(
    String label,
    String value,
    _PdfAssets assets, {
    double size = 9,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 0.4),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.start,
      children: [
        _text(label, assets, size: size, color: PdfColors.black),
        pw.SizedBox(width: 3),
        _textLtr(value, assets, size: size, color: _navySoft),
      ],
    ),
  );

  static pw.Widget? _optionalEnglish(
    String value,
    _PdfAssets assets, {
    double size = 8.4,
    bool bold = false,
    PdfColor? color,
  }) {
    if (isBlankOrNa(value)) return null;
    return pw.Container(
      alignment: pw.Alignment.centerLeft,
      padding: const pw.EdgeInsets.symmetric(vertical: 0.4),
      child: _english(
        value.trim(),
        assets,
        size: size,
        bold: bold,
        color: color,
      ),
    );
  }

  static pw.Widget? _optionalArabicContactLine(
    CompanyProfile profile,
    _PdfAssets assets, {
    double size = 9,
  }) {
    final children = <pw.Widget>[];
    if (!isBlankOrNa(profile.arabicPhone)) {
      children.addAll([
        _text('رقم التلفون:', assets, size: size),
        pw.SizedBox(width: 3),
        _textLtr(profile.arabicPhone.trim(), assets, size: size),
      ]);
    }
    if (!isBlankOrNa(profile.arabicFax)) {
      if (children.isNotEmpty) {
        children.add(pw.SizedBox(width: 8));
      }
      children.addAll([
        _text('رقم الفاكس:', assets, size: size),
        pw.SizedBox(width: 3),
        _textLtr(profile.arabicFax.trim(), assets, size: size),
      ]);
    }
    return children.isEmpty
        ? null
        : pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 0.4),
            child: pw.Row(children: children),
          );
  }

  static pw.Widget? _optionalEnglishContactLine(
    CompanyProfile profile,
    _PdfAssets assets, {
    double size = 8.4,
  }) {
    final parts = <String>[];
    if (!isBlankOrNa(profile.englishPhone)) {
      parts.add('Tel: ${profile.englishPhone.trim()}');
    }
    if (!isBlankOrNa(profile.englishFax)) {
      parts.add('Fax: ${profile.englishFax.trim()}');
    }
    return parts.isEmpty
        ? null
        : pw.Container(
            alignment: pw.Alignment.centerLeft,
            padding: const pw.EdgeInsets.symmetric(vertical: 0.4),
            child: _english(parts.join('   '), assets, size: size),
          );
  }

  static pw.Widget _invoiceTopLine(ShippingInvoice data, _PdfAssets assets) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _tintBg,
        border: pw.Border.all(color: _navy, width: 0.8),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 10),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: _metaCell(
              'رقم الفاتورة',
              displayOrDash(data.invoiceNumber),
              assets,
              valueColor: _navy,
              alignment: pw.MainAxisAlignment.start,
            ),
          ),
          _verticalDivider(height: 14),
          pw.Expanded(
            child: _metaCell(
              'تاريخ الفاتورة',
              displayOrDash(data.invoiceDate),
              assets,
              valueColor: _navy,
              alignment: pw.MainAxisAlignment.center,
            ),
          ),
          _verticalDivider(height: 14),
          pw.Expanded(
            child: _metaCell(
              'العملة',
              _currencyCode(data.currency),
              assets,
              valueColor: _red,
              alignment: pw.MainAxisAlignment.end,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _receiptTopLine(ReceiptVoucher data, _PdfAssets assets) {
    final hasInvoice = !isBlankOrNa(data.sourceInvoiceNumber);
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _tintBg,
        border: pw.Border.all(color: _navy, width: 0.8),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: _metaCell(
              'رقم السند',
              displayOrDash(data.receiptNumber),
              assets,
              valueColor: _navy,
              size: 8.5,
              alignment: pw.MainAxisAlignment.start,
            ),
          ),
          _verticalDivider(height: 13),
          pw.Expanded(
            child: _metaCell(
              'تاريخ السند',
              displayOrDash(data.receiptDate),
              assets,
              valueColor: _navy,
              size: 8.5,
              alignment: pw.MainAxisAlignment.center,
            ),
          ),
          if (hasInvoice) ...[
            _verticalDivider(height: 13),
            pw.Expanded(
              child: _metaCell(
                'رقم الفاتورة',
                data.sourceInvoiceNumber.trim(),
                assets,
                valueColor: _navySoft,
                size: 8.5,
                alignment: pw.MainAxisAlignment.center,
              ),
            ),
          ],
          _verticalDivider(height: 13),
          pw.Expanded(
            child: _metaCell(
              'العملة',
              _currencyCode(data.currency),
              assets,
              valueColor: _red,
              size: 8.5,
              alignment: pw.MainAxisAlignment.end,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _verticalDivider({double height = 14}) => pw.Container(
    width: 0.6,
    height: height,
    margin: const pw.EdgeInsets.symmetric(horizontal: 6),
    color: _borderGrey,
  );

  static pw.Widget _metaCell(
    String label,
    String value,
    _PdfAssets assets, {
    required PdfColor valueColor,
    required pw.MainAxisAlignment alignment,
    double size = 9.2,
  }) => pw.Row(
    mainAxisAlignment: alignment,
    children: [
      _text('$label:', assets, size: size, bold: true, color: _navy),
      pw.SizedBox(width: 4),
      _textLtr(value, assets, size: size, bold: true, color: valueColor),
    ],
  );

  static String _formatWeight(ShippingInvoice data) {
    if (isBlankOrNa(data.weight)) return '';
    final w = data.weight.trim();
    final unit = data.weightUnit.trim();
    if (isBlankOrNa(unit) || w.contains(unit)) return w;
    return '$w $unit';
  }

  static pw.Widget _invoiceDetails(ShippingInvoice data, _PdfAssets assets) {
    final right = <(String, String, bool)>[
      ('رقم أمر التسليم', data.releaseMethod, false),
      ('رقم الرحلة', data.voyageNumber, true),
      ('ميناء الشحن', data.portOfLoading, false),
      ('ميناء التفريغ', data.portOfDischarge, false),
      ('تاريخ الوصول', data.arrivalDate, false),
      ('الكمية', data.quantity, false),
      ('رقم العميل', data.customerNumber, true),
    ];
    final left = <(String, String, bool)>[
      ('رقم البوليصة', data.billOfLadingNumber, true),
      ('اسم وسيلة النقل', data.transportName, false),
      ('عدد الحاويات', data.containerCount, false),
      ('الوزن', _formatWeight(data), false),
      ('اسم العميل', data.customerName, false),
    ];
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _borderGrey, width: 0.6),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: _detailsColumn(right, assets)),
          pw.Container(
            width: 0.6,
            height: 118,
            margin: const pw.EdgeInsets.symmetric(horizontal: 12),
            color: _borderGrey,
          ),
          pw.Expanded(child: _detailsColumn(left, assets)),
        ],
      ),
    );
  }

  static pw.Widget _detailsColumn(
    List<(String, String, bool)> values,
    _PdfAssets assets,
  ) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: values
        .map(
          (item) => pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 2.2),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _borderGrey, width: 0.3),
              ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.SizedBox(
                  width: 92,
                  child: _text(
                    item.$1,
                    assets,
                    size: 8.6,
                    bold: true,
                    color: _navy,
                    align: pw.TextAlign.right,
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.Expanded(
                  child: _fieldValue(
                    item.$2,
                    assets,
                    size: 8.6,
                    forceLtr: item.$3,
                    align: pw.TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        )
        .toList(),
  );

  static pw.Widget _fieldValue(
    String rawValue,
    _PdfAssets assets, {
    double size = 8.6,
    bool forceLtr = false,
    bool bold = false,
    PdfColor? color,
    pw.TextAlign align = pw.TextAlign.right,
  }) {
    if (isBlankOrNa(rawValue)) {
      return _textLtr(
        '—',
        assets,
        size: size,
        bold: bold,
        color: _mutedText,
        align: align,
      );
    }
    final clean = rawValue.trim();
    if (forceLtr || !_arabicCharPattern.hasMatch(clean)) {
      return _textLtr(
        clean,
        assets,
        size: size,
        bold: bold,
        color: color,
        align: align,
      );
    }
    return _textValue(
      clean,
      assets,
      size: size,
      bold: bold,
      color: color,
      align: align,
    );
  }

  static pw.Widget _invoiceCharges(ShippingInvoice data, _PdfAssets assets) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _navy),
        children: [
          _tableHeaderCell('الإجمالي', assets),
          _tableHeaderCell('سعر الوحدة', assets),
          _tableHeaderCell('الكمية', assets),
          _tableHeaderCell('البيان / الوصف', assets),
          _tableHeaderCell('م', assets),
        ],
      ),
    ];
    final lines = data.chargeLines.isEmpty
        ? const [ChargeLine()]
        : data.chargeLines;
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final bg = index.isOdd ? _zebraBg : PdfColors.white;
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: bg),
          children: [
            _tableDataCell(
              _formatAmount(line.numericAmount),
              assets,
              forceLtr: true,
              bold: true,
            ),
            _tableDataCell(
              _formatAmount(line.numericUnitPrice),
              assets,
              forceLtr: true,
            ),
            _tableDataCell(
              _formatQuantity(line.numericQuantity),
              assets,
              forceLtr: true,
            ),
            _tableDataCell(
              displayOrDash(line.description),
              assets,
              align: pw.TextAlign.right,
            ),
            _tableDataCell('${index + 1}', assets, forceLtr: true),
          ],
        ),
      );
    }
    return pw.Table(
      border: pw.TableBorder(
        top: const pw.BorderSide(color: _navy, width: 0.7),
        bottom: const pw.BorderSide(color: _navy, width: 0.7),
        left: const pw.BorderSide(color: _navy, width: 0.7),
        right: const pw.BorderSide(color: _navy, width: 0.7),
        horizontalInside: const pw.BorderSide(color: _borderGrey, width: 0.5),
        verticalInside: const pw.BorderSide(color: _borderGrey, width: 0.5),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.35),
        1: pw.FlexColumnWidth(1.30),
        2: pw.FlexColumnWidth(0.90),
        3: pw.FlexColumnWidth(3.85),
        4: pw.FlexColumnWidth(0.60),
      },
      children: rows,
    );
  }

  static pw.Widget _tableHeaderCell(String label, _PdfAssets assets) =>
      pw.Container(
        constraints: const pw.BoxConstraints(minHeight: 22),
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: _text(
          label,
          assets,
          size: 9,
          bold: true,
          color: PdfColors.white,
          align: pw.TextAlign.center,
        ),
      );

  static pw.Widget _tableDataCell(
    String value,
    _PdfAssets assets, {
    bool forceLtr = false,
    bool bold = false,
    pw.TextAlign align = pw.TextAlign.center,
  }) => pw.Container(
    constraints: const pw.BoxConstraints(minHeight: 20),
    alignment: pw.Alignment.center,
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5),
    child: forceLtr
        ? _textLtr(value, assets, size: 8.8, bold: bold, align: align)
        : _textValue(value, assets, size: 8.8, bold: bold, align: align),
  );

  static pw.Widget _invoiceTotals(ShippingInvoice data, _PdfAssets assets) =>
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          border: pw.Border.all(color: _navy, width: 0.8),
          borderRadius: pw.BorderRadius.circular(3),
        ),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: _summary('الإجمالي', data.subtotal, assets),
            ),
            _verticalDivider(height: 24),
            pw.Expanded(
              child: _summary('الخصم', data.discountValue, assets),
            ),
            _verticalDivider(height: 24),
            pw.Expanded(
              child: _summary('الصافي', data.total, assets, red: true),
            ),
            _verticalDivider(height: 24),
            pw.Expanded(
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  _text(
                    _currencyLabel(data.currency),
                    assets,
                    size: 9.5,
                    bold: true,
                    color: _navy,
                    align: pw.TextAlign.center,
                  ),
                  _textLtr(
                    _currencyCode(data.currency),
                    assets,
                    size: 8,
                    color: _mutedText,
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  static pw.Widget _summary(
    String label,
    double value,
    _PdfAssets assets, {
    bool red = false,
  }) => pw.Column(
    children: [
      _text(
        label,
        assets,
        size: 8.5,
        bold: true,
        color: _navy,
        align: pw.TextAlign.center,
      ),
      pw.SizedBox(height: 1.5),
      _textLtr(
        _formatAmount(value),
        assets,
        size: 9.8,
        bold: true,
        color: red ? _red : PdfColors.black,
        align: pw.TextAlign.center,
      ),
    ],
  );

  static pw.Widget _amountInWordsBox(
    String words,
    _PdfAssets assets, {
    bool compact = false,
  }) => pw.Container(
    alignment: pw.Alignment.centerRight,
    padding: pw.EdgeInsets.symmetric(
      horizontal: 9,
      vertical: compact ? 4.5 : 5.5,
    ),
    decoration: pw.BoxDecoration(
      color: _tintBg,
      border: pw.Border.all(color: _navy, width: 0.6),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: _text(
      words,
      assets,
      size: compact ? 8.8 : 9.2,
      color: _red,
      bold: true,
      align: pw.TextAlign.right,
    ),
  );

  static pw.Widget _invoiceFooter(
    ShippingInvoice data,
    _PdfAssets assets, {
    required String paymentChannel,
    required String website,
    required String signatureLabel,
  }) {
    final currencyCode = _currencyCode(data.currency);
    final currencyLabel = _currencyLabel(data.currency);
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          flex: 3,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: pw.BoxDecoration(
              color: _tintBg,
              border: pw.Border.all(color: _navy, width: 0.7),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  children: [
                    if (paymentChannel.isNotEmpty) ...[
                      _text(
                        'بيانات السداد:',
                        assets,
                        size: 8.6,
                        bold: true,
                        color: _navy,
                      ),
                      pw.SizedBox(width: 4),
                      pw.Flexible(
                        child: _textValue(
                          paymentChannel,
                          assets,
                          size: 8.6,
                          bold: true,
                          color: PdfColors.black,
                        ),
                      ),
                      pw.SizedBox(width: 6),
                      _textLtr('|', assets, size: 8.6, color: _borderGrey),
                      pw.SizedBox(width: 6),
                    ],
                    _text(
                      'العملة:',
                      assets,
                      size: 8.6,
                      bold: true,
                      color: _navy,
                    ),
                    pw.SizedBox(width: 4),
                    _text(currencyLabel, assets, size: 8.6),
                    pw.SizedBox(width: 3),
                    _textLtr(
                      '($currencyCode)',
                      assets,
                      size: 8.4,
                      bold: true,
                      color: _navySoft,
                    ),
                  ],
                ),
                if (website.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Row(
                    children: [
                      _text(
                        'الموقع الإلكتروني:',
                        assets,
                        size: 8.4,
                        bold: true,
                        color: _navy,
                      ),
                      pw.SizedBox(width: 4),
                      _textLtr(
                        website,
                        assets,
                        size: 8.4,
                        bold: true,
                        color: _navySoft,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 20),
        pw.Expanded(
          flex: 2,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.SizedBox(height: 28),
              pw.Container(width: 170, height: 0.8, color: _navy),
              pw.SizedBox(height: 4),
              _text(
                signatureLabel,
                assets,
                size: 9,
                bold: true,
                color: _navy,
                align: pw.TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _receiptDetails(
    List<(String, String, bool)> values,
    _PdfAssets assets,
  ) => pw.Column(
    children: values.map((item) {
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _borderGrey, width: 0.4),
          ),
        ),
        child: pw.Row(
          children: [
            pw.SizedBox(
              width: 82,
              child: _text(
                item.$1,
                assets,
                size: 8.6,
                bold: true,
                color: _navy,
              ),
            ),
            pw.SizedBox(width: 4),
            pw.Expanded(
              child: _fieldValue(
                item.$2,
                assets,
                size: 8.6,
                forceLtr: item.$3,
                align: pw.TextAlign.right,
              ),
            ),
          ],
        ),
      );
    }).toList(),
  );

  static pw.Widget _signatureRow(List<String> labels, _PdfAssets assets) {
    final nonEmptyLabels = labels
        .where((label) => !isBlankOrNa(label))
        .map((label) => label.trim())
        .toList();
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
      children: nonEmptyLabels
          .map((label) => _signature(label, assets))
          .toList(),
    );
  }

  static pw.Widget _signature(String title, _PdfAssets assets) => pw.SizedBox(
    width: 110,
    child: pw.Column(
      children: [
        pw.SizedBox(height: 18),
        pw.Container(width: 105, height: 0.8, color: _navy),
        pw.SizedBox(height: 3),
        _text(
          title,
          assets,
          size: 8.5,
          bold: true,
          color: _navy,
          align: pw.TextAlign.center,
        ),
      ],
    ),
  );

  static pw.Widget _text(
    String value,
    _PdfAssets assets, {
    double size = 9,
    bool bold = false,
    PdfColor? color,
    pw.TextAlign align = pw.TextAlign.right,
  }) => pw.Text(
    _mirrorBrackets(value),
    textDirection: pw.TextDirection.rtl,
    textAlign: align,
    style: pw.TextStyle(
      font: bold ? assets.bold : assets.regular,
      fontFallback: [assets.latinRegular, assets.latinBold],
      fontSize: size,
      color: color ?? PdfColors.black,
    ),
  );

  static pw.Widget _textValue(
    String value,
    _PdfAssets assets, {
    double size = 9,
    bool bold = false,
    PdfColor? color,
    pw.TextAlign align = pw.TextAlign.right,
  }) {
    final clean = value.trim();
    if (clean.isEmpty) {
      return _textLtr('—', assets, size: size, color: _mutedText, align: align);
    }
    if (!_arabicCharPattern.hasMatch(clean)) {
      return _textLtr(
        clean,
        assets,
        size: size,
        bold: bold,
        color: color,
        align: align,
      );
    }
    final runs = splitBidiRuns(clean);
    if (runs.length == 1 && !runs.single.isLtr) {
      return _text(
        clean,
        assets,
        size: size,
        bold: bold,
        color: color,
        align: align,
      );
    }

    final textColor = color ?? PdfColors.black;
    final arabicFont = bold ? assets.bold : assets.regular;
    final latinFont = bold ? assets.latinBold : assets.latinRegular;

    final children = <pw.InlineSpan>[];
    var needSpaceBeforeNext = false;
    for (final run in runs) {
      final hasLeadingSpace =
          run.text.isNotEmpty && run.text.trimLeft().length != run.text.length;
      final hasTrailingSpace =
          run.text.isNotEmpty && run.text.trimRight().length != run.text.length;
      final trimmed = run.text.trim();
      if (trimmed.isEmpty) {
        if (children.isNotEmpty) {
          needSpaceBeforeNext = true;
        }
        continue;
      }
      if (children.isNotEmpty && (needSpaceBeforeNext || hasLeadingSpace)) {
        children.add(pw.WidgetSpan(child: pw.SizedBox(width: size * 0.34)));
      }
      if (run.isLtr) {
        children.add(
          pw.TextSpan(
            text: trimmed,
            style: pw.TextStyle(
              font: latinFont,
              fontFallback: [arabicFont],
              fontSize: size,
              color: textColor,
            ),
          ),
        );
      } else {
        children.add(
          pw.TextSpan(
            text: _mirrorBrackets(trimmed),
            style: pw.TextStyle(
              font: arabicFont,
              fontFallback: [latinFont],
              fontSize: size,
              color: textColor,
            ),
          ),
        );
      }
      needSpaceBeforeNext = hasTrailingSpace;
    }

    return pw.RichText(
      textDirection: pw.TextDirection.rtl,
      textAlign: align,
      text: pw.TextSpan(children: children),
    );
  }

  static pw.Widget _textLtr(
    String value,
    _PdfAssets assets, {
    double size = 9,
    bool bold = false,
    PdfColor? color,
    pw.TextAlign align = pw.TextAlign.right,
  }) => pw.Text(
    value,
    textDirection: pw.TextDirection.ltr,
    textAlign: align,
    style: pw.TextStyle(
      font: bold ? assets.latinBold : assets.latinRegular,
      fontFallback: [assets.regular, assets.bold],
      fontSize: size,
      color: color ?? PdfColors.black,
    ),
  );

  static pw.Widget _english(
    String value,
    _PdfAssets assets, {
    double size = 8.4,
    bool bold = false,
    PdfColor? color,
  }) => pw.Text(
    value,
    textDirection: pw.TextDirection.ltr,
    textAlign: pw.TextAlign.left,
    style: pw.TextStyle(
      font: bold ? assets.latinBold : assets.latinRegular,
      fontFallback: [assets.regular, assets.bold],
      fontSize: size,
      color: color ?? PdfColors.black,
    ),
  );

  static String _formatAmount(double value) {
    final fixed = value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final negative = parts[0].startsWith('-');
    final digits = negative ? parts[0].substring(1) : parts[0];
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '${negative ? '-' : ''}$grouped.${parts[1]}';
  }

  static String _formatQuantity(double value) {
    if (value == value.roundToDouble()) {
      final intValue = value.round();
      final negative = intValue < 0;
      final digits = intValue.abs().toString();
      final grouped = digits.replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
      return '${negative ? '-' : ''}$grouped';
    }
    final fixed = value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
    final parts = fixed.split('.');
    final negative = parts[0].startsWith('-');
    final digits = negative ? parts[0].substring(1) : parts[0];
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length == 1
        ? '${negative ? '-' : ''}$grouped'
        : '${negative ? '-' : ''}$grouped.${parts[1]}';
  }

  static String _currencyCode(String currency) =>
      currency.toUpperCase() == 'USD' ? 'USD' : 'YER';

  static String _currencyLabel(String currency) =>
      currency.toUpperCase() == 'USD' ? 'دولار أمريكي' : 'ريال يمني';
}

class _PdfAssets {
  const _PdfAssets({
    required this.regular,
    required this.bold,
    required this.latinRegular,
    required this.latinBold,
    required this.logo,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font latinRegular;
  final pw.Font latinBold;
  final pw.ImageProvider? logo;
}
