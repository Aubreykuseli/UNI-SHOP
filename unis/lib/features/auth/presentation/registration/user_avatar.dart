import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/theme/tokens.dart';
import '../../data/profile_repository.dart';
import '../../../../core/ui/net_image.dart';

/// "Chikondi Banda" -> "CB", "Chikondi" -> "C". Empty names give "?".
String initialsOf(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  String first(String w) => String.fromCharCode(w.runes.first).toUpperCase();
  return parts.length == 1 ? first(parts.first) : first(parts.first) + first(parts[1]);
}

/// Colours for initials circles. All have enough contrast with white text.
const _tints = <Color>[Color(0xFF2F6FB5), Color(0xFF7A3FB0), Color(0xFFC2410C), Color(0xFF0F766E), Color(0xFFB4235A), Color(0xFF4F46E5)];

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.name, this.path, this.bytes, this.size = 72, this.tinted = false});

  final String? name;
  final String? path;
  final Uint8List? bytes;
  final double size;

  /// Initials sit on a colour picked from the name (the same name always gets the same colour) instead of the
  /// plain surface. Used where many avatars sit together.
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final url = locator<ProfileRepository>().avatarUrl(path);
    final initial = initialsOf(name);

    Widget fallback() {
      if (tinted) {
        final bg = _tints[(name ?? '').runes.fold<int>(0, (a, b) => a + b) % _tints.length];
        return Container(
          color: bg,
          alignment: Alignment.center,
          child: Text(initial, style: context.text.labelLarge?.copyWith(fontSize: size * (initial.length > 1 ? 0.36 : 0.42), color: Colors.white, height: 1)),
        );
      }
      return Container(
        color: p.surfaceAlt,
        alignment: Alignment.center,
        child: Text(initial, style: context.text.headlineSmall?.copyWith(fontSize: size * (initial.length > 1 ? 0.36 : 0.42), color: p.primary)),
      );
    }

    return Semantics(
      label: 'Profile photo of ${name ?? 'user'}',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size / 2),
        child: SizedBox(
          width: size,
          height: size,
          child: bytes != null
              ? Image.memory(bytes!, fit: BoxFit.cover)
              : url != null
                  ? NetImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: p.surfaceAlt),
                      errorWidget: (_, __, ___) => fallback(),
                    )
                  : fallback(),
        ),
      ),
    );
  }
}
