import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http_parser/http_parser.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:html' as html;

class Book {
  final int id;
  final String title;
  final String description;
  final String faculty;
  final String author;
  final bool isPdf;
  final String pdfUrl;
  final bool isBorrowed;
  final String borrowerName;
  final String borrowerId;
  final int copies; // عدد النسخ
  final String location; // موقع الكتاب في المكتبة
  

  Book({
    required this.id,
    required this.title,
    required this.description,
    required this.faculty,
    required this.author,
    required this.isPdf,
    required this.pdfUrl,
    required this.isBorrowed,
    required this.borrowerName,
    required this.borrowerId,
    required this.copies,
    required this.location,
  });

  factory Book.fromJson(Map<String, dynamic> json) {
    return Book(
      id: json['id'],
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      faculty: json['faculty'] ?? '',
      author: json['author'] ?? '',
      isPdf: json['is_pdf'] == 1,
      pdfUrl: json['pdf_url'] ?? '',
      isBorrowed: json['is_borrowed'] == 1,
      borrowerName: json['borrower_name'] ?? '',
      borrowerId: json['borrower_id'] ?? '',
      copies: json['copies'] ?? 1, // قيمة افتراضية 1
      location: json['location'] ?? '', // قيمة افتراضية فارغة
    );
  }
}




class BookListPage extends StatefulWidget {
  const BookListPage({Key? key}) : super(key: key);

  @override
  _BookListPageState createState() => _BookListPageState();
}

class _BookListPageState extends State<BookListPage> {
  List<Book> books = [];
  String facultyFilter = '';
  String searchQuery = '';
  List<String> faculties = [];


  String apiUrl = 'http://localhost:5000/api/books';

