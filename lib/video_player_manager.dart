import 'dart:io';
import 'package:video_player/video_player.dart';
import 'package:flutter/foundation.dart';

enum HardwareState { idle, resetting, initializing, playing, error }

class VideoPlayerManager {
  static final VideoPlayerManager _instance = VideoPlayerManager._internal();
  factory VideoPlayerManager() => _instance;
  VideoPlayerManager._internal();

  VideoPlayerController? _activeController;
  dynamic _activeFeedId;
  dynamic _pendingFeedId;

  final ValueNotifier<HardwareState> state = ValueNotifier(HardwareState.idle);
  final ValueNotifier<String> statusMessage = ValueNotifier("");

  void lockPlayback() {
    _pendingFeedId = null;
    forceCleanup();
  }

  void unlockPlayback() {
    state.value = HardwareState.idle;
  }

  Future<VideoPlayerController?> getController(
    dynamic feedId,
    String url,
  ) async {
    _pendingFeedId = feedId;

    // 1. Wait if already resetting
    if (state.value == HardwareState.resetting) {
      statusMessage.value = "Hardware cooling down...";
      await Future.delayed(const Duration(seconds: 4));
    }

    if (_pendingFeedId != feedId) return null;

    // 2. Detect HD and apply MAXIMUM safety
    bool isHD =
        url.toLowerCase().contains("hd") || url.toLowerCase().contains("720");

    // Perform a AGGRESSIVE hardware purge if switching videos
    if (_activeFeedId != feedId) {
      state.value = HardwareState.resetting;
      statusMessage.value = "Flushing Decoders...";
      await _hardReset();

      // Responsive silence - increased for MediaTek stability
      int silenceTime = isHD ? 7 : 4;
      await Future.delayed(Duration(seconds: silenceTime));
    }

    if (_pendingFeedId != feedId) return null;

    // 3. Initialization
    state.value = HardwareState.initializing;
    statusMessage.value = "Calibrating Hardware...";

    for (int i = 0; i < 3; i++) {
      if (_pendingFeedId != feedId) break;

      try {
        final controller = VideoPlayerController.networkUrl(
          Uri.parse(url.trim()),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );

        // EXTRA memory allocation window for budget H/W
        int initWait = isHD ? 6 : 3;
        await Future.delayed(Duration(seconds: initWait));

        if (_pendingFeedId != feedId) {
          await controller.dispose();
          return null;
        }

        await controller.initialize();

        if (_pendingFeedId != feedId || controller.value.hasError) {
          await controller.dispose();
          continue;
        }

        // Final safety check
        if (_pendingFeedId != feedId) {
          await controller.dispose();
          return null;
        }

        // Success
        state.value = HardwareState.playing;
        statusMessage.value = "";
        _activeController = controller;
        _activeFeedId = feedId;
        return controller;
      } catch (e) {
        debugPrint("Init Fail: $e");
        statusMessage.value = "Codec Recovery in Progress...";
        await _hardReset();
        await Future.delayed(Duration(seconds: 6 * (i + 1)));
      }
    }

    state.value = HardwareState.error;
    statusMessage.value = "Hardware Busy. Please scroll/tap again.";
    return null;
  }

  Future<VideoPlayerController?> getFileController(
    dynamic id,
    File file,
  ) async {
    _pendingFeedId = id;
    state.value = HardwareState.resetting;
    statusMessage.value = "Calibrating Decoder...";
    await _hardReset();
    await Future.delayed(const Duration(seconds: 6));

    state.value = HardwareState.initializing;
    statusMessage.value = "Starting Preview...";
    final controller = VideoPlayerController.file(file);
    await Future.delayed(const Duration(seconds: 4));
    await controller.initialize();

    _activeController = controller;
    _activeFeedId = id;
    state.value = HardwareState.playing;
    statusMessage.value = "";
    return controller;
  }

  Future<void> disposeCurrent() async {
    _pendingFeedId = null;
    await _hardReset();
  }

  Future<void> forceCleanup() async {
    _pendingFeedId = null;
    await _hardReset();
  }

  Future<void> _hardReset() async {
    final controller = _activeController;
    _activeController = null;
    _activeFeedId = null;

    if (controller != null) {
      try {
        if (controller.value.isPlaying) {
          await controller.pause();
          // Extended wait for A/V clock to sync-pause (Critical for budget chipsets)
          await Future.delayed(const Duration(seconds: 2));
        }
        await controller.dispose();
      } catch (_) {}
    }
    // Deep silence: Allow OS to fully release Hardware Display Surfaces and Decoders
    await Future.delayed(const Duration(seconds: 5));
  }
}
