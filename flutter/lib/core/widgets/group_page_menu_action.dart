import 'package:flutter/material.dart';

class GroupPageMenuAction {
  const GroupPageMenuAction(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}
