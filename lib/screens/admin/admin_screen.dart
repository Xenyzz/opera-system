import 'package:flutter/material.dart';
import '../role_home_screen.dart';
import '../../models/user.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key, required this.user});
  final User user;
  @override
  Widget build(BuildContext context) => RoleHomeScreen(user: user);
}
