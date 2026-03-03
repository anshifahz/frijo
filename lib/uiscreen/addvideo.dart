import 'dart:io';
import 'package:flutter/material.dart';
import 'package:frijo/api_service.dart';
import 'package:frijo/video_player_manager.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

class AddVideoScreen extends StatefulWidget {
  const AddVideoScreen({super.key});

  @override
  State<AddVideoScreen> createState() => _AddVideoScreenState();
}

class _AddVideoScreenState extends State<AddVideoScreen> {
  final ApiService _apiService = ApiService();
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _descController = TextEditingController();

  File? _videoFile;
  File? _thumbnailFile;
  List<dynamic> _availableCategories = [];
  final List<dynamic> _selectedCategoryIds = [];
  VideoPlayerController? _videoController;

  bool _isUploading = false;
  bool _isPicking = false;
  bool _isAnalyzing = false;
  double _uploadProgress = 0;

  @override
  void initState() {
    super.initState();
    VideoPlayerManager().lockPlayback();
    _fetchCategories();
  }

  Future<void> _fetchCategories() async {
    try {
      final cats = await _apiService.getCategories();
      setState(() => _availableCategories = cats);
    } catch (e) {
      debugPrint("Error fetching categories: $e");
    }
  }

  Future<void> _pickVideo() async {
    if (_isPicking) return;
    setState(() {
      _isPicking = true;
      _isAnalyzing = true;
    });

    try {
      final XFile? video = await _picker.pickVideo(source: ImageSource.gallery);
      if (video == null) {
        setState(() {
          _isPicking = false;
          _isAnalyzing = false;
        });
        return;
      }

      if (!video.path.toLowerCase().endsWith('.mp4')) {
        _showError('Only MP4 videos are allowed');
        setState(() {
          _isPicking = false;
          _isAnalyzing = false;
        });
        return;
      }

      final file = File(video.path);
      if (!await file.exists() || await file.length() == 0) {
        _showError('Video file is invalid or empty');
        setState(() {
          _isPicking = false;
          _isAnalyzing = false;
        });
        return;
      }

      setState(() {
        _videoFile = file;
        _isAnalyzing = true;
      });

      await VideoPlayerManager().forceCleanup();
      _videoController = null;

      try {
        final controller = await VideoPlayerManager().getFileController(
          'preview',
          file,
        );

        if (controller == null) {
          _showError('Video selected (Preview limited on this device)');
          setState(() {
            _isPicking = false;
            _isAnalyzing = false;
          });
          return;
        }

        if (controller.value.duration.inMinutes >= 5) {
          _showError('Video must be less than 5 minutes');
          await VideoPlayerManager().forceCleanup();
          setState(() {
            _videoFile = null;
            _videoController = null;
            _isPicking = false;
            _isAnalyzing = false;
          });
          return;
        }

        setState(() {
          _videoController = controller;
          _isPicking = false;
          _isAnalyzing = false;
        });
      } catch (e) {
        _showError('Video selected (Preview unavailable)');
        setState(() {
          _isPicking = false;
          _isAnalyzing = false;
        });
      }
    } catch (e) {
      _showError('Failed to pick video');
      setState(() {
        _isPicking = false;
        _isAnalyzing = false;
      });
    }
  }

  @override
  void dispose() {
    _descController.dispose();
    VideoPlayerManager().forceCleanup();
    VideoPlayerManager().unlockPlayback();
    super.dispose();
  }