  @override
  void initState() {
    super.initState();
    fetchBooks();
    fetchFaculties();
  }

Future<void> fetchBooks() async {
  String url = apiUrl;
  List<String> params = [];

  if (facultyFilter.isNotEmpty) {
    params.add('faculty=${Uri.encodeQueryComponent(facultyFilter)}');
  }

  if (searchQuery.isNotEmpty) {
    params.add('search=${Uri.encodeQueryComponent(searchQuery)}');
  }

  if (params.isNotEmpty) {
    url += '?' + params.join('&');
  }

  var res = await http.get(Uri.parse(url));
  var data = json.decode(res.body) as List;
  setState(() {
    books = data.map((e) => Book.fromJson(e)).toList();
  });
}


Future<void> editBook(Book book) async {
  TextEditingController titleC = TextEditingController(text: book.title);
  TextEditingController descC = TextEditingController(text: book.description);
  TextEditingController authorC = TextEditingController(text: book.author);
  TextEditingController facultyC = TextEditingController(text: book.faculty);
  TextEditingController copiesC = TextEditingController(text: book.copies.toString()); // جديد
  TextEditingController locationC = TextEditingController(text: book.location);


  PlatformFile? pickedFile;

  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (context, setStateDialog) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text('تعديل كتاب', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
        content: SingleChildScrollView(
          child: Column(
            children: [
              _buildInput(titleC, 'عنوان الكتاب'),
              _buildInput(copiesC, 'عدد النسخ'),
              _buildInput(descC, 'الوصف'),
              _buildInput(authorC, 'المؤلف'),
              _buildInput(facultyC, 'الكلية'),
              _buildInput(locationC, 'موقع الكتاب في المكتبة '), // 👈 جديد
              const SizedBox(height: 10),
              ElevatedButton.icon(
                icon: Icon(Icons.upload, color: Colors.white),
                label: Text('تغيير PDF (اختياري)', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Color(0xFF00274C),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onPressed: () async {
                  var result = await FilePicker.platform.pickFiles(
                    type: FileType.custom,
                    allowedExtensions: ['pdf'],
                    withData: true,
                  );
                  if (result != null) {
                    setStateDialog(() {
                      pickedFile = result.files.first;
                    });
                  }
                },
              ),
              if (pickedFile != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('تم اختيار: ${pickedFile!.name}', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text('إلغاء', style: TextStyle(color: Colors.black))),
          ElevatedButton(
            onPressed: () async {
              if (titleC.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('العنوان مطلوب!'), backgroundColor: Colors.red),
                );
                return;
              }

              var request = http.MultipartRequest("PUT", Uri.parse('$apiUrl/${book.id}'));
              request.fields['title'] = titleC.text;
              request.fields['copies'] = copiesC.text; // إضافة قبل إرسال الطلب
              request.fields['description'] = descC.text;
              request.fields['author'] = authorC.text;
              request.fields['faculty'] = facultyC.text;
              request.fields['location'] = locationC.text;

              if (pickedFile != null) {
                if (kIsWeb) {
                  request.files.add(http.MultipartFile.fromBytes(
                    'pdf',
                    pickedFile!.bytes!,
                    filename: pickedFile!.name,
                    contentType: MediaType('application', 'pdf'),
                  ));
                } else {
                  request.files.add(await http.MultipartFile.fromPath(
                    'pdf',
                    pickedFile!.path!,
                    contentType: MediaType('application', 'pdf'),
                  ));
                }
              }

              await request.send();
              Navigator.pop(c);
              fetchBooks();

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('تم تعديل الكتاب بنجاح'), backgroundColor: Colors.green, duration: Duration(seconds: 3)),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF00274C)),
            child: Text('حفظ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    ),
  );
}

Future<void> borrowBook(Book book) async {
  TextEditingController nameC = TextEditingController();
  TextEditingController idC = TextEditingController();

  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: Text("استعارة كتاب", style: TextStyle(fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameC,
            decoration: InputDecoration(labelText: "اسم الطالب"),
          ),
          SizedBox(height: 10),
          TextField(
            controller: idC,
            decoration: InputDecoration(labelText: "الرقم الجامعي"),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text("إلغاء"),
        ),
        ElevatedButton(
          onPressed: () async {
            if (nameC.text.isEmpty || idC.text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("كل الحقول مطلوبة!"),
                  backgroundColor: Colors.grey,
                ),
              );
              return;
            }

            var res = await http.post(
              Uri.parse("http://localhost:5000/api/borrow/${book.id}"),
              body: {
                "name": nameC.text,
                "student_id": idC.text,
                "faculty": book.faculty, // مهم عشان جدول borrowed_books
              },
            );

            Navigator.pop(c);
            fetchBooks();
          },
          child: Text("تأكيد"),
        ),
      ],
    ),
  );
}



