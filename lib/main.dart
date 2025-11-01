import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:open_filex/open_filex.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('records');
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نموذج حفظ إلى PDF',
      debugShowCheckedModeBanner: false,
      home: RecordsPage(),
    );
  }
}

class RecordsPage extends StatefulWidget {
  @override
  _RecordsPageState createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  final Box box = Hive.box('records');

  void _confirmDelete(String key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('حذف السجل'),
        content: Text('متأكد بدك تحذف هذا السجل نهائيًا؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      await box.delete(key);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف السجل')));
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('السجلات')),
      body: ValueListenableBuilder(
        valueListenable: box.listenable(),
        builder: (context, _, __) {
          final keys = box.keys.map((k) => k.toString()).toList();
          if (keys.isEmpty) {
            return Center(child: Text('لا يوجد سجلات بعد'));
          }
          return ListView.builder(
            itemCount: keys.length,
            itemBuilder: (context, index) {
              final key = keys[index];
              final rec = box.get(key) as Map?;
              return ListTile(
                title: Text(rec?['الاسم'] ?? 'بدون اسم'),
                subtitle: Text(rec?['الكنية'] ?? ''),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FormPage(recordKey: key))),
                trailing: IconButton(
                  icon: Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _confirmDelete(key),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        child: Icon(Icons.add),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FormPage())),
      ),
    );
  }
}

class FormPage extends StatefulWidget {
  final String? recordKey;
  FormPage({this.recordKey});
  @override
  _FormPageState createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> ctrls = {};

  late String currentKey;
  Uint8List? imageBytes;

  final fields = [
    'الاسم','الكنية','اسم الأب','اسم الجد','اسم ونسبة الام','محل وتاريخ الولادة',
    'السكن السابق','السكن الحالي','نوع السكن','الاوصاف والعلامات المميزه',
    'الوضع العائلي','عدد الزوجات','عدد الاولاد','العمل قبل الثوره','العمل الحالي',
    'المؤهل العلمي','الوضع المادي','الخدمة الإلزامية','مكان الخدمة','الاختصاص',
    'تاريخ التسريح','الفصائل التي انضم اليها','موقفه من الثورة','موقفه من الجماعة',
    'العمل ضمن الفصائل','الدول التي سافر اليها','اقاربه مع  النظام البائد',
    'اقاربه عند الفصائل مدى التأثر بهم','اقاربه عند تنظيم الدوله','اقاربه تم سجنهم عند الجهاز الامني',
    'الناحيه الاخلاقيه','الالتزام الديني','توجه الفكري','الاهليه القيادية',
    'قوه الشخصية','هل يتاثر بالاخرين','هل يؤثر بالاخرين','طبيعة العلاقة مع الناس',
    'اهم صفات الشخصية','القدره على المحاوره والاقناع','هل سجن سابقا','موجز عن حياته'
  ];

  @override
  void initState() {
    super.initState();
    for (var f in fields) ctrls[f] = TextEditingController();
    currentKey = widget.recordKey ?? DateTime.now().millisecondsSinceEpoch.toString();
    if (widget.recordKey != null) _loadRecord();
  }

  @override
  void dispose() {
    for (var c in ctrls.values) c.dispose();
    super.dispose();
  }

  void _loadRecord() {
    final box = Hive.box('records');
    final rec = box.get(widget.recordKey) as Map?;
    if (rec != null) {
      for (var f in fields) ctrls[f]!.text = rec[f] ?? '';
      final bytes = rec['imageBytes'];
      if (bytes is Uint8List) imageBytes = bytes;
      else imageBytes = null;
      setState(() {});
    }
  }

  Future pickImage() async {
    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    imageBytes = await file.readAsBytes();
    setState(() {});
  }

