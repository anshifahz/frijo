import 'package:flutter/material.dart';
import 'package:frijo/api_service.dart';
import 'package:frijo/video_player_manager.dart';
import 'package:video_player/video_player.dart';
import 'package:frijo/uiscreen/full_screen_video.dart';
import 'dart:async';

class MyFeedScreen extends StatefulWidget {
  const MyFeedScreen({super.key});

  @override
  State<MyFeedScreen> createState() => _MyFeedScreenState();
}

class _MyFeedScreenState extends State<MyFeedScreen> {
  final ApiService _apiService = ApiService();
  List<dynamic> _feeds = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasNextPage = false;
  int _currentPage = 1;
  int? _currentlyPlayingId;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _fetchMyFeeds();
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
      _fetchMoreFeeds();
    }
  }

  Future<void> _fetchMyFeeds() async {
    try {
      final data = await _apiService.getMyFeeds(page: 1);
      if (mounted) {
        setState(() {
          _feeds = data['results'] ?? [];
          _hasNextPage = data['next'] == true;
          _currentPage = 1;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _fetchMoreFeeds() async {
    if (_isLoadingMore || !_hasNextPage) return;
    setState(() => _isLoadingMore = true);
    try {
      final nextPage = _currentPage + 1;
      final data = await _apiService.getMyFeeds(page: nextPage);
      if (mounted) {
        setState(() {
          _feeds.addAll(data['results'] ?? []);
          _hasNextPage = data['next'] == true;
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
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.keyboard_arrow_left,
            color: Colors.white,
            size: 30,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'My Feed',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFD32F2F)),
            )
          : _feeds.isEmpty
          ? const Center(
              child: Text(
                'No feeds found',
                style: TextStyle(color: Colors.white),
              ),
            )
          : RefreshIndicator(
              onRefresh: _fetchMyFeeds,
              color: const Color(0xFFD32F2F),
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                itemCount: _feeds.length + (_isLoadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _feeds.length) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16.0),
                        child: CircularProgressIndicator(
                          color: Color(0xFFD32F2F),
                        ),
                      ),
                    );
                  }
                  final feed = _feeds[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 24.0),
                    child: MyFeedVideoItem(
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
            ),
    );
  }
}

class MyFeedVideoItem extends StatefulWidget {
  final dynamic feed;
  final bool isPlaying;
  final VoidCallback onPlay;

  const MyFeedVideoItem({
    super.key,
    required this.feed,
    required this.isPlaying,
    required this.onPlay,
  });

  @override
  State<MyFeedVideoItem> createState() => _MyFeedVideoItemState();
}

class _MyFeedVideoItemState extends State<MyFeedVideoItem> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _showControls = true;
  Timer? _debounceTimer;

  @override
  void didUpdateWidget(MyFeedVideoItem oldWidget) {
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
        _showControls = true;
      });
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller?.removeListener(_videoListener);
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

  String _formatDuration(Duration duration) {
    return "${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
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
                const Text(
                  'Maria',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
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
                  : 1.0,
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
                        if (!widget.isPlaying)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withOpacity(0.5),
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 34,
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
    final text = widget.feed['description'] ?? 'Lorem ipsum dolor sit amet...';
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
              VideoProgressIndicator(
                _controller!,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFFD32F2F),
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white10,
                ),
              ),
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
