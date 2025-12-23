import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'dart:convert';

void main() {
  runApp(const FolderCompareApp());
}

class FolderCompareApp extends StatelessWidget {
  const FolderCompareApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Comparador de Pastas',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: const FolderComparePage(),
    );
  }
}

class FolderComparePage extends StatefulWidget {
  const FolderComparePage({Key? key}) : super(key: key);

  @override
  State<FolderComparePage> createState() => _FolderComparePageState();
}

class _FolderComparePageState extends State<FolderComparePage> {
  String? folder1Path;
  String? folder2Path;
  List<FileComparison> comparisons = [];
  bool isComparing = false;

  Future<void> selectFolder(int folderNumber) async {
    String? selectedDirectory = await FilePicker.platform.getDirectoryPath();

    if (selectedDirectory != null) {
      setState(() {
        if (folderNumber == 1) {
          folder1Path = selectedDirectory;
        } else {
          folder2Path = selectedDirectory;
        }
        comparisons.clear();
      });
    }
  }

  Future<Map<String, FileInfo>> getFilesInfo(String folderPath) async {
    final dir = Directory(folderPath);
    final files = <String, FileInfo>{};

    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        final relativePath = entity.path.substring(folderPath.length + 1);
        final stat = await entity.stat();
        final hash = await calculateFileHash(entity);

        files[relativePath] = FileInfo(
          path: relativePath,
          size: stat.size,
          hash: hash,
        );
      }
    }

    return files;
  }

  Future<String> calculateFileHash(File file) async {
    try {
      final bytes = await file.readAsBytes();
      return md5.convert(bytes).toString();
    } catch (e) {
      return '';
    }
  }

  Future<void> compareDirectories() async {
    if (folder1Path == null || folder2Path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione ambas as pastas primeiro')),
      );
      return;
    }

    setState(() {
      isComparing = true;
      comparisons.clear();
    });

    try {
      final files1 = await getFilesInfo(folder1Path!);
      final files2 = await getFilesInfo(folder2Path!);

      final allPaths = {...files1.keys, ...files2.keys};

      for (final path in allPaths) {
        final file1 = files1[path];
        final file2 = files2[path];

        ComparisonStatus status;
        String details = '';

        if (file1 != null && file2 != null) {
          if (file1.hash == file2.hash) {
            status = ComparisonStatus.identical;
            details = 'Arquivos idênticos';
          } else {
            status = ComparisonStatus.different;
            details =
                'Conteúdo diferente (${_formatSize(file1.size)} vs ${_formatSize(file2.size)})';
          }
        } else if (file1 != null) {
          status = ComparisonStatus.onlyInFolder1;
          details = 'Apenas na Pasta 1 (${_formatSize(file1.size)})';
        } else {
          status = ComparisonStatus.onlyInFolder2;
          details = 'Apenas na Pasta 2 (${_formatSize(file2!.size)})';
        }

        comparisons.add(
          FileComparison(path: path, status: status, details: details),
        );
      }

      comparisons.sort((a, b) => a.path.compareTo(b.path));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao comparar: $e')));
    } finally {
      setState(() {
        isComparing = false;
      });
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final identicalCount = comparisons
        .where((c) => c.status == ComparisonStatus.identical)
        .length;
    final differentCount = comparisons
        .where((c) => c.status == ComparisonStatus.different)
        .length;
    final onlyIn1Count = comparisons
        .where((c) => c.status == ComparisonStatus.onlyInFolder1)
        .length;
    final onlyIn2Count = comparisons
        .where((c) => c.status == ComparisonStatus.onlyInFolder2)
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('Comparador de Pastas'), elevation: 2),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[100],
            child: Column(
              children: [
                FolderSelector(
                  label: 'Pasta 1',
                  path: folder1Path,
                  onSelect: () => selectFolder(1),
                ),
                const SizedBox(height: 12),
                FolderSelector(
                  label: 'Pasta 2',
                  path: folder2Path,
                  onSelect: () => selectFolder(2),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isComparing ? null : compareDirectories,
                    icon: isComparing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.compare_arrows),
                    label: Text(
                      isComparing ? 'Comparando...' : 'Comparar Pastas',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (comparisons.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.blue[50],
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _StatChip('Idênticos', identicalCount, Colors.green),
                  _StatChip('Diferentes', differentCount, Colors.orange),
                  _StatChip('Só Pasta 1', onlyIn1Count, Colors.blue),
                  _StatChip('Só Pasta 2', onlyIn2Count, Colors.purple),
                ],
              ),
            ),
          Expanded(
            child: comparisons.isEmpty
                ? const Center(
                    child: Text(
                      'Selecione duas pastas e clique em Comparar',
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                : ListView.builder(
                    itemCount: comparisons.length,
                    itemBuilder: (context, index) {
                      final comparison = comparisons[index];
                      return ComparisonTile(comparison: comparison);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _StatChip(String label, int count, Color color) {
    return Chip(
      label: Text('$label: $count'),
      backgroundColor: color.withOpacity(0.2),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.bold),
    );
  }
}

class FolderSelector extends StatelessWidget {
  final String label;
  final String? path;
  final VoidCallback onSelect;

  const FolderSelector({
    Key? key,
    required this.label,
    required this.path,
    required this.onSelect,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.folder, color: Colors.blue),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          path ?? 'Nenhuma pasta selecionada',
          style: TextStyle(
            color: path == null ? Colors.grey : Colors.black87,
            fontSize: 12,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: ElevatedButton(
          onPressed: onSelect,
          child: const Text('Selecionar'),
        ),
      ),
    );
  }
}

class ComparisonTile extends StatelessWidget {
  final FileComparison comparison;

  const ComparisonTile({Key? key, required this.comparison}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color color;

    switch (comparison.status) {
      case ComparisonStatus.identical:
        icon = Icons.check_circle;
        color = Colors.green;
        break;
      case ComparisonStatus.different:
        icon = Icons.warning;
        color = Colors.orange;
        break;
      case ComparisonStatus.onlyInFolder1:
        icon = Icons.arrow_forward;
        color = Colors.blue;
        break;
      case ComparisonStatus.onlyInFolder2:
        icon = Icons.arrow_back;
        color = Colors.purple;
        break;
    }

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(comparison.path),
      subtitle: Text(comparison.details),
      dense: true,
    );
  }
}

enum ComparisonStatus { identical, different, onlyInFolder1, onlyInFolder2 }

class FileComparison {
  final String path;
  final ComparisonStatus status;
  final String details;

  FileComparison({
    required this.path,
    required this.status,
    required this.details,
  });
}

class FileInfo {
  final String path;
  final int size;
  final String hash;

  FileInfo({required this.path, required this.size, required this.hash});
}