  // محاولة آمنة للحصول على مجلد Documents، مع fallback لمجلد مؤقت
  Future<Directory> _safeGetDirectory(String subDir) async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/$subDir');
      if (!(await dir.exists())) await dir.create(recursive: true);
      return dir;
    } catch (e) {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/$subDir');
      if (!(await dir.exists())) await dir.create(recursive: true);
      // نعرض تنبيه للمستخدم أن التطبيق استخدم مجلد مؤقت
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الوصول لمجلد Documents، تم استخدام مجلد مؤقت')));
      return dir;
    }
  }

  Future<String> _savePdf() async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        build: (pw.Context context) => [
          pw.Center(child: pw.Text("السجل الشخصي", style: pw.TextStyle(fontSize: 24))),
          pw.SizedBox(height: 20),
          ...fields.map((f) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text("$f: ${ctrls[f]!.text}", style: pw.TextStyle(fontSize: 14)),
              pw.SizedBox(height: 8),
            ],
          )),
          if (imageBytes != null)
            pw.Column(children: [
              pw.SizedBox(height: 16),
              pw.Text('الصورة الشخصية:', style: pw.TextStyle(fontSize: 16)),
              pw.SizedBox(height: 8),
              pw.Image(pw.MemoryImage(imageBytes!), width: 120, height: 160),
            ]),
        ],
      ),
    );

    final dir = await _safeGetDirectory('pdf_records');
    final filename = '${DateTime.now().millisecondsSinceEpoch}_record.pdf';
    final outPath = '${dir.path}/$filename';
    final outFile = File(outPath);

    final Uint8List bytes = await pdf.save();
    await outFile.writeAsBytes(bytes, flush: true);

    if (await outFile.exists()) return outPath;
    throw Exception('فشل حفظ ملف PDF');
  }

  void _saveLocalRecord() async {
    final box = Hive.box('records');
    final map = <String, dynamic>{};
    for (var f in fields) map[f] = ctrls[f]!.text;
    map['imageBytes'] = imageBytes;
    await box.put(currentKey, map);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حفظ السجل بنجاح')));
    if (widget.recordKey == null) Navigator.pop(context);
  }

  void _confirmDeleteCurrent() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('حذف السجل'),
        content: Text('بدك تحذف هذا السجل؟ العملية نهائية'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      final box = Hive.box('records');
      await box.delete(currentKey);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف السجل')));
      Navigator.pop(context);
    }
  }

  Future _exportAndShare() async {
    try {
      final path = await _savePdf();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حفظ ملف PDF في: $path')));
      await Share.shareXFiles([XFile(path)], text: 'سجل شخصي PDF');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ عند حفظ PDF: $e')));
    }
  }

  Future _createPdfAndOpen() async {
    try {
      final path = await _savePdf();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حفظ ملف PDF في: $path')));
      await OpenFilex.open(path);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ عند حفظ/فتح PDF: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isExisting = widget.recordKey != null;
    return Scaffold(
      appBar: AppBar(
        title: Text('نموذج'),
        actions: [
          if (isExisting) IconButton(icon: Icon(Icons.delete), onPressed: _confirmDeleteCurrent),
          IconButton(icon: Icon(Icons.save), onPressed: _saveLocalRecord),
          IconButton(icon: Icon(Icons.picture_as_pdf), onPressed: _createPdfAndOpen),
          IconButton(icon: Icon(Icons.share), onPressed: _exportAndShare),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(12),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Align(alignment: Alignment.centerRight, child: Text('الصورة الشخصية', textDirection: TextDirection.rtl)),
              SizedBox(height: 8),
              GestureDetector(
                onTap: pickImage,
                child: Container(
                  width: 120,
                  height: 160,
                  color: Colors.grey[200],
                  child: imageBytes != null ? Image.memory(imageBytes!, fit: BoxFit.cover) : Icon(Icons.camera_alt),
                ),
              ),
              SizedBox(height: 12),
              ...fields.map((f) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6.0),
                child: TextFormField(
                  controller: ctrls[f],
                  textDirection: TextDirection.rtl,
                  maxLines: f == 'موجز عن حياته' ? 5 : 1,
                  decoration: InputDecoration(
                    labelText: f,
                    border: OutlineInputBorder(),
                  ),
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }
}