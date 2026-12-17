import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Provider state management untuk autentikasi dan profil pengguna via Firebase.
class AuthProvider extends ChangeNotifier {
  /// Mengambil instance [FirebaseAuth] jika Firebase sudah terinisialisasi.
  FirebaseAuth? get _auth =>
      Firebase.apps.isNotEmpty ? FirebaseAuth.instance : null;

  /// Mengambil instance [FirebaseFirestore] jika Firebase sudah terinisialisasi.
  FirebaseFirestore? get _firestore =>
      Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  UserModel? _user;
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _errorMessage;
  String? _token;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  bool get isLoggedIn => _user != null;
  String? get errorMessage => _errorMessage;
  String? get token => _token;

  /// Mengambil profil pengguna dari Firestore, atau membuatnya jika belum ada.
  Future<UserModel> _getOrCreateFirestoreProfile(User firebaseUser) async {
    final firestore = _firestore;
    if (firestore == null) {
      return UserModel(
        uid: firebaseUser.uid,
        name: firebaseUser.displayName ?? 'User',
        email: firebaseUser.email ?? '',
      );
    }

    final userRef = firestore.collection('users').doc(firebaseUser.uid);

    final doc = await userRef.get();

    if (doc.exists) {
      final data = doc.data() ?? {};

      final profile = UserModel(
        uid: firebaseUser.uid,
        name: data['name'] ?? firebaseUser.displayName ?? 'User',
        email: data['email'] ?? firebaseUser.email ?? '',
        phone: data['phone'] ?? '',
        bio: data['bio'] ?? 'Productivity enthusiast & task master',
        avatarUrl: data['avatarUrl'] ?? 'https://i.pravatar.cc/150?img=3',
      );

      await userRef.set(profile.toMap(), SetOptions(merge: true));

      return profile;
    }

    final profile = UserModel(
      uid: firebaseUser.uid,
      name:
          firebaseUser.displayName ??
          firebaseUser.email?.split('@').first ??
          'User',
      email: firebaseUser.email ?? '',
    );

    await userRef.set({
      ...profile.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    return profile;
  }

  /// Konstruktor yang langsung memuat sesi login pengguna saat aplikasi dimulai.
  AuthProvider() {
    _loadUserSession();
  }

  /// Memuat sesi pengguna Firebase yang masih aktif saat aplikasi dibuka.
  Future<void> _loadUserSession() async {
    try {
      final currentUser = _auth?.currentUser;

      // Jika pengguna login melalui Firebase
      if (currentUser != null) {
        _user = await _getOrCreateFirestoreProfile(currentUser);
        await _saveUserSession(_user!);
        _token = await currentUser.getIdToken();
      }
    } catch (e) {
      debugPrint('Error loading user session: $e');
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  /// Menyimpan data profil pengguna ke SharedPreferences lokal.
  Future<void> _saveUserSession(UserModel user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_user_profile', user.toJson());
    } catch (e) {
      debugPrint('Error saving user session: $e');
    }
  }

  /// Melakukan login pengguna menggunakan email dan password melalui Firebase Auth.
  Future<bool> login(String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      _errorMessage = 'Email dan password tidak boleh kosong';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final auth = _auth;
      if (auth == null) {
        _errorMessage = 'Firebase belum terinisialisasi';
        return false;
      }

      final credential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final firebaseUser = credential.user;

      if (firebaseUser != null) {
        _user = await _getOrCreateFirestoreProfile(firebaseUser);

        await _saveUserSession(_user!);
        _token = await firebaseUser.getIdToken();

        _isLoading = false;
        notifyListeners();
        return true;
      }

      _errorMessage = 'Login gagal';
      return false;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          _errorMessage =
              'Akun belum terdaftar. Silakan daftar terlebih dahulu.';
          break;
        case 'wrong-password':
        case 'invalid-credential':
          _errorMessage = 'Email atau password salah';
          break;
        case 'invalid-email':
          _errorMessage = 'Format email tidak valid';
          break;
        case 'too-many-requests':
          _errorMessage = 'Terlalu banyak percobaan login, coba lagi nanti';
          break;
        case 'network-request-failed':
          _errorMessage =
              'Gagal terhubung ke jaringan. Periksa koneksi internet Anda.';
          break;
        default:
          _errorMessage = e.message ?? 'Login gagal';
      }
      return false;
    } catch (e) {
      _errorMessage = 'Terjadi kesalahan: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Mendaftarkan akun pengguna baru di Firebase Auth dan menyimpan profilnya ke Firestore.
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    if (name.trim().isEmpty) {
      _errorMessage = 'Nama lengkap harus diisi';
      notifyListeners();
      return false;
    }
    if (email.trim().isEmpty || !email.contains('@')) {
      _errorMessage = 'Format email tidak valid';
      notifyListeners();
      return false;
    }
    if (password.length < 6) {
      _errorMessage = 'Password minimal 6 karakter';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final auth = _auth;
      if (auth == null) {
        _errorMessage = 'Firebase belum terinisialisasi';
        return false;
      }

      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      final firebaseUser = credential.user;
      if (firebaseUser != null) {
        await firebaseUser.updateDisplayName(name.trim());

        _user = UserModel(
          uid: firebaseUser.uid,
          name: name.trim(),
          email: email.trim(),
        );

        // Simpan profil pengguna ke Firestore
        final firestore = _firestore;
        if (firestore != null) {
          await firestore.collection('users').doc(firebaseUser.uid).set({
            ..._user!.toMap(),
            'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }

        await _saveUserSession(_user!);
        _token = await firebaseUser.getIdToken();

        _isLoading = false;
        notifyListeners();
        return true;
      }

      _errorMessage = 'Pendaftaran gagal';
      return false;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          _errorMessage = 'Email sudah terdaftar. Silakan login.';
          break;
        case 'invalid-email':
          _errorMessage = 'Format email tidak valid';
          break;
        case 'weak-password':
          _errorMessage = 'Password terlalu lemah (minimal 6 karakter)';
          break;
        case 'network-request-failed':
          _errorMessage = 'Gagal terhubung ke jaringan';
          break;
        default:
          _errorMessage = e.message ?? 'Pendaftaran gagal';
      }
      return false;
    } catch (e) {
      _errorMessage = 'Terjadi kesalahan: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Update profil user yang tersinkronisasi dan disimpan lokal

  // Update profil user yang tersinkronisasi dan disimpan lokal
  /// Memperbarui data profil pengguna di lokal, Firebase Auth, dan Firestore.
  Future<bool> updateProfile({
    required String name,
    required String email,
    String? phone,
    String? bio,
    String? avatarUrl,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final currentUser = _auth?.currentUser;
      final trimmedEmail = email.trim();

      if (currentUser != null &&
          trimmedEmail.isNotEmpty &&
          trimmedEmail != (currentUser.email ?? '')) {
        await currentUser.verifyBeforeUpdateEmail(trimmedEmail);
      }

      _user = UserModel(
        uid: currentUser?.uid ?? _user?.uid,
        name: name.trim(),
        email: currentUser != null ? (currentUser.email ?? trimmedEmail) : trimmedEmail,
        phone: (phone ?? _user?.phone ?? '').trim(),
        bio: (bio ?? _user?.bio ?? '').trim(),
        avatarUrl:
            avatarUrl ?? _user?.avatarUrl ?? 'https://i.pravatar.cc/150?img=3',
      );

      await _saveUserSession(_user!);

      // Update Firebase dan Firestore jika pengguna login menggunakan Firebase
      if (currentUser != null) {
        await currentUser.updateDisplayName(name.trim());

        final firestore = _firestore;
        if (firestore != null) {
          await firestore
              .collection('users')
              .doc(currentUser.uid)
              .set(_user!.toMap(), SetOptions(merge: true));
        }
      }

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Gagal menyimpan profil: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Mengirim email tautan reset password melalui Firebase Auth.
  Future<bool> resetPassword(String email) async {
    if (email.trim().isEmpty) {
      _errorMessage = 'Masukkan email untuk reset password';
      notifyListeners();
      return false;
    }

    try {
      final auth = _auth;
      if (auth == null) {
        _errorMessage = 'Firebase belum terinisialisasi';
        notifyListeners();
        return false;
      }
      await auth.sendPasswordResetEmail(email: email.trim());
      return true;
    } catch (e) {
      _errorMessage = 'Gagal mengirim email reset: $e';
      notifyListeners();
      return false;
    }
  }

  /// Mengeluarkan pengguna dari Firebase Auth dan menghapus sesi profil lokal.
  Future<void> logout() async {
    try {
      await _auth?.signOut();
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_user_profile');

    _user = null;
    _token = null;
    _errorMessage = null;
    notifyListeners();
  }

  /// Menghapus pesan error autentikasi yang sedang ditampilkan.
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
