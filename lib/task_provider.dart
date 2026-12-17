import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider state management untuk mengelola daftar tugas (Firestore & lokal).
class TaskProvider extends ChangeNotifier {
  /// Mengambil instance [FirebaseAuth] jika Firebase sudah terinisialisasi.
  FirebaseAuth? get _auth =>
      Firebase.apps.isNotEmpty ? FirebaseAuth.instance : null;

  /// Mengambil instance [FirebaseFirestore] jika Firebase sudah terinisialisasi.
  FirebaseFirestore? get _firestore =>
      Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  List<Map<String, String>> _inProgressTasks = [];
  List<Map<String, String>> _completedTasks = [];

  bool isLoading = false;

  List<Map<String, String>> get inProgressTasks => _inProgressTasks;
  List<Map<String, String>> get completedTasks => _completedTasks;

  List<Map<String, String>> get allTasks => [
    ..._inProgressTasks,
    ..._completedTasks,
  ];

  /// Membersihkan daftar tugas dari memori saat pengguna logout.
  void clearTasks() {
    _inProgressTasks = [];
    _completedTasks = [];
    notifyListeners();
  }

  /// Mengambil referensi koleksi tugas di Firestore berdasarkan UID pengguna aktif.
  CollectionReference<Map<String, dynamic>>? get _userTasksCollection {
    final currentUser = _auth?.currentUser;
    final firestore = _firestore;

    if (currentUser == null || firestore == null) return null;

    return firestore
        .collection('users')
        .doc(currentUser.uid)
        .collection('tasks');
  }

  /// Mengecek apakah tugas berstatus selesai berdasarkan daftar atau field waktu.
  bool isTaskCompleted(Map<String, String> task) {
    final id = task['_id'];
    if (id != null) {
      return _completedTasks.any((t) => t['_id'] == id);
    }
    return task['time'] == 'Selesai';
  }

  /// Membuat ID unik berbasis timestamp untuk tugas yang disimpan secara lokal.
  String _generateLocalId() {
    return DateTime.now().microsecondsSinceEpoch.toString();
  }

  /// Menyimpan daftar tugas berjalan dan selesai ke SharedPreferences lokal.
  Future<void> _saveToLocal() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('inProgressTasks', jsonEncode(_inProgressTasks));

