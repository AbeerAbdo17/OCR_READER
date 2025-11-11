import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'READER',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: const OCRPage(),
    );
  }
}

class OCRPage extends StatefulWidget {
  const OCRPage({super.key});

  @override
  State<OCRPage> createState() => _OCRPageState();
}

class _OCRPageState extends State<OCRPage> {
  File? _image;
  File? _processedImage;
  String _extractedText = '';
  Map<String, dynamic> _receiptData = {};
  bool _loading = false;

  final ImagePicker _picker = ImagePicker();

  // اختيار الصورة
  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() {
        _image = File(picked.path);
        _loading = true;
      });
      await _processImage(_image!);
    }
  }

  // معالجة الصورة وقراءة النص
  Future<void> _processImage(File imageFile) async {
    try {
      final text = await _performOCRBest(imageFile.path);
  
setState(() {
  _extractedText = text; // بدون _cleanText
  _receiptData = _analyzeReceiptText(_extractedText);
  _loading = false;
});
;
    } catch (e) {
      setState(() {
        _extractedText = '❌ خطأ في قراءة الصورة: $e';
        _loading = false;
      });
    }
  }

// تحسين الصورة قبل القراءة
Future<File> _preprocessImage(File imageFile) async {
  final bytes = await imageFile.readAsBytes();
  img.Image? image = img.decodeImage(bytes);
  if (image == null) return imageFile;

  // تحويل للرمادي وزيادة التباين بشكل أقوى
  image = img.grayscale(image);
  image = img.contrast(image, contrast: 250); // أقصى تباين
  image = img.adjustColor(image, brightness: 0.15);
  image = img.gaussianBlur(image, radius: 1);

  // إزالة الحواف ورفع الحجم لتحسين الدقة
  image = img.trim(image);
  image = img.copyResize(image, width: image.width * 3);

  final tempDir = await getTemporaryDirectory();
  final processed = File('${tempDir.path}/processed.png')
    ..writeAsBytesSync(img.encodePng(image));

  setState(() => _processedImage = processed);
  return processed;
}

// OCR بأعلى دقة
// OCR بأعلى دقة ويحافظ على Layout النص
Future<String> _performOCRBest(String imagePath) async {
  File imageFile = File(imagePath);
  final processed = await _preprocessImage(imageFile);

  final results = await Future.wait([
    FlutterTesseractOcr.extractText(
      processed.path,
      language: 'ara+eng',
      args: {"psm": "6", "oem": "3"}, // PSM 6 يحافظ على فقرات النص
    ),
  ]);

  // رجع النص كما هو بدون trim أو تنظيف
  return results.first;
}


  // تنظيف النص
  String _cleanText(String text) {
    text = text.replaceAll(RegExp(r'[_\-•=]+'), ' ');
    text = text.replaceAll(RegExp(r'\s{2,}'), ' ');
    text = text.replaceAll(RegExp(r'[^\u0600-\u06FFa-zA-Z0-9:/\.\s]'), '');
    return text.trim();
  }

