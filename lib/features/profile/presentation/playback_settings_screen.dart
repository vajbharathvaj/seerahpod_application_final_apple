import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../auth/presentation/auth_providers.dart';
import 'playback_settings_providers.dart';

class PlaybackSettingsScreen extends ConsumerStatefulWidget {
  const PlaybackSettingsScreen({super.key});

  @override
  ConsumerState<PlaybackSettingsScreen> createState() =>
      _PlaybackSettingsScreenState();
}

class _PlaybackSettingsScreenState
    extends ConsumerState<PlaybackSettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(playbackSettingsControllerProvider);
      final token = ref.read(authControllerProvider).accessToken;
      if (!state.isLoaded && token != null && token.isNotEmpty) {
        ref
            .read(playbackSettingsControllerProvider.notifier)
            .syncFromBackend(accessToken: token);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playbackSettingsControllerProvider);
    final controller = ref.read(playbackSettingsControllerProvider.notifier);
    final settings = state.settings;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: const Text('Playback Settings'),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                _ToggleRow(
                  title: 'Auto play next',
                  description:
                      'Continue to the next track when current track finishes.',
                  value: settings.autoPlayNext,
                  enabled: !state.isLoading,
                  onChanged: (val) => controller.updateAutoPlayNext(val),
                ),
                _ToggleRow(
                  title: 'Background play',
                  description:
                      'Keep audio playing when app goes to background.',
                  value: settings.backgroundPlayEnabled,
                  enabled: !state.isLoading,
                  onChanged: (val) =>
                      controller.updateBackgroundPlayEnabled(val),
                ),
                _ToggleRow(
                      title: 'Download using Wi-Fi only',
                      description:
                          'When enabled, downloads are restricted to Wi-Fi.',
                  value: settings.downloadOverWifiOnly,
                  enabled: !state.isLoading,
                  onChanged: (val) =>
                      controller.updateDownloadOverWifiOnly(val),
                ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      state.error!,
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 12,
                        color: const Color(0xFFD07C7C),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String title;
  final String description;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.title,
    required this.description,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withOpacity(0.03),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: enabled ? onChanged : null,
        activeColor: AppColors.glowGreen,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text(
          title,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Text(
          description,
          style: AppTextStyles.subtitle.copyWith(fontSize: 12),
        ),
      ),
    );
  }
}

class _BackgroundLayers extends StatelessWidget {
  const _BackgroundLayers();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.backgroundTop,
            AppColors.backgroundMid,
            AppColors.backgroundBottom,
          ],
        ),
      ),
    );
  }
}
