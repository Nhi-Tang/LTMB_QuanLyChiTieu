import 'package:flutter/material.dart';
import '../../../backend/models/user_model.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_language.dart';
import '../mousey_avatar.dart';

/// Bìa sổ: ảnh đại diện và tên người dùng
class ProfileCoverCard extends StatelessWidget {
  final UserModel user;
  final String avatarKey;
  final VoidCallback onTap;

  const ProfileCoverCard({super.key, required this.user, required this.avatarKey, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = context.tUserName(user.name);
    return Material(
      color: AppColors.cover,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Gáy sổ
              Container(width: 14, color: AppColors.coverSpine),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Row(
                    children: [
                      buildUserAvatar(avatarKey: avatarKey, userName: name, size: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