String? _correctDigits(String? input) {
  if (input == null) return null;
  return input
      .replaceAll('O', '0')
      .replaceAll('o', '0')
      .replaceAll('I', '1')
      .replaceAll('l', '1')
      .replaceAll('B', '8')
      .replaceAll('S', '5')
      .replaceAll('s', '5');
}
  // 🔍 تحليل النص لتحديد النوع واستخراج البيانات
  Map<String, dynamic> _analyzeReceiptText(String text) {
    final lower = text.toLowerCase();

    // 🟨 بنكك
  if (lower.contains('بنكك') || lower.contains('bankak')) {
    // أولاً ناخد القيم بدون تعديل
    String? transaction_id = _extractValue(text, RegExp(r'(trx\.?\s?id|رقم العملية|Trx. 1D)[:\s]*([A-Z0-9]+)', caseSensitive: false));
    String? amount = _extractValue(text, RegExp(r'(المبلغ|amount)[:\s]*([^\n]+)', caseSensitive: false));
    String? from_account = _extractValue(text, RegExp(r'(من |from)[:\s]*([^\n]+)', caseSensitive: false));
    String? to_account = _extractValue(text, RegExp(r'(إلى |to)[:\s]*([^\n]+)', caseSensitive: false));

    // 👇 تصحيح الأرقام فقط للبنك
    transaction_id = _correctDigits(transaction_id);
    amount = _correctDigits(amount);
    from_account = _correctDigits(from_account);
    to_account = _correctDigits(to_account);

    return {
      'type': 'بنكك',
      'transaction_id': transaction_id,
      'amount': amount,
      'date': _extractValue(text, RegExp(r'(التاريخ|date[:\s]*)([^\n]+)', caseSensitive: false)),
      'from_account': from_account,
      'to_account': to_account,
      'account_name': _extractValue(text, RegExp(r'(إسم المرسل|to account)[:\s]*([^\n]+)', caseSensitive: false)),
    };
  }

    // 🟦 فوري
    if (lower.contains('فوري') || lower.contains('fawry')  || lower.contains('فورب') || lower.contains('قورف')|| lower.contains('9و')|| lower.contains('99')) {
      return {
        'type': 'فوري',
        'reference': _extractValue(text, RegExp(r'(Reference No|الرقم المرجعي|ref|الرقم للرجعي)[:\s]*([A-Z0-9]+)', caseSensitive: false)),
        'amount': _extractValue(text, RegExp(r'(المبلغ|amount|للبلغ|المبلع|المبلخ)[:\s]*([^\n]+)', caseSensitive: false)),
        'date': _extractValue(text, RegExp(r'(\d{1,2}/\d{1,2}/\d{2,4})')),
        'from_account': _extractValue(text, RegExp(r'(من الحساب|from)[:\s]*([^\n]+)', caseSensitive: false)),
        'to_account': _extractValue(text, RegExp(r'(الي الحساب|الى البطاقة رقم|to)[:\s]*([^\n]+)', caseSensitive: false)),
        'account_name': _extractValue(text, RegExp(r'(المستفيد|to account|اسم المستفيد|للستفيد)[:\s]*([^\n]+)', caseSensitive: false)),
      };
    }

    // 🟩 أوكاش
    if (lower.contains('أوكاش') || lower.contains('ocash')  || lower.contains('لكل الناالس')|| lower.contains('لكل الناس')) {
      return {
        'type': 'أوكاش',
        'transaction_id': _extractValue(text, RegExp(r'(transaction id|رقم العملية)[:\s]*([A-Z0-9]+)', caseSensitive: false)),
        'amount': _extractValue(text, RegExp(r'(المبلغ|amount)[:\s]*([^\n]+)', caseSensitive: false)),
        'date': _extractValue(text, RegExp(r'(\d{1,2}/\d{1,2}/\d{2,4})')),
        'sender': _extractValue(text, RegExp(r'(من حساب|from account)[:\s]*([^\n]+)', caseSensitive: false)),
        'receiver': _extractValue(text, RegExp(r'(الى حساب|to account)[:\s]*([^\n]+)', caseSensitive: false)),
      };
    }

    return {'type': 'غير معروف'};
  }

  // استخراج قيمة من النص
  String? _extractValue(String text, RegExp reg) {
    final match = reg.firstMatch(text);
    if (match != null) return match.group(match.groupCount)?.trim();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality( // 👈 من اليمين لليسار
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('READER'),
          centerTitle: true,
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              if (_image != null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Expanded(child: Image.file(_image!, height: 180, fit: BoxFit.cover)),
                    if (_processedImage != null)
                      Expanded(child: Image.file(_processedImage!, height: 180, fit: BoxFit.cover)),
                  ],
                ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loading ? null : _pickImage,
                icon: const Icon(Icons.image_search),
                label: const Text('اختر صورة'),
              ),
              const SizedBox(height: 20),
              if (_loading)
                const CircularProgressIndicator()
              else if (_receiptData.isNotEmpty)
                Expanded(
                  child: ListView(
                    children: [
                      Text(
                        'النوع: ${_receiptData['type'] ?? 'غير معروف'}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const Divider(),
                      ..._receiptData.entries.map((e) {
                        if (e.key == 'type') return const SizedBox();
                        return Text('${e.key}: ${e.value ?? '-'}');
                      }),
                      const SizedBox(height: 10),
                      const Text('النص الكامل:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(_extractedText, style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                )
              else if (_extractedText.isNotEmpty)
                Expanded(child: Text(_extractedText)),
            ],
          ),
        ),
      ),
    );
  }
}



