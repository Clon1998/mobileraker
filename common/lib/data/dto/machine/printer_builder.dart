/*
 * Copyright (c) 2024-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/beacon.dart';
import 'package:common/data/dto/machine/bed_mesh/bed_mesh.dart';
import 'package:common/data/dto/machine/filament_sensors/filament_sensor.dart';
import 'package:common/data/dto/machine/gcode_macro.dart';
import 'package:common/data/dto/machine/mmu/happy_hare/hh_machine_status.dart';
import 'package:common/data/dto/machine/mmu/happy_hare/hh_mmu_status.dart';
import 'package:common/data/dto/machine/pins/pin.dart';
import 'package:common/data/dto/machine/print_stats.dart';
import 'package:common/data/dto/machine/print_task_config.dart';
import 'package:common/data/dto/machine/screws_tilt_adjust/screws_tilt_adjust.dart';
import 'package:common/data/dto/machine/z_thermal_adjust.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/util/extensions/string_extension.dart';
import 'package:common/util/logger.dart';

import '../config/config_file.dart';
import '../config/config_file_object_identifiers_enum.dart';
import '../files/gcode_file.dart';
import 'bed_screw.dart';
import 'display_status.dart';
import 'exclude_object.dart';
import 'fans/named_fan.dart';
import 'fans/print_fan.dart';
import 'firmware_retraction.dart';
import 'gcode_move.dart';
import 'heaters/extruder.dart';
import 'heaters/generic_heater.dart';
import 'heaters/heater_bed.dart';
import 'leds/led.dart';
import 'manual_probe.dart';
import 'motion_report.dart';
import 'printer.dart';
import 'temperature_sensor.dart';
import 'toolhead.dart';
import 'virtual_sd_card.dart';

final Map<ConfigFileObjectIdentifiers, Function?> _partialUpdateMethodMappings = {
  ConfigFileObjectIdentifiers.beacon: PrinterBuilder._updateBeacon,
  ConfigFileObjectIdentifiers.bed_mesh: PrinterBuilder._updateBedMesh,
  ConfigFileObjectIdentifiers.bed_screws: PrinterBuilder._updateBedScrew,
  ConfigFileObjectIdentifiers.configfile: PrinterBuilder._updateConfigFile,
  ConfigFileObjectIdentifiers.controller_fan: PrinterBuilder._updateNamedFan,
  ConfigFileObjectIdentifiers.display_status: PrinterBuilder._updateDisplayStatus,
  ConfigFileObjectIdentifiers.dotstar: PrinterBuilder._updateLed,
  ConfigFileObjectIdentifiers.exclude_object: PrinterBuilder._updateExcludeObject,
  ConfigFileObjectIdentifiers.extruder: PrinterBuilder._updateExtruder,
  ConfigFileObjectIdentifiers.fan: PrinterBuilder._updatePrintFan,
  ConfigFileObjectIdentifiers.fan_generic: PrinterBuilder._updateNamedFan,
  ConfigFileObjectIdentifiers.filament_motion_sensor: PrinterBuilder._updateFilamentSensor,
  ConfigFileObjectIdentifiers.filament_switch_sensor: PrinterBuilder._updateFilamentSensor,
  ConfigFileObjectIdentifiers.firmware_retraction: PrinterBuilder._updateFirmwareRetraction,
  ConfigFileObjectIdentifiers.gcode_macro: PrinterBuilder._updateGcodeMacro,
  ConfigFileObjectIdentifiers.gcode_move: PrinterBuilder._updateGCodeMove,
  ConfigFileObjectIdentifiers.heater_bed: PrinterBuilder._updateHeaterBed,
  ConfigFileObjectIdentifiers.heater_fan: PrinterBuilder._updateNamedFan,
  ConfigFileObjectIdentifiers.heater_generic: PrinterBuilder._updateGenericHeater,
  ConfigFileObjectIdentifiers.led: PrinterBuilder._updateLed,
  ConfigFileObjectIdentifiers.manual_probe: PrinterBuilder._updateManualProbe,
  ConfigFileObjectIdentifiers.mmu: PrinterBuilder._updateMmu,
  ConfigFileObjectIdentifiers.mmu_machine: PrinterBuilder._updateMmuMachine,
  ConfigFileObjectIdentifiers.motion_report: PrinterBuilder._updateMotionReport,
  ConfigFileObjectIdentifiers.neopixel: PrinterBuilder._updateLed,
  ConfigFileObjectIdentifiers.output_pin: PrinterBuilder._updatePin,
  ConfigFileObjectIdentifiers.pca9533: PrinterBuilder._updateLed,
  ConfigFileObjectIdentifiers.pca9632: PrinterBuilder._updateLed,
  ConfigFileObjectIdentifiers.print_stats: PrinterBuilder._updatePrintStat,
  ConfigFileObjectIdentifiers.print_task_config: PrinterBuilder._updatePrintTaskConfig,
  ConfigFileObjectIdentifiers.pwm_tool: PrinterBuilder._updatePin,
  ConfigFileObjectIdentifiers.screws_tilt_adjust: PrinterBuilder._updateScrewsTiltAdjust,
  ConfigFileObjectIdentifiers.temperature_fan: PrinterBuilder._updateNamedFan,
  ConfigFileObjectIdentifiers.temperature_sensor: PrinterBuilder._updateTemperatureSensor,
  ConfigFileObjectIdentifiers.toolhead: PrinterBuilder._updateToolhead,
  ConfigFileObjectIdentifiers.virtual_sdcard: PrinterBuilder._updateVirtualSd,
  ConfigFileObjectIdentifiers.z_thermal_adjust: PrinterBuilder._updateZThermalAdjust,
};

typedef _SingleObjectUpdate = PrinterBuilder Function(Map<String, dynamic>, PrinterBuilder);
typedef _MultiObjectUpdate = PrinterBuilder Function(String, Map<String, dynamic>, PrinterBuilder);
typedef _MultiObjectWithIdentifierUpdate = PrinterBuilder Function(
    ConfigFileObjectIdentifiers, String, Map<String, dynamic>, PrinterBuilder);

class PrinterBuilder {
  PrinterBuilder();

  factory PrinterBuilder.preview() {
    var toolhead = const Toolhead();
    var gCodeMove = const GCodeMove();
    var print = const PrintStats();
    var configFile = ConfigFile();

    return PrinterBuilder()
      ..toolhead = toolhead
      ..gCodeMove = gCodeMove
      ..print = print
      ..configFile = configFile;
  }

  PrinterBuilder.fromPrinter(Printer printer)
      : toolhead = printer.toolhead,
        extruders = printer.extruders,
        heaterBed = printer.heaterBed,
        printFan = printer.printFan,
        gCodeMove = printer.gCodeMove,
        print = printer.print,
        excludeObject = printer.excludeObject,
        configFile = printer.configFile,
        virtualSdCard = printer.virtualSdCard,
        manualProbe = printer.manualProbe,
        bedScrew = printer.bedScrew,
        screwsTiltAdjust = printer.screwsTiltAdjust,
        firmwareRetraction = printer.firmwareRetraction,
        bedMesh = printer.bedMesh,
        fans = printer.fans,
        temperatureSensors = printer.temperatureSensors,
        outputPins = printer.outputPins,
        queryableObjects = printer.queryableObjects,
        gcodeMacros = printer.gcodeMacros,
        motionReport = printer.motionReport,
        displayStatus = printer.displayStatus,
        leds = printer.leds,
        genericHeaters = printer.genericHeaters,
        filamentSensors = printer.filamentSensors,
        zThermalAdjust = printer.zThermalAdjust,
        beacon = printer.beacon,
        printTaskConfig = printer.printTaskConfig,
        mmu = printer.mmu,
        mmuMachine = printer.mmuMachine,
        currentFile = printer.currentFile;

  Toolhead? toolhead;
  List<Extruder> extruders = [];
  HeaterBed? heaterBed;
  PrintFan? printFan;
  GCodeMove? gCodeMove;
  MotionReport? motionReport;
  DisplayStatus? displayStatus;
  PrintStats? print;
  PrintTaskConfig? printTaskConfig; // CUSTOM Snapmaker U1 object!
  ExcludeObject? excludeObject;
  ConfigFile? configFile;
  VirtualSdCard? virtualSdCard;
  ManualProbe? manualProbe;
  BedScrew? bedScrew;
  ScrewsTiltAdjust? screwsTiltAdjust;
  GCodeFile? currentFile;
  FirmwareRetraction? firmwareRetraction;
  BedMesh? bedMesh;
  ZThermalAdjust? zThermalAdjust;
  Beacon? beacon;
  HhMmuStatus? mmu; // Happy Hare
  HhMachineStatus? mmuMachine; // Happy Hare
  Map<(ConfigFileObjectIdentifiers, String), NamedFan> fans = {};
  Map<String, TemperatureSensor> temperatureSensors = {};
  Map<(ConfigFileObjectIdentifiers, String), Pin> outputPins = {};
  List<String> queryableObjects = [];
  Map<String, GcodeMacro> gcodeMacros = {};
  Map<(ConfigFileObjectIdentifiers, String), Led> leds = {};
  Map<String, GenericHeater> genericHeaters = {};
  Map<(ConfigFileObjectIdentifiers, String), FilamentSensor> filamentSensors = {};

  Printer build() {
    if (toolhead == null) {
      throw const MobilerakerException('Missing field: toolhead');
    }
    if (gCodeMove == null) {
      throw const MobilerakerException('Missing field: gCodeMove');
    }
    if (print == null) {
      throw const MobilerakerException('Missing field: print');
    }
    if (configFile == null) {
      throw const MobilerakerException('Missing field: configFile');
    }

    var printer = Printer(
      toolhead: toolhead!,
      extruders: extruders,
      heaterBed: heaterBed,
      printFan: printFan,
      gCodeMove: gCodeMove!,
      motionReport: motionReport,
      displayStatus: displayStatus,
      print: print!,
      excludeObject: excludeObject,
      configFile: configFile!,
      virtualSdCard: virtualSdCard,
      manualProbe: manualProbe,
      bedScrew: bedScrew,
      screwsTiltAdjust: screwsTiltAdjust,
      firmwareRetraction: firmwareRetraction,
      bedMesh: bedMesh,
      currentFile: currentFile,
      fans: Map.unmodifiable(fans),
      temperatureSensors: Map.unmodifiable(temperatureSensors),
      outputPins: Map.unmodifiable(outputPins),
      queryableObjects: queryableObjects,
      gcodeMacros: gcodeMacros,
      leds: Map.unmodifiable(leds),
      genericHeaters: Map.unmodifiable(genericHeaters),
      filamentSensors: Map.unmodifiable(filamentSensors),
      zThermalAdjust: zThermalAdjust,
      beacon: beacon,
      printTaskConfig: printTaskConfig,
      mmu: mmu,
      mmuMachine: mmuMachine,
    );
    return printer;
  }

  /// Partially updates the printer object with the given json. IT IS EXPECTED THAT THE BUILDER IS CREATED FROM THE DTO!
  PrinterBuilder partialUpdateField(String key, Map<String, dynamic> json) {
    final (cIdentifier, objectName) = key.toKlipperObjectIdentifier();

    // The config identifier is not yet supported
    if (cIdentifier == null) return this;

    final updateMethodToCall = _partialUpdateMethodMappings[cIdentifier];
    if (updateMethodToCall == null) return this; //

    return switch (updateMethodToCall) {
      _SingleObjectUpdate() => updateMethodToCall(json[key], this),
      // Extruder is a special case....
      _MultiObjectUpdate() when cIdentifier == ConfigFileObjectIdentifiers.extruder =>
        updateMethodToCall(key, json[key], this),
      _MultiObjectUpdate() when objectName != null => updateMethodToCall(objectName, json[key], this),
      _MultiObjectWithIdentifierUpdate() when objectName != null =>
        updateMethodToCall(cIdentifier, objectName, json[key], this),
      _ => throw UnsupportedError('The provided update method is not implemented yet!')
    };
  }

  ////////////////////////////////
  // CODE to update fields      //
  ////////////////////////////////

  static PrinterBuilder _updateBeacon(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..beacon = Beacon.partialUpdate(builder.beacon, json);
  }

  static PrinterBuilder _updateBedMesh(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..bedMesh = BedMesh.partialUpdate(builder.bedMesh, json);
  }

  static PrinterBuilder _updateBedScrew(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..bedScrew = BedScrew.partialUpdate(builder.bedScrew, json);
  }

  static PrinterBuilder _updateConfigFile(Map<String, dynamic> json, PrinterBuilder builder) {
    var config = builder.configFile ?? ConfigFile();
    if (json.containsKey('settings')) {
      config = ConfigFile.parse(json['settings']);
    }
    if (json.containsKey('save_config_pending')) {
      config.saveConfigPending = json['save_config_pending'];
    }
    return builder..configFile = config;
  }

  static PrinterBuilder _updateNamedFan(
      ConfigFileObjectIdentifiers identifier, String name, Map<String, dynamic> fanJson, PrinterBuilder builder) {
    // We need to combine identifier and name again because fans can have the same name as long as they are not the same type causing issues here!
    final key = (identifier, name);
    final curFan = builder.fans[key] ?? NamedFan.fallback(identifier, name);

    return builder..fans = {...builder.fans, key: NamedFan.partialUpdate(curFan, fanJson)};
  }

  static PrinterBuilder _updateDisplayStatus(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..displayStatus = DisplayStatus.partialUpdate(builder.displayStatus, json);
  }

  static PrinterBuilder _updateLed(
      ConfigFileObjectIdentifiers identifier, String name, Map<String, dynamic> json, PrinterBuilder builder) {
    final key = (identifier, name);
    final curLed = builder.leds[key] ?? Led.fallback(identifier, name);

    return builder..leds = {...builder.leds, key: Led.partialUpdate(curLed, json)};
  }

  static PrinterBuilder _updateExcludeObject(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..excludeObject = ExcludeObject.partialUpdate(builder.excludeObject, json);
  }

  static PrinterBuilder _updateExtruder(String extruder, Map<String, dynamic> json, PrinterBuilder builder) {
    final num = int.tryParse(extruder.substring(8)) ?? 0;

    List<Extruder> eList = builder.extruders.toList();
    // Takes care of the case where the extruder list is not yet initialized
    if (num >= eList.length) {
      talker.warning('Extruder $num is not yet initialized. Adding ${num - eList.length + 1} extruders');
      // Adding missing extruders up to the required number
      eList.addAll(List.generate(num - eList.length + 1, (i) => Extruder(num: eList.length + i)));
    }

    final Extruder current = eList[num];
    final Extruder newExtruder = Extruder.partialUpdate(current, json);
    eList[num] = newExtruder;

    return builder..extruders = List.unmodifiable(eList);
  }

  static PrinterBuilder _updatePrintFan(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..printFan = PrintFan.partialUpdate(builder.printFan, json);
  }

  static PrinterBuilder _updateFilamentSensor(
      ConfigFileObjectIdentifiers identifier, String name, Map<String, dynamic> json, PrinterBuilder builder) {
    final key = (identifier, name);
    final filamentSensor = builder.filamentSensors[key] ?? FilamentSensor.fallback(identifier, name);

    return builder
      ..filamentSensors = {...builder.filamentSensors, key: FilamentSensor.partialUpdate(filamentSensor, json)};
  }

  static PrinterBuilder _updateFirmwareRetraction(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..firmwareRetraction = FirmwareRetraction.partialUpdate(builder.firmwareRetraction, json);
  }

  static PrinterBuilder _updateGcodeMacro(String macro, Map<String, dynamic> json, PrinterBuilder builder) {
    final gcodeMacro = builder.gcodeMacros[macro] ?? GcodeMacro(name: macro);
    return builder..gcodeMacros = {...builder.gcodeMacros, macro: GcodeMacro.partialUpdate(gcodeMacro, json)};
  }

  static PrinterBuilder _updateGCodeMove(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..gCodeMove = GCodeMove.partialUpdate(builder.gCodeMove, json);
  }

  static PrinterBuilder _updateHeaterBed(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..heaterBed = HeaterBed.partialUpdate(builder.heaterBed, json);
  }

  static PrinterBuilder _updateGenericHeater(String heater, Map<String, dynamic> json, PrinterBuilder builder) {
    final genericHeater = builder.genericHeaters[heater] ?? GenericHeater(name: heater);
    return builder
      ..genericHeaters = {...builder.genericHeaters, heater: GenericHeater.partialUpdate(genericHeater, json)};
  }

  static PrinterBuilder _updateManualProbe(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..manualProbe = ManualProbe.partialUpdate(builder.manualProbe, json);
  }

  // The MMU view is best effort: a malformed MMU status keeps the last good value instead of failing the printer.
  static PrinterBuilder _updateMmu(Map<String, dynamic> json, PrinterBuilder builder) {
    try {
      return builder..mmu = HhMmuStatus.partialUpdate(builder.mmu, json);
    } catch (e, s) {
      talker.warning('Could not parse the Happy Hare mmu status, keeping the previous one', e, s);
      return builder;
    }
  }

  static PrinterBuilder _updateMmuMachine(Map<String, dynamic> json, PrinterBuilder builder) {
    try {
      return builder..mmuMachine = HhMachineStatus.partialUpdate(builder.mmuMachine, json);
    } catch (e, s) {
      talker.warning('Could not parse the Happy Hare mmu_machine status, keeping the previous one', e, s);
      return builder;
    }
  }

  static PrinterBuilder _updateMotionReport(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..motionReport = MotionReport.partialUpdate(builder.motionReport, json);
  }

  static PrinterBuilder _updatePin(
      ConfigFileObjectIdentifiers identifier, String name, Map<String, dynamic> json, PrinterBuilder builder) {
    final key = (identifier, name);

    final pin = builder.outputPins[key] ?? Pin.fallback(identifier, name);
    return builder..outputPins = {...builder.outputPins, key: Pin.partialUpdate(pin, json)};
  }

  static PrinterBuilder _updatePrintStat(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..print = PrintStats.partialUpdate(builder.print, json);
  }

  static PrinterBuilder _updatePrintTaskConfig(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..printTaskConfig = PrintTaskConfig.partialUpdate(builder.printTaskConfig, json);
  }

  static PrinterBuilder _updateScrewsTiltAdjust(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..screwsTiltAdjust = ScrewsTiltAdjust.partialUpdate(builder.screwsTiltAdjust, json);
  }

  static PrinterBuilder _updateTemperatureSensor(String sensor, Map<String, dynamic> json, PrinterBuilder builder) {
    final temperatureSensor = builder.temperatureSensors[sensor] ?? TemperatureSensor(name: sensor);
    return builder
      ..temperatureSensors = {
        ...builder.temperatureSensors,
        sensor: TemperatureSensor.partialUpdate(temperatureSensor, json),
      };
  }

  static PrinterBuilder _updateToolhead(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..toolhead = Toolhead.partialUpdate(builder.toolhead, json);
  }

  static PrinterBuilder _updateVirtualSd(Map<String, dynamic> json, PrinterBuilder builder) {
    return builder..virtualSdCard = VirtualSdCard.partialUpdate(builder.virtualSdCard, json);
  }

  static PrinterBuilder _updateZThermalAdjust(Map<String, dynamic> json, PrinterBuilder builder) {
    final zThermalAdjust = builder.zThermalAdjust ?? ZThermalAdjust();
    return builder..zThermalAdjust = ZThermalAdjust.partialUpdate(zThermalAdjust, json);
  }

////////////////////////////////
// END CODE to update fields  //
////////////////////////////////
}