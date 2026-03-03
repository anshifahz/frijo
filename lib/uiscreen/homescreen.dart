import 'package:flutter/material.dart';
import 'package:frijo/uiscreen/addvideo.dart';
import 'package:frijo/uiscreen/my_feed_screen.dart';
import 'package:frijo/api_service.dart';
import 'package:frijo/video_player_manager.dart';
import 'package:frijo/uiscreen/full_screen_video.dart';
import 'package:video_player/video_player.dart';
import 'dart:async';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _categories = [];
  List<dynamic> _feeds = [];
  List<dynamic> _banners = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasNextPage = false;
  int _currentPage = 1;
  dynamic _selectedCategoryId = "0.01";
  int? _currentlyPlayingId;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _fetchData();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _hasNextPage) {
      _fetchMoreData();
    }
  }

  Future<void> _fetchData() async {
    try {
      // Fetch both in parallel to reduce wait time
      final results = await Future.wait([
        _apiService.getCategories().catchError((e) {
          debugPrint('RESILIENCE: Category fetch failed, using defaults. $e');
          return [];
        }),
        _apiService
            .getHomeFeeds(categoryId: _selectedCategoryId, page: 1)
            .catchError((e) => throw e), // Let main catch handle feed failure
      ]);

      final List<dynamic> categoriesData = results[0] as List<dynamic>;
      final Map<String, dynamic> feedsData = results[1] as Map<String, dynamic>;

      if (mounted) {
        setState(() {
          final List<dynamic> consolidated = [];

          // Use API's dict if available, else use a hardcoded fallback if everything failed
          if (feedsData['category_dict'] != null &&
              (feedsData['category_dict'] as List).isNotEmpty) {
            consolidated.addAll(feedsData['category_dict']);
          } else if (categoriesData.isEmpty) {
            // Fallback safety for UI
            consolidated.addAll([
              {"id": "0.01", "title": "All Categories"},
              {"id": "0.0", "title": "Trending"},
              {"id": "0", "title": "Explore"},
            ]);
          }

          consolidated.addAll(categoriesData);

          _categories = consolidated;
          _feeds = feedsData['results'] ?? [];
          _banners = feedsData['banners'] ?? [];
          _hasNextPage = feedsData['next'] == true;
          _currentPage = 1;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("FetchData Error: $e");
      if (mounted) {
        setState(() => _isLoading = false);
        // Show a more helpful message
        String errorMsg = e.toString().contains("timeout")
            ? "Connection Timeout. Please check your internet."
            : "Failed to load content. Please try again.";

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            action: SnackBarAction(
              label: 'RETRY',
              onPressed: () {
                setState(() => _isLoading = true);
                _fetchData();
              },
            ),
          ),
        );
      }
    }
  }

  Future<void> _fetchMoreData() async {
    if (_isLoadingMore || !_hasNextPage) return;
    setState(() => _isLoadingMore = true);
    try {
      final nextPage = _currentPage + 1;
      final feedsData = await _apiService.getHomeFeeds(
        categoryId: _selectedCategoryId,
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _feeds.addAll(feedsData['results'] ?? []);
          _hasNextPage = feedsData['next'] == true;
          _currentPage = nextPage;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F0F),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFD32F2F)),
              )
            : RefreshIndicator(
                onRefresh: _fetchData,
                child: Column(
                  children: [
                    // Top App Bar
                    Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Hello Maria',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Welcome back to Section',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.5),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const MyFeedScreen(),
                                ),
                              );
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white24,
                                  width: 1,
                                ),
                              ),
                              child: const CircleAvatar(
                                radius: 20,
                                backgroundImage: NetworkImage(
                                  'https://i.ibb.co/wrzL7vr/Screenshot-2024-11-04-at-2-43-45-PM.png',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Categories Chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: _categories.asMap().entries.map((entry) {
                          final index = entry.key;
                          final cat = entry.value;
                          final isSelected = _selectedCategoryId == cat['id'];

                          return _buildCategoryChip(
                            cat['title'] ?? '',
                            isSelected: isSelected,
                            icon: (index == 0) ? Icons.explore_outlined : null,
                            onTap: () {
                              setState(() {
                                _selectedCategoryId = cat['id'];
                                _feeds = [];
                                _isLoading = true;
                              });
                              _fetchData();
                            },
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 16),

                    if (_banners.isNotEmpty) ...[
                      _buildBannersSection(),
                      const SizedBox(height: 16),
                    ],

                    // Scrollable Feed
                    Expanded(
                      child: Stack(
                        children: [
                          ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: _feeds.length + (_isLoadingMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == _feeds.length) {
                                return const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(16.0),
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              }
                              final feed = _feeds[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 24.0),
                                child: VideoFeedItem(
                                  feed: feed,
                                  isPlaying: _currentlyPlayingId == feed['id'],
                                  onPlay: () {
                                    setState(() {
                                      _currentlyPlayingId = feed['id'];
                                    });
                                  },
                                ),
                              );
                            },
                          ),

                          // FAB Overlay
                          Positioned(
                            bottom: 20,
                            right: 20,
                            child: FloatingActionButton(
                              backgroundColor: const Color(0xFFB71C1C),
                              shape: const CircleBorder(),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const AddVideoScreen(),
                                  ),
                                );
                              },
                              child: const Icon(Icons.add, size: 32),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildBannersSection() {
    return SizedBox(
      height: 160,
      child: PageView.builder(
        itemCount: _banners.length,
        itemBuilder: (context, index) {
          final banner = _banners[index];
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              image: DecorationImage(
                image: NetworkImage(banner['image'] ?? ""),
                fit: BoxFit.cover,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCategoryChip(
    String label, {
    bool isSelected = false,
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF431010) : Colors.transparent,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: isSelected ? Colors.transparent : Colors.white12,
            width: 1,
          ),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : Colors.white.withOpacity(0.6),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VideoFeedItem extends StatefulWidget {
  final dynamic feed;
  final bool isPlaying;
  final VoidCallback onPlay;

  const VideoFeedItem({
    super.key,
    required this.feed,
    required this.isPlaying,
    required this.onPlay,
  });

  @override
  State<VideoFeedItem> createState() => _VideoFeedItemState();
}

class _VideoFeedItemState extends State<VideoFeedItem> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _showControls = true;

  Timer? _debounceTimer;

  @override
  void didUpdateWidget(VideoFeedItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      _debounceTimer?.cancel();
      if (widget.isPlaying) {
        _debounceTimer = Timer(const Duration(milliseconds: 800), () {
          _initializeAndPlay();
        });
      } else {
        _disposeController();
      }
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    VideoPlayerManager().disposeCurrent();
    super.dispose();
  }

  Future<void> _initializeAndPlay() async {
    final videoUrl = widget.feed['video'];

    final controller = await VideoPlayerManager().getController(
      widget.feed['id'],
      videoUrl,
    );

    if (mounted && widget.isPlaying) {
      if (controller == null) {
        if (mounted) setState(() => _isInitialized = false);
        return;
      }

      setState(() {
        _controller = controller;
        _isInitialized = true;
      });

      _controller?.addListener(_videoListener);
      _controller?.play();
    }
  }

  void _videoListener() {
    if (mounted) setState(() {});
  }

  void _disposeController() {
    if (mounted) {
      _controller?.removeListener(_videoListener);
      VideoPlayerManager().disposeCurrent();
      setState(() {
        _isInitialized = false;
        _controller = null;
      });
    }
  }

  String _formatDuration(Duration duration) {
    return "${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.feed['user'] ?? {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipOval(
              child: Image.network(
                widget.feed['image'] ??
                    'https://i.ibb.co/wrzL7vr/Screenshot-2024-11-04-at-2-43-45-PM.png',
                width: 36,
                height: 36,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => Container(
                  width: 36,
                  height: 36,
                  color: const Color(0xFF222222),
                  child: const Icon(
                    Icons.person,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      user['name'] ?? 'Anagha Krishna',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Text(
                  '5 days ago',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: GestureDetector(
            onTap: widget.onPlay,
            child: AspectRatio(
              aspectRatio: (_isInitialized && _controller != null)
                  ? _controller!.value.aspectRatio
                  : 1.0, // Fallback to square if not loaded
              child: widget.isPlaying && _isInitialized
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        GestureDetector(
                          onTap: () {
                            setState(() => _showControls = !_showControls);
                          },
                          child: VideoPlayer(_controller!),
                        ),
                        if (_controller!.value.isBuffering)
                          const CircularProgressIndicator(color: Colors.white),
                        if (_showControls) _buildControls(),
                      ],
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        _buildThumbnail(),
                        if (widget.isPlaying && !_isInitialized)
                          ValueListenableBuilder<String>(
                            valueListenable: VideoPlayerManager().statusMessage,
                            builder: (context, msg, _) {
                              return Container(
                                color: Colors.black87,
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const CircularProgressIndicator(
                                        color: Colors.white,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        msg.isEmpty
                                            ? "Securing Hardware..."
                                            : msg,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        // Play Button Overlay - MATCHING IMAGE PRECISELY
                        if (!widget.isPlaying)
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.35),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withOpacity(0.4),
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 15),
        _buildExpandableDescription(),
        const SizedBox(height: 10),
      ],
    );
  }

  bool _isExpanded = false;

  Widget _buildExpandableDescription() {
    final text =
        widget.feed['description'] ??
        'Lorem ipsum dolor sit amet, consectetur adipiscing elit. ...';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: RichText(
        maxLines: _isExpanded ? null : 2,
        overflow: _isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
        text: TextSpan(
          style: TextStyle(
            color: Colors.white.withOpacity(0.6),
            fontSize: 13,
            height: 1.5,
          ),
          children: [
            TextSpan(text: text),
            if (text.length > 40)
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: () => setState(() => _isExpanded = !_isExpanded),
                  child: Text(
                    _isExpanded ? ' See Less' : ' ... See More',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnail() {
    return Image.network(
      widget.feed['image'],
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) =>
          Container(color: Colors.grey[900]),
    );
  }

  Widget _buildControls() {
    return Container(
      color: Colors.black26,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const SizedBox(),
          GestureDetector(
            onTap: () {
              setState(() {
                _controller!.value.isPlaying
                    ? _controller!.pause()
                    : _controller!.play();
              });
            },
            child: Icon(
              _controller!.value.isPlaying ? Icons.pause : Icons.play_arrow,
              color: Colors.white,
              size: 50,
            ),
          ),
          Column(
            children: [
              VideoProgressIndicator(_controller!, allowScrubbing: true),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: _controller!,
                      builder: (context, VideoPlayerValue value, child) {
                        return Text(
                          "${_formatDuration(value.position)} / ${_formatDuration(value.duration)}",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.fullscreen, color: Colors.white),
                      onPressed: () {
                        if (_controller != null) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  FullScreenVideo(controller: _controller!),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