// import 'package:flutter/material.dart';
// import 'package:image_picker/image_picker.dart';
// import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
// import 'package:path_provider/path_provider.dart';
// import 'package:flutter/services.dart' show rootBundle;
// import 'dart:convert';
// import 'dart:io';
// import 'package:image/image.dart' as img;

// void main() {
//   runApp(const MyApp());
// }

// class MyApp extends StatelessWidget {
//   const MyApp({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       debugShowCheckedModeBanner: false,
//       title: 'OCR إشعارات بنكك',
//       theme: ThemeData(primarySwatch: Colors.indigo),
//       home: const OCRPage(),
//     );
//   }
// }

// class OCRPage extends StatefulWidget {
//   const OCRPage({super.key});

//   @override
//   State<OCRPage> createState() => _OCRPageState();
// }

// class _OCRPageState extends State<OCRPage> {
//   File? _image;
//   String _extractedText = '';
//   Map<String, dynamic> _receiptData = {};
//   bool _loading = false;

//   final ImagePicker _picker = ImagePicker();

//   // اختيار صورة
//   Future<void> _pickImage() async {
//     final picked = await _picker.pickImage(source: ImageSource.gallery);
//     if (picked != null) {
//       setState(() {
//         _image = File(picked.path);
//         _loading = true;
//       });
//       await _processImage(_image!);
//     }
//   }

//   // معالجة الصورة وقراءة النص
//   Future<void> _processImage(File imageFile) async {
//     try {
//       final text = await _performOCRBest(imageFile.path);
//       setState(() {
//         _extractedText = text;
//         _receiptData = _analyzeReceiptText(text);
//         _loading = false;
//       });
//     } catch (e) {
//       setState(() {
//         _extractedText = 'خطأ في قراءة الصورة: $e';
//         _loading = false;
//       });
//     }
//   }

//   // تحسين الصورة قبل القراءة
//   Future<File> _preprocessImage(File imageFile) async {
//     final bytes = await imageFile.readAsBytes();
//     img.Image? image = img.decodeImage(bytes);
//     if (image == null) return imageFile;

//     image = img.grayscale(image);
//     image = img.contrast(image, contrast: 150); // زيادة التباين
//     image = img.adjustColor(image, brightness: 0.1);
//     image = img.copyResize(image, width: image.width * 2); // تكبير الصورة لتحسين الدقة

//     final tempDir = await getTemporaryDirectory();
//     final processed = File('${tempDir.path}/processed.png')
//       ..writeAsBytesSync(img.encodePng(image));

//     return processed;
//   }

//   // OCR بأعلى دقّة ممكنة
//   Future<String> _performOCRBest(String imagePath) async {
//     File imageFile = File(imagePath);
//     final processed = await _preprocessImage(imageFile);

//     final results = await Future.wait([
//       FlutterTesseractOcr.extractText(imageFile.path, language: 'ara+eng'),
//       FlutterTesseractOcr.extractText(processed.path, language: 'ara+eng'),
//     ]);

//     results.sort((a, b) => b.length.compareTo(a.length));
//     return results.first.trim();
//   }

//   // تحليل النص لتحديد نوع الإشعار واستخراج القيم الخاصة بـ بنكك
//   Map<String, dynamic> _analyzeReceiptText(String text) {
//     final lower = text.toLowerCase();

//    // 🟨 بنكك
//     if (lower.contains('بنكك') || lower.contains('bankak')) {
//       return {
//         'type': 'بنكك',
//         'transaction_id': _extractValue(text, RegExp(r'(Trx. ID|Trx. ID|رقم العملية)[:\s]*([A-Z0-9]+)', caseSensitive: false)),
//         'amount': _extractValue(text, RegExp(r'(المبلغ|Amount)[:\s]*([^\n]+)', caseSensitive: false)),
//         'date':_extractValue(text, RegExp(r'(التاريخ والوقت|Date & Time)[:\s]*([^\n]+)', caseSensitive: false)),
//         'from_account': _extractValue(text, RegExp(r'(من|From)[:\s]*([^\n]+)', caseSensitive: false)),
//         'to_account': _extractValue(text, RegExp(r'(إلى|To)[:\s]*([^\n]+)', caseSensitive: false)),
//         'account_name': _extractValue(text, RegExp(r'(إسم المرسل اليه|To Account)[:\s]*([^\n]+)', caseSensitive: false)),
//       };
//     }