    await prefs.setString('completedTasks', jsonEncode(_completedTasks));
  }

  /// Memuat daftar tugas dari SharedPreferences lokal dan memastikan setiap tugas memiliki ID.
  Future<void> loadFromLocal() async {
    final prefs = await SharedPreferences.getInstance();

    final inProgress = prefs.getString('inProgressTasks');
    final completed = prefs.getString('completedTasks');

    if (inProgress != null) {
      final List decoded = jsonDecode(inProgress);

      _inProgressTasks = decoded.map<Map<String, String>>((e) {
        final task = Map<String, String>.from(e);
        task['_id'] ??= _generateLocalId();
        return task;
      }).toList();
    }

    if (completed != null) {
      final List decoded = jsonDecode(completed);

      _completedTasks = decoded.map<Map<String, String>>((e) {
        final task = Map<String, String>.from(e);
        task['_id'] ??= _generateLocalId();
        return task;
      }).toList();
    }

    await _saveToLocal();
    notifyListeners();
  }

  /// Mengambil seluruh daftar tugas dari Firestore (atau lokal jika tidak login Firebase).
  Future<void> fetchTasksFromApi() async {
    isLoading = true;
    notifyListeners();

    try {
      final collection = _userTasksCollection;

      // Jika bukan akun Firebase, gunakan penyimpanan demo lokal
      if (collection == null) {
        await loadFromLocal();
        return;
      }

      final snapshot = await collection.get();
      final docs = snapshot.docs.toList()
        ..sort((a, b) {
          final tsA = a.data()['createdAt'] as Timestamp?;
          final tsB = b.data()['createdAt'] as Timestamp?;
          if (tsA == null && tsB == null) return 0;
          if (tsA == null) return 1;
          if (tsB == null) return -1;
          return tsA.compareTo(tsB);
        });

      _inProgressTasks = [];
      _completedTasks = [];

      for (final doc in docs) {
        final data = doc.data();

        final task = <String, String>{
          '_id': doc.id,
          'title': data['title']?.toString() ?? '',
          'desc': data['desc']?.toString() ?? '',
          'time': data['time']?.toString() ?? '',
        };

        if (data['isCompleted'] == true) {
          _completedTasks.add(task);
        } else {
          _inProgressTasks.add(task);
        }
      }
    } catch (e) {
      debugPrint('Error mengambil tugas: $e');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Mencari tugas berdasarkan kata kunci pada judul atau deskripsi.
  List<Map<String, String>> searchTasks(String query) {
    if (query.trim().isEmpty) {
      return [];
    }

    final keyword = query.toLowerCase().trim();

    return allTasks.where((task) {
      final title = task['title']?.toLowerCase() ?? '';
      final desc = task['desc']?.toLowerCase() ?? '';

      return title.contains(keyword) || desc.contains(keyword);
    }).toList();
  }

  /// Menambahkan tugas baru ke Firestore (atau lokal) dan memperbarui state.
  Future<void> addTask(Map<String, String> task) async {
    final collection = _userTasksCollection;

    if (collection != null) {
      final doc = collection.doc();

      await doc.set({
        'title': task['title'] ?? '',
        'desc': task['desc'] ?? '',
        'time': task['time'] ?? '',
        'isCompleted': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      _inProgressTasks.add({...task, '_id': doc.id});
    } else {
      final newTask = Map<String, String>.from(task);
      newTask['_id'] = _generateLocalId();

      _inProgressTasks.add(newTask);
      await _saveToLocal();
    }

    notifyListeners();
  }

  /// Menghapus tugas berjalan berdasarkan indeksnya di daftar.
  Future<void> removeTask(int index) async {
    if (index < 0 || index >= _inProgressTasks.length) return;

    final task = _inProgressTasks[index];
    final collection = _userTasksCollection;

    if (collection != null) {
      final id = task['_id'];

      if (id != null) {
        await collection.doc(id).delete();
      }
    }

    _inProgressTasks.removeAt(index);

    if (collection == null) {
      await _saveToLocal();
    }

    notifyListeners();
  }

  /// Menandai tugas berjalan pada indeks tertentu sebagai selesai.
  Future<void> completeTask(int index) async {
    if (index < 0 || index >= _inProgressTasks.length) return;

    final task = Map<String, String>.from(_inProgressTasks[index]);
    final collection = _userTasksCollection;

    task['time'] = 'Selesai';

    if (collection != null) {
      final id = task['_id'];

      if (id != null) {
        await collection.doc(id).update({
          'time': 'Selesai',
          'isCompleted': true,
        });
      }
    }

    _completedTasks.add(task);
    _inProgressTasks.removeAt(index);

    if (collection == null) {
      await _saveToLocal();
    }

    notifyListeners();
  }

  /// Membalik status tugas antara sedang berjalan dan selesai.
  Future<void> toggleTaskStatus(Map<String, String> task) async {
    final id = task['_id'];

    final inProgressIndex = _inProgressTasks.indexWhere(
      (t) => id != null
          ? t['_id'] == id
          : t['title'] == task['title'] && t['desc'] == task['desc'],
    );

    final completedIndex = _completedTasks.indexWhere(
      (t) => id != null
          ? t['_id'] == id
          : t['title'] == task['title'] && t['desc'] == task['desc'],
    );

    final collection = _userTasksCollection;

    if (inProgressIndex != -1) {
      final item = Map<String, String>.from(_inProgressTasks[inProgressIndex]);

      item['time'] = 'Selesai';

      if (collection != null && item['_id'] != null) {
        await collection.doc(item['_id']).update({
          'time': 'Selesai',
          'isCompleted': true,
        });
      }

      _completedTasks.add(item);
      _inProgressTasks.removeAt(inProgressIndex);
    } else if (completedIndex != -1) {
      final item = Map<String, String>.from(_completedTasks[completedIndex]);

      item['time'] = 'Deadline: Hari ini';

      if (collection != null && item['_id'] != null) {
        await collection.doc(item['_id']).update({
          'time': 'Deadline: Hari ini',
          'isCompleted': false,
        });
      }

      _inProgressTasks.add(item);
      _completedTasks.removeAt(completedIndex);
    }

    if (collection == null) {
      await _saveToLocal();
    }

    notifyListeners();
  }

  /// Memperbarui judul, deskripsi, dan deadline tugas yang sudah ada.
  Future<void> updateTask(
    Map<String, String> oldTask,
    Map<String, String> updatedTask,
  ) async {
    final id = oldTask['_id'];

    final inProgressIndex = _inProgressTasks.indexWhere(
      (t) => id != null
          ? t['_id'] == id
          : t['title'] == oldTask['title'] && t['desc'] == oldTask['desc'],
    );

    final completedIndex = _completedTasks.indexWhere(
      (t) => id != null
          ? t['_id'] == id
          : t['title'] == oldTask['title'] && t['desc'] == oldTask['desc'],
    );

    final collection = _userTasksCollection;

    final newTask = <String, String>{...updatedTask, if (id != null) '_id': id};

    if (collection != null && id != null) {
      await collection.doc(id).update({
        'title': newTask['title'] ?? '',
        'desc': newTask['desc'] ?? '',
        'time': newTask['time'] ?? '',
      });
    }

    if (inProgressIndex != -1) {
      _inProgressTasks[inProgressIndex] = newTask;
    } else if (completedIndex != -1) {
      _completedTasks[completedIndex] = newTask;
    }

    if (collection == null) {
      await _saveToLocal();
    }

    notifyListeners();
  }

  /// Menghapus tugas dari Firestore (atau lokal) dan dari daftar memori.
  Future<void> deleteTask(Map<String, String> task) async {
    final id = task['_id'];

    final collection = _userTasksCollection;

    if (collection != null && id != null) {
      await collection.doc(id).delete();
    }

    if (id != null) {
      _inProgressTasks.removeWhere((t) => t['_id'] == id);
      _completedTasks.removeWhere((t) => t['_id'] == id);
    } else {
      final title = task['title'] ?? '';
      final desc = task['desc'] ?? '';

      _inProgressTasks.removeWhere(
        (t) => t['title'] == title && t['desc'] == desc,
      );

      _completedTasks.removeWhere(
        (t) => t['title'] == title && t['desc'] == desc,
      );
    }

    if (collection == null) {
      await _saveToLocal();
    }

    notifyListeners();
  }
}