  Future<void> _pickThumbnail() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() => _thumbnailFile = File(image.path));
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
    );
  }

  Future<void> _sharePost() async {
    if (_videoFile == null ||
        _thumbnailFile == null ||
        _descController.text.isEmpty ||
        _selectedCategoryIds.isEmpty) {
      _showError('All fields are mandatory');
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0;
    });

    try {
      await _apiService.addFeed(
        video: _videoFile!,
        image: _thumbnailFile!,
        desc: _descController.text,
        categories: _selectedCategoryIds,
        onProgress: (progress) {
          setState(() => _uploadProgress = progress);
        },
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Feed uploaded successfully!')),
        );
      }
    } catch (e) {
      if (mounted) _showError('Upload failed: $e');
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F0F),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Top Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white12),
                          ),
                          child: const Icon(
                            Icons.chevron_left,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Text(
                        'Add Feeds',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: _isUploading || _isAnalyzing
                            ? null
                            : _sharePost,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4A1010),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Share Post',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 20),

                        // Video Picker
                        GestureDetector(
                          onTap: _isAnalyzing ? null : _pickVideo,
                          child: _buildDashedContainer(
                            height: 240,
                            icon: Icons.video_call_outlined,
                            label: _videoFile == null
                                ? 'Select a video from Gallery'
                                : 'Video Selected',
                            file: _videoFile,
                            isVideo: true,
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Thumbnail Picker
                        GestureDetector(
                          onTap: _isAnalyzing ? null : _pickThumbnail,
                          child: _buildDashedContainer(
                            height: 120,
                            icon: Icons.image_outlined,
                            label: _thumbnailFile == null
                                ? 'Add a Thumbnail'
                                : 'Thumbnail Selected',
                            file: _thumbnailFile,
                            isVideo: false,
                          ),
                        ),

                        const SizedBox(height: 24),

                        const Text(
                          'Add Description',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1A1A),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: TextField(
                            controller: _descController,
                            maxLines: 4,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 13,
                              height: 1.5,
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'Lorem ipsum dolor sit amet, consectetur. Congue nec lectus eget...',
                              hintStyle: TextStyle(
                                color: Colors.white.withOpacity(0.2),
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.all(12),
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Categories This Project',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'View All',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.4),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _availableCategories.isEmpty
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(20.0),
                                  child: CircularProgressIndicator(
                                    color: Colors.red,
                                  ),
                                ),
                              )
                            : Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: _availableCategories.map((cat) {
                                  final id = cat['id'];
                                  final isSelected = _selectedCategoryIds
                                      .contains(id);
                                  return GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        if (isSelected) {
                                          _selectedCategoryIds.remove(id);
                                        } else {
                                          _selectedCategoryIds.add(id);
                                        }
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? const Color(0xFF4A1212)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(25),
                                        border: Border.all(
                                          color: isSelected
                                              ? Colors.transparent
                                              : Colors.white.withOpacity(0.1),
                                          width: 1,
                                        ),
                                      ),
                                      child: Text(
                                        cat['title'] ?? '',
                                        style: TextStyle(
                                          color: isSelected
                                              ? const Color(0xFFD32F2F)
                                              : Colors.white.withOpacity(0.5),
                                          fontSize: 12,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_isAnalyzing) _buildLoadingOverlay('Processing Hardware...'),
            if (_isUploading)
              _buildLoadingOverlay(
                'Uploading ${(_uploadProgress * 100).toInt()}%',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingOverlay(String message) {
    return Container(
      color: Colors.black87,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Colors.red),
            const SizedBox(height: 20),
            Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashedContainer({
    required double height,
    required IconData icon,
    required String label,
    File? file,
    bool isVideo = false,
  }) {
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(20),
        image: (!isVideo && file != null)
            ? DecorationImage(image: FileImage(file), fit: BoxFit.cover)
            : null,
      ),
      child: CustomPaint(
        painter: DashPainter(color: Colors.white.withOpacity(0.08)),
        child: Center(
          child:
              (isVideo &&
                  _videoController != null &&
                  _videoController!.value.isInitialized)
              ? AspectRatio(
                  aspectRatio: _videoController!.value.aspectRatio,
                  child: VideoPlayer(_videoController!),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isVideo && file != null)
                      const Icon(
                        Icons.check_circle_outline,
                        color: Colors.green,
                        size: 48,
                      )
                    else ...[
                      if (isVideo)
                        _buildCustomVideoIcon()
                      else
                        Icon(
                          icon,
                          color: Colors.white.withOpacity(0.6),
                          size: 40,
                        ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCustomVideoIcon() {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white24, width: 2),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
          Positioned(
            top: 5,
            right: 5,
            child: Icon(
              Icons.arrow_upward_rounded,
              color: Colors.white.withOpacity(0.8),
              size: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class DashPainter extends CustomPainter {
  final Color color;
  DashPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    var path = Path();
    path.addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        const Radius.circular(16),
      ),
    );

    double dashWidth = 10;
    double dashSpace = 6;
    double distance = 0;

    for (var i in path.computeMetrics()) {
      while (distance < i.length) {
        canvas.drawPath(i.extractPath(distance, distance + dashWidth), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