//     // 🟦 فوري
//     if (lower.contains('فوري') || lower.contains('fawry') || lower.contains('وري')) {
//       return {
//         'type': 'فوري',
//         'reference': _extractValue(text, RegExp(r'(reference|الرقم المرجعي|ref)[:\s]*([A-Z0-9]+)', caseSensitive: false)),
//         'amount': _extractValue(text, RegExp(r'(المبلغ|للبلغ|Amount)[:\s]*([^\n]+)', caseSensitive: false)),
//         'date': _extractValue(text, RegExp(r'(\d{1,2}/\d{1,2}/\d{2,4})')),
//         'from_account': _extractValue(text, RegExp(r'(من الحساب|From)[:\s]*([^\n]+)', caseSensitive: false)),
//         'to_account': _extractValue(text, RegExp(r'(الي الحساب|To)[:\s]*([^\n]+)', caseSensitive: false)),
//         'account_name': _extractValue(text, RegExp(r'(المستقيد|To Account)[:\s]*([^\n]+)', caseSensitive: false)),
//       };
//     }

//     // 🟩 أوكاش
//     if (lower.contains('أوكاش') || lower.contains('ocash') || lower.contains('لكل الناس')) {
//       return {
//         'type': 'أوكاش',
//         'transaction ID': _extractValue(text, RegExp(r'(Transaction ID|Transaction ID|رقم العملية)[:\s]*([A-Z0-9]+)', caseSensitive: false)),
//         'amount': _extractValue(text, RegExp(r'(المبلغ|Amount)[:\s]*([^\n]+)', caseSensitive: false)),
//         'date': _extractValue(text, RegExp(r'(\d{1,2}/\d{1,2}/\d{2,4})')),
//         'sender': _extractValue(text, RegExp(r'(من حساب|From Account)[:\s]*([^\n]+)', caseSensitive: false)),
//         'receiver': _extractValue(text, RegExp(r'(الي حساب|To Account)[:\s]*([^\n]+)', caseSensitive: false)),
//       };
//     }

//     return {'type': 'غير معروف'};
//   }

//   // استخراج قيمة بناءً على النمط
//    String? _extractValue(String text, RegExp reg) {
//     final match = reg.firstMatch(text);
//     if (match != null) {
//       return match.group(match.groupCount);
//     }
//     return null;
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('READER'),
//         centerTitle: true,
//       ),
//       body: Padding(
//         padding: const EdgeInsets.all(16),
//         child: Column(
//           children: [
//             if (_image != null)
//               Image.file(_image!, height: 200, fit: BoxFit.cover),
//             const SizedBox(height: 20),
//             ElevatedButton.icon(
//               onPressed: _loading ? null : _pickImage,
//               icon: const Icon(Icons.image_search),
//               label: const Text('اختر صورة'),
//             ),
//             const SizedBox(height: 20),
//             if (_loading)
//               const CircularProgressIndicator()
//             else if (_receiptData.isNotEmpty)
//               Expanded(
//                 child: ListView(
//                   children: [
//                     Text(
//                       ' النوع: ${_receiptData['type'] ?? 'غير معروف'}',
//                       style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
//                     ),
//                     const Divider(),
//                     ..._receiptData.entries.map((e) {
//                       if (e.key == 'type') return const SizedBox();
//                       return Text('${e.key}: ${e.value ?? '-'}');
//                     }),
//                     const SizedBox(height: 10),
//                     const Text(' النص الكامل:', style: TextStyle(fontWeight: FontWeight.bold)),
//                     Text(_extractedText, style: const TextStyle(fontSize: 13)),
//                   ],
//                 ),
//               )
//             else if (_extractedText.isNotEmpty)
//               Expanded(child: Text(_extractedText)),
//           ],
//         ),
//       ),
//     );
//   }
// }
