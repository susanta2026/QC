import 'dart:io';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QcInspectorApp());
}

class QcInspectorApp extends StatelessWidget {
  const QcInspectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QC Inspector',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F172A),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class InspectionRecord {
  final int? id;
  final String poNumber;
  final String itemName;
  final String status;
  final String notes;
  final String? photoPath;
  final String createdAt;

  InspectionRecord({
    this.id,
    required this.poNumber,
    required this.itemName,
    required this.status,
    required this.notes,
    this.photoPath,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'po_number': poNumber,
        'item_name': itemName,
        'status': status,
        'notes': notes,
        'photo_path': photoPath,
        'created_at': createdAt,
      };

  factory InspectionRecord.fromMap(Map<String, dynamic> map) => InspectionRecord(
        id: map['id'] as int?,
        poNumber: map['po_number'] as String,
        itemName: map['item_name'] as String,
        status: map['status'] as String,
        notes: map['notes'] as String,
        photoPath: map['photo_path'] as String?,
        createdAt: map['created_at'] as String,
      );
}

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'qc_inspector.db');
    _database = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE inspections (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            po_number TEXT NOT NULL,
            item_name TEXT NOT NULL,
            status TEXT NOT NULL,
            notes TEXT NOT NULL,
            photo_path TEXT,
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _database!;
  }

  Future<int> insert(InspectionRecord record) async {
    final db = await database;
    return await db.insert('inspections', record.toMap());
  }

  Future<List<InspectionRecord>> getAll() async {
    final db = await database;
    final maps = await db.query('inspections', orderBy: 'id DESC');
    return maps.map((e) => InspectionRecord.fromMap(e)).toList();
  }

  Future<int> delete(int id) async {
    final db = await database;
    return await db.delete('inspections', where: 'id = ?', whereArgs: [id]);
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<InspectionRecord> _records = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final data = await DatabaseHelper.instance.getAll();
    if (mounted) {
      setState(() {
        _records = data;
        _loading = false;
      });
    }
  }

  Future<void> _exportPdf(InspectionRecord record) async {
    final pdf = pw.Document();
    pw.MemoryImage? image;
    if (record.photoPath != null && File(record.photoPath!).existsSync()) {
      image = pw.MemoryImage(File(record.photoPath!).readAsBytesSync());
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('QC INSPECTION REPORT',
                style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 12),
            pw.Text('PO / DO Number: ${record.poNumber}'),
            pw.Text('Item / Equipment: ${record.itemName}'),
            pw.Text('Status: ${record.status}'),
            pw.Text('Date: ${record.createdAt}'),
            pw.SizedBox(height: 8),
            pw.Text('Notes: ${record.notes}'),
            if (image != null) ...[
              pw.SizedBox(height: 16),
              pw.Image(image, height: 280, fit: pw.BoxFit.contain),
            ],
          ],
        ),
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'QC_${record.poNumber.replaceAll('/', '_')}.pdf'));
    await file.writeAsBytes(await pdf.save());
    await Share.shareXFiles([XFile(file.path)], text: 'QC Report ${record.poNumber}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('QC Inspector'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
              ? const Center(
                  child: Text('Belum ada data inspeksi.\nTekan + untuk menambah.',
                      textAlign: TextAlign.center),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _records.length,
                  itemBuilder: (context, index) {
                    final r = _records[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: r.photoPath != null && File(r.photoPath!).existsSync()
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.file(File(r.photoPath!),
                                    width: 50, height: 50, fit: BoxFit.cover),
                              )
                            : const Icon(Icons.assignment_turned_in, size: 36),
                        title: Text('${r.poNumber} - ${r.itemName}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${r.status} • ${r.createdAt}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.picture_as_pdf),
                          onPressed: () => _exportPdf(r),
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final added = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const NewInspectionScreen()),
          );
          if (added == true) _loadRecords();
        },
        icon: const Icon(Icons.add_a_photo),
        label: const Text('Inspeksi Baru'),
      ),
    );
  }
}

class NewInspectionScreen extends StatefulWidget {
  const NewInspectionScreen({super.key});

  @override
  State<NewInspectionScreen> createState() => _NewInspectionScreenState();
}

class _NewInspectionScreenState extends State<NewInspectionScreen> {
  final _poController = TextEditingController();
  final _itemController = TextEditingController();
  final _notesController = TextEditingController();
  String _status = 'PASS';
  String? _photoPath;
  bool _saving = false;

  Future<void> _scanPoOcr() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.camera, imageQuality: 100);
    if (picked == null) return;

    final inputImage = InputImage.fromFilePath(picked.path);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final recognized = await recognizer.processImage(inputImage);
    await recognizer.close();

    final lines = recognized.text.split('\n');
    String detected = '';
    for (final line in lines) {
      if (line.toUpperCase().contains('PO') || line.toUpperCase().contains('DO')) {
        detected = line.trim();
        break;
      }
    }
    if (detected.isEmpty && lines.isNotEmpty) {
      detected = lines.first.trim();
    }
    setState(() {
      _poController.text = detected;
    });
  }

  Future<void> _takePhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.camera, imageQuality: 100);
    if (picked == null) return;

    try {
      await Gal.putImage(picked.path, album: 'QC Inspector');
    } catch (_) {}

    setState(() {
      _photoPath = picked.path;
    });
  }

  Future<void> _save() async {
    if (_poController.text.trim().isEmpty || _itemController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor PO/DO dan Nama Item wajib diisi')),
      );
      return;
    }
    setState(() => _saving = true);

    final record = InspectionRecord(
      poNumber: _poController.text.trim(),
      itemName: _itemController.text.trim(),
      status: _status,
      notes: _notesController.text.trim(),
      photoPath: _photoPath,
      createdAt: DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
    );
    await DatabaseHelper.instance.insert(record);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inspeksi Baru')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _poController,
                    decoration: const InputDecoration(
                      labelText: 'Nomor PO / DO',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _scanPoOcr,
                  icon: const Icon(Icons.document_scanner),
                  tooltip: 'Scan OCR PO/DO',
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _itemController,
              decoration: const InputDecoration(
                labelText: 'Nama Item / Unit',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _status,
              decoration: const InputDecoration(
                labelText: 'Status QC',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'PASS', child: Text('PASS')),
                DropdownMenuItem(value: 'HOLD', child: Text('HOLD')),
                DropdownMenuItem(value: 'REJECT', child: Text('REJECT')),
              ],
              onChanged: (v) => setState(() => _status = v ?? 'PASS'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Catatan Inspeksi',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _takePhoto,
              icon: const Icon(Icons.camera_alt),
              label: Text(_photoPath == null ? 'Ambil Foto Unit' : 'Foto Tersimpan'),
            ),
            if (_photoPath != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(File(_photoPath!), height: 180, fit: BoxFit.cover),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Simpan Laporan'),
            ),
          ],
        ),
      ),
    );
  }
}
