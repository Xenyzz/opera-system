import 'package:flutter/material.dart';

import '../../models/user.dart';
import '../production_screen.dart';

class KitchenScreen extends StatelessWidget {
  const KitchenScreen({super.key, required this.user});
  final User user;
  @override
  Widget build(BuildContext context) => ProductionScreen(user: user);
}
