import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'model_photo.dart';
import 'supabase_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SupabaseService _supabaseService = SupabaseService();
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _searchController = TextEditingController();
  List<PhotoModel> _photos = [];
  List<PhotoModel> _filteredPhotos = [];
  bool _isLoading = false;
  bool _isUploading = false;
  String _selectedFilter = 'Todos';

  final List<String> _filters = ['Todos', 'Hoy', 'Esta semana', 'Este mes'];

  @override
  void initState() {
    super.initState();
    _loadPhotos();
    _searchController.addListener(_applyFilters);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPhotos() async {
    setState(() => _isLoading = true);
    try {
      final photos = await _supabaseService.getPhotos();
      setState(() {
        _photos = photos;
        _filteredPhotos = photos;
      });
      _applyFilters();
    } catch (e) {
      _showSnackBar('Error al cargar fotos: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _applyFilters() {
    final query = _searchController.text.toLowerCase();
    final now = DateTime.now();

    setState(() {
      _filteredPhotos = _photos.where((photo) {
        // Filtro por descripción
        final matchesSearch = query.isEmpty ||
            (photo.description?.toLowerCase().contains(query) ?? false);

        // Filtro por fecha
        bool matchesDate = true;
        if (_selectedFilter == 'Hoy') {
          matchesDate = photo.createdAt.year == now.year &&
              photo.createdAt.month == now.month &&
              photo.createdAt.day == now.day;
        } else if (_selectedFilter == 'Esta semana') {
          final weekAgo = now.subtract(const Duration(days: 7));
          matchesDate = photo.createdAt.isAfter(weekAgo);
        } else if (_selectedFilter == 'Este mes') {
          matchesDate = photo.createdAt.year == now.year &&
              photo.createdAt.month == now.month;
        }

        return matchesSearch && matchesDate;
      }).toList();
    });
  }

  Future<void> _takePhoto() async {
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
      if (!status.isGranted) {
        _showSnackBar('Permiso de cámara denegado', isError: true);
        return;
      }
    }
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 100,
        requestFullMetadata: true,
      );
      if (photo != null) {
        await _uploadPhoto(File(photo.path));
      }
    } catch (e) {
      _showSnackBar('Error al tomar foto: $e', isError: true);
    }
  }

  Future<void> _pickFromGallery() async {
    var status = await Permission.photos.status;
    if (status.isPermanentlyDenied) {
      _showSnackBar('Actívalo en Ajustes.', isError: true);
      await Future.delayed(const Duration(milliseconds: 500));
      await openAppSettings();
      return;
    }
    if (status.isDenied) {
      status = await Permission.photos.request();
    }
    if (!status.isGranted) {
      _showSnackBar('Permiso de galería necesario.', isError: true);
      return;
    }
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (photo != null) {
        await _uploadPhoto(File(photo.path));
      }
    } catch (e) {
      _showSnackBar('Error al seleccionar foto: $e', isError: true);
    }
  }

  Future<void> _uploadPhoto(File imageFile) async {
    final TextEditingController descriptionController = TextEditingController();
    final bool? shouldUpload = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Agregar Descripción'),
        content: TextField(
          controller: descriptionController,
          decoration: const InputDecoration(
            hintText: 'Descripción opcional',
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Subir'),
          ),
        ],
      ),
    );
    if (shouldUpload == true) {
      setState(() => _isUploading = true);
      try {
        await _supabaseService.uploadImage(
          imageFile,
          descriptionController.text.isEmpty ? null : descriptionController.text,
        );
        _showSnackBar('Foto subida exitosamente');
        await _loadPhotos();
      } catch (e) {
        _showSnackBar('Error al subir foto: $e', isError: true);
      } finally {
        setState(() => _isUploading = false);
      }
    }
  }

  Future<void> _deletePhoto(PhotoModel photo) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Foto'),
        content: const Text('¿Estás seguro?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await _supabaseService.deletePhoto(photo.id, photo.url);
        _showSnackBar('Foto eliminada');
        await _loadPhotos();
      } catch (e) {
        _showSnackBar('Error al eliminar foto: $e', isError: true);
      }
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Supabase Camera'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPhotos,
          ),
        ],
      ),
      body: Column(
        children: [
          // Barra de búsqueda
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar por descripción...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _applyFilters();
                        },
                      )
                    : null,
              ),
            ),
          ),

          // Filtros de fecha
          SizedBox(
            height: 40,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filters.length,
              itemBuilder: (context, index) {
                final filter = _filters[index];
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(filter),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() => _selectedFilter = filter);
                      _applyFilters();
                    },
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 8),

          // Botones camara y galeria
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: _isUploading ? null : _takePhoto,
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Cámara'),
                ),
                ElevatedButton.icon(
                  onPressed: _isUploading ? null : _pickFromGallery,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Galería'),
                ),
              ],
            ),
          ),

          if (_isUploading) const LinearProgressIndicator(),

          // Contador de resultados
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              '${_filteredPhotos.length} foto(s) encontrada(s)',
              style: const TextStyle(color: Colors.grey),
            ),
          ),

          // Lista de fotos
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredPhotos.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.photo_library_outlined, size: 64),
                            SizedBox(height: 16),
                            Text('No hay fotos', style: TextStyle(fontSize: 18)),
                          ],
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(8),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 0.75,
                        ),
                        itemCount: _filteredPhotos.length,
                        itemBuilder: (context, index) {
                          return _buildPhotoCard(_filteredPhotos[index]);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoCard(PhotoModel photo) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedNetworkImage(
            imageUrl: photo.url,
            fit: BoxFit.cover,
            placeholder: (context, url) =>
                const Center(child: CircularProgressIndicator()),
            errorWidget: (context, url, error) => const Icon(Icons.error),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black.withOpacity(0.7)],
              ),
            ),
          ),
          if (photo.description != null)
            Positioned(
              bottom: 40,
              left: 8,
              right: 8,
              child: Text(
                photo.description!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Positioned(
            bottom: 8,
            left: 8,
            child: Text(
              '${photo.createdAt.day}/${photo.createdAt.month}/${photo.createdAt.year}',
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              icon: const Icon(Icons.delete, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              onPressed: () => _deletePhoto(photo),
            ),
          ),
        ],
      ),
    );
  }
}