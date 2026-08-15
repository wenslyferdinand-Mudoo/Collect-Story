import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../models/media_details_model.dart';
import '../providers/media_details_provider.dart';
import '../providers/media_insights_provider.dart';
import '../providers/viewing_history_provider.dart';
import '../widgets/details/media_details_sections.dart';

class MediaDetailsScreen extends ConsumerStatefulWidget {
  const MediaDetailsScreen({
    super.key,
    required this.contentId,
    required this.contentType,
  });

  final String contentId;
  final String contentType;

  @override
  ConsumerState<MediaDetailsScreen> createState() => _MediaDetailsScreenState();
}

class _MediaDetailsScreenState extends ConsumerState<MediaDetailsScreen> {
  late final String _key = '${widget.contentId}:${widget.contentType}';

  bool _isQuizEligible(MediaDetailsModel media) {
    final year = media.releaseYear;
    return year != null && year >= 2010;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(mediaDetailsProvider(_key).notifier).load();
      ref.read(viewingHistoryProvider(_key).notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final mediaAsync = ref.watch(mediaDetailsProvider(_key));
    final viewingHistory = ref.watch(viewingHistoryProvider(_key));

    return mediaAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      ),
      error: (e, st) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(backgroundColor: AppColors.background),
        body: MediaError(
          message: e.toString(),
          onRetry: () => ref.read(mediaDetailsProvider(_key).notifier).load(),
        ),
      ),
      data: (media) {
        final insights = ref.read(mediaInsightsProvider).buildInsights(
              media: media,
              history: viewingHistory.entries,
            );
        return Scaffold(
          backgroundColor: AppColors.background,
          body: CustomScrollView(
            slivers: [
              MediaDetailsAppBar(media: media),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MediaDetailsHeader(media: media),
                      const SizedBox(height: 20),
                      MediaDetailsActions(keyString: _key, media: media),
                      const SizedBox(height: 24),
                      if (media.overview != null && media.overview!.isNotEmpty) ...[
                        MediaDetailsOverview(overview: media.overview!),
                        const SizedBox(height: 24),
                      ],
                      if (media.content.cast.isNotEmpty) ...[
                        MediaDetailsCast(cast: media.content.cast),
                        const SizedBox(height: 24),
                      ],
                      if (media.content.hasVideos) ...[
                        MediaDetailsTrailers(videos: media.content.videosByCategory),
                        const SizedBox(height: 24),
                      ],
                      if (media.content.similar.isNotEmpty) ...[
                        MediaDetailsRecommendations(
                          similar: media.content.similar,
                        ),
                        const SizedBox(height: 24),
                      ],
                      MediaDetailsInsights(insights: insights),
                      const SizedBox(height: 24),
                      MediaDetailsExperience(viewingHistory: viewingHistory),
                      const SizedBox(height: 24),
                      MediaDetailsTimeline(viewingHistory: viewingHistory),
                      const SizedBox(height: 24),
                      if (_isQuizEligible(media)) ...[
                        MediaDetailsQuiz(
                          contentId: media.id,
                          contentType: media.type,
                          title: media.title,
                          releaseYear: media.releaseYear,
                        ),
                        const SizedBox(height: 24),
                      ],
                      MediaDetailsHistory(keyString: _key),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