Future<void> returnBook(Book book) async {
  TextEditingController idC = TextEditingController();

  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: Text("إرجاع كتاب"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: idC,
            decoration: InputDecoration(labelText: "الرقم الجامعي للطالب"),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text("إلغاء"),
        ),
        ElevatedButton(
          onPressed: () async {
            if (idC.text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("الرقم الجامعي مطلوب!"),
                  backgroundColor: Colors.grey,
                ),
              );
              return;
            }

            try {
              var res = await http.post(
                Uri.parse("http://localhost:5000/api/return/${book.id}"),
                body: {
                  "student_id": idC.text,
                },
              );

              Navigator.pop(c); // نقفل الـ Dialog أولاً

              // نحاول نفكّ body كـ JSON (في حالة success أو error)
              Map<String, dynamic>? data;
              try {
                data = json.decode(res.body);
              } catch (_) {
                data = null;
              }

              if (res.statusCode == 200) {
                // نجاح
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(data?['message'] ?? "تم إرجاع الكتاب بنجاح"),
                    backgroundColor: Colors.green,
                  ),
                );
                fetchBooks();
              } else {
                // خطأ (مثلاً 400 لما ما يكون في استعارة لهذا الطالب)
                String errorMsg =
                    data?['error'] ?? "فشل إرجاع الكتاب، تأكد من الرقم الجامعي";
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(errorMsg),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            } catch (e) {
              Navigator.pop(c);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("حدث خطأ في الاتصال بالسيرفر"),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
          child: Text("تأكيد"),
        ),
      ],
    ),
  );
}





  Future<void> addBook() async {
    TextEditingController titleC = TextEditingController();
    TextEditingController descC = TextEditingController();
    TextEditingController authorC = TextEditingController();
    TextEditingController facultyC = TextEditingController();
    TextEditingController copiesC = TextEditingController(); // جديد
    TextEditingController locationC = TextEditingController();
    PlatformFile? pickedFile;

    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Text('إضافة كتاب',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
          content: SingleChildScrollView(
            child: Column(
              children: [
                _buildInput(titleC, 'عنوان الكتاب'),
                _buildInput(copiesC, 'عدد النسخ'),
                _buildInput(descC, 'الوصف'),
                _buildInput(authorC, 'المؤلف'),
                _buildInput(facultyC, 'الكلية'),
                _buildInput(locationC, 'موقع الكتاب في المكتبة '), // 👈 جديد
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  icon: Icon(Icons.upload, color: Colors.white),
                  label: Text('إرفاق PDF (اختياري)', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF00274C),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                  onPressed: () async {
                    var result = await FilePicker.platform.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['pdf'],
                      withData: true,
                    );
                    if (result != null) {
                      setStateDialog(() {
                        pickedFile = result.files.first;
                      });
                    }
                  },
                ),
                if (pickedFile != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('تم اختيار: ${pickedFile!.name}',
                        style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text('إلغاء', style: TextStyle(color: Colors.black))),
            ElevatedButton(
              onPressed: () async {
                if (titleC.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('العنوان مطلوب!'), backgroundColor: Colors.red),
                  );
                  return;
                }

                var request = http.MultipartRequest("POST", Uri.parse(apiUrl));
                request.fields['title'] = titleC.text;
                request.fields['copies'] = copiesC.text; // إضافة قبل إرسال الطلب
                request.fields['description'] = descC.text;
                request.fields['author'] = authorC.text;
                request.fields['faculty'] = facultyC.text;
                request.fields['location'] = locationC.text;

                if (pickedFile != null) {
                  if (kIsWeb) {
                    request.files.add(http.MultipartFile.fromBytes(
                      'pdf',
                      pickedFile!.bytes!,
                      filename: pickedFile!.name,
                      contentType: MediaType('application', 'pdf'),
                    ));
                  } else {
                    request.files.add(await http.MultipartFile.fromPath(
                      'pdf',
                      pickedFile!.path!,
                      contentType: MediaType('application', 'pdf'),
                    ));
                  }
                }

                await request.send();
                Navigator.pop(c);
                fetchBooks();

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('تمت إضافة الكتاب بنجاح'),
                    backgroundColor: Colors.green,
                    duration: Duration(seconds: 3),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF00274C)),
              child: Text('إضافة', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInput(TextEditingController c, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.grey[100],
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  void downloadPdf(String url) {
    if (kIsWeb) {
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', '')
        ..target = 'blank';
      anchor.click();
    } else {
      openPdf(url);
    }
  }

  void openPdf(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل فتح ملف الـ PDF')),
      );
    }
  }

Future<void> fetchFaculties() async {
  final url = Uri.parse("http://localhost:5000/api/faculties");

  var res = await http.get(url);

  if (res.statusCode == 200) {
    List data = json.decode(res.body);

    setState(() {
      faculties = data.map((e) => e.toString()).toList();
    });
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('University Library', style: TextStyle(color: Colors.white)),
        backgroundColor: Color(0xFF00274C),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: Container(
          width: 1300,
          padding: EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            // boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 6))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
Container(
  constraints: BoxConstraints(
    maxHeight: 120,
  ),
  child: SingleChildScrollView(
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: faculties.map((f) {
        bool isSelected = (facultyFilter == f);

        return ChoiceChip(
          label: Text(f),
          selected: isSelected,
          selectedColor: Color(0xFF00274C),
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : Colors.black,
            fontWeight: FontWeight.bold,
          ),
          onSelected: (_) {
            setState(() {
              facultyFilter = isSelected ? '' : f;
            });
            fetchBooks();
          },
        );
      }).toList(),
    ),
  ),
),
SizedBox(height: 16),

              TextField(
  decoration: InputDecoration(
    labelText: 'بحث عن كتاب (عنوان، مؤلف، كلية...)',
    filled: true,
    fillColor: const Color.fromARGB(255, 255, 255, 255),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    prefixIcon: Icon(Icons.search),
  ),
  onChanged: (v) {
    searchQuery = v;
    fetchBooks();
  },
),
SizedBox(height: 12),

              SizedBox(height: 20),
              Expanded(
                child: GridView.builder(
                  itemCount: books.length,
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 250,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.7,

                  ),
                  itemBuilder: (c, i) {
                    var b = books[i];
          return Card(
  color: Colors.grey[50],
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  child: Padding(
    padding: EdgeInsets.all(8),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          children: [
            // أيقونة الكتاب قابلة للضغط لتنزيل PDF
            Center(
              child: InkWell(
                onTap: () {
                  if (b.isPdf) downloadPdf(b.pdfUrl);
                },
                child: Icon(
                  b.isPdf ? Icons.picture_as_pdf : Icons.book,
                  size: 48,
                  color: b.isPdf ? Colors.redAccent : Colors.blueGrey,
                ),
              ),
            ),
        
          ],
        ),
        SizedBox(height: 8),
        Text(
          b.title,
          style: TextStyle(fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        SizedBox(height: 4),
        Text("الكاتب: ${b.author}", style: TextStyle(color: Colors.grey[700]), maxLines: 1, overflow: TextOverflow.ellipsis,),
        SizedBox(height: 3),
        Text("الكلية: ${b.faculty}", style: TextStyle(color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis,),
        if (b.location.isNotEmpty)
  Text(
    "الموقع: ${b.location}",
    style: TextStyle(color: Colors.blueGrey, fontSize: 12),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
),
        if (!b.isPdf)
          Container(
            margin: EdgeInsets.only(top: 6),
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Color(0xFF00274C)),
            ),
                child: Column(
      children: [
        Text('في المكتبة', style: TextStyle(color: Color(0xFF00274C), fontWeight: FontWeight.bold, fontSize: 12)),
        Text("عدد النسخ: ${b.copies}", style: TextStyle(color: Colors.grey[700])),
      ],
    ),
          ),
SizedBox(height: 8),

if (!b.isPdf)
  Column(
    children: [
      if (b.copies > 0)
        ElevatedButton(
          onPressed: () => borrowBook(b),
          style: ElevatedButton.styleFrom(
            backgroundColor: Color(0xFF00274C),
          ),
          child: Text("استعارة", style: TextStyle(color: Colors.white)),
        )
      else
        Text(
          "لا توجد نسخ متاحة حالياً",
          style: TextStyle(color: Colors.red),
        ),
      const SizedBox(height: 4),
      ElevatedButton(
        onPressed: () => returnBook(b),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.grey,
        ),
        child: Text("إرجاع كتاب"),
      ),
    ],
  ),



     Row(
  mainAxisAlignment: MainAxisAlignment.end,
  children: [
    IconButton(
      icon: Icon(Icons.edit, color: Colors.blue),
      onPressed: () {
        editBook(b);
      },
    ),
    IconButton(
      icon: Icon(Icons.delete, color: Colors.red),
      onPressed: () async {
        bool confirm = await showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('تأكيد الحذف'),
            content: Text('هل أنت متأكد من حذف هذا الكتاب؟'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text('إلغاء'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text('حذف', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );

        if (confirm) {
          var res = await http.delete(Uri.parse('$apiUrl/${b.id}'));
          if (res.statusCode == 200) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('تم حذف الكتاب بنجاح'),
                backgroundColor: Colors.green,
              ),
            );
            fetchBooks();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('فشل حذف الكتاب'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      },
    ),
  ],
),

      ],
    ),
  ),
);

                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Color(0xFF00274C),
        child: Icon(Icons.add, color: Colors.white),
        onPressed: addBook,
      ),
    );
  }
}
