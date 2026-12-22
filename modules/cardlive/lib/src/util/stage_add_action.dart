import 'package:flutter/material.dart';
import '../monster_catalog.dart';
import '../stage/stage_controller.dart';
import '../stage/stage_venue_layout.dart';

bool addMonsterToStage(
  BuildContext context,
  StageController controller,
  LiveMonster monster,
) {
  try {
    controller.add(monster);
    return true;
  } on StageFullException {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(StageVenueLayout.fullMessage)));
    return false;
  }
}
