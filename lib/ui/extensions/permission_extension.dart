import 'dart:developer';

import 'package:alarmapp/ui/add_alarm_screen.dart';
import 'package:alarmapp/ui/home_screen.dart';
import 'package:battery_optimization_helper/battery_optimization_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/foreground_service/platform_initializer.dart';

extension PermissionExtension on WidgetRef {
  Future<bool> requestPlatformPermissions(BuildContext context) async {
    final platform = read(platformInitializerProvider).platformType;
    if (platform == PlatformType.ios) {
      return _requestIosPermissions(context);
    }

    final requestedPermission = await _requestNotificationPermission();

    return requestedPermission;
  }

  Future<bool> _requestIosPermissions(BuildContext context) async {
    PermissionStatus status = await Permission.notification.status;
    if (status.isGranted) return true;

    if (status.isDenied) {
      status = await Permission.notification.request();
    }
    if (status.isGranted) return true;

    if (status.isPermanentlyDenied) {
      if (!context.mounted) return false;
      final isConfirmed = await read(permissionProvider)
          .showPermissionGuideline(context);

      if (isConfirmed != true || !context.mounted) return false;

      await read(permissionProvider).showOpenSettingsPermission(context);
      status = await Permission.notification.status;

      return status.isGranted;
    }

    return false;
  }

  Future<bool> _requestNotificationPermission() async {
    final chackGranted = await Future.wait<bool>([
      Permission.scheduleExactAlarm.isGranted,
      Permission.notification.isGranted,
      Permission.systemAlertWindow.isGranted,
    ]);
    final isGranted = chackGranted.every((e) => e);

    if (isGranted) {
      await _requestBatteryOptimization();
      return true;
    }
    if (!context.mounted) return false;

    final isConfirmed = await read(permissionProvider)
        .showPermissionGuideline(context);

    if (isConfirmed != true) {
      return false;
    }

    final requestResults = await [
      Permission.scheduleExactAlarm,
      Permission.notification,
      Permission.systemAlertWindow,
    ].request();

    final isAllow = requestResults.values.every(
      (permission) => permission.isGranted,
    );

    if (isAllow) {
      await _requestBatteryOptimization();
      return true;
    }
    if (requestResults.values.any(
      (permission) => permission.isPermanentlyDenied,
    )) {
      await openAppSettings();
    }

    return false;
  }

  Future<void> _requestBatteryOptimization() async {
    try {
      final snapshot =
          await BatteryOptimizationHelper.getBatteryRestrictionSnapshot();

      if (!snapshot.isBatteryOptimizationEnabled &&
          !snapshot.isPowerSaveModeOn) {
        return;
      }
 
        final outcome =
            await BatteryOptimizationHelper.ensureOptimizationDisabledDetailed(
              openSettingsIfDirectRequestNotPossible: true,
            );
        final isOptimizationDisabled =
            outcome.isOptimizationDisabled ||
            outcome.status == OptimizationOutcomeStatus.disabledAfterPrompt ||
            outcome.status == OptimizationOutcomeStatus.alreadyDisabled ||
            outcome.status == OptimizationOutcomeStatus.settingsOpened;
        if (isOptimizationDisabled) return;
      

      if (snapshot.canOpenAutoStartSettings) {
        final openedOEM =
            await BatteryOptimizationHelper.openAutoStartSettings();

        if (openedOEM) {
          return;
        }
      }

   
      await BatteryOptimizationHelper.openBatteryOptimizationSettings();
    } catch (e) {
      log('Failed to add Battery Optimization $e');
    }
  }
}
