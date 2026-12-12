@tool
extends Node3D

const WEEKDAYS := ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]

func _ready() -> void:
	update_clock()
	$ClockTick.timeout.connect(update_clock)

func update_clock() -> void:
	var now := Time.get_datetime_dict_from_system()
	$Date.text = "%04d/%02d/%02d\n%s" % [now.year, now.month, now.day, WEEKDAYS[int(now.weekday)]]
	$Clock/Hour.rotation.z = -TAU * (float(int(now.hour) % 12) + float(now.minute) / 60.0) / 12.0
	$Clock/Minute.rotation.z = -TAU * (float(now.minute) + float(now.second) / 60.0) / 60.0
	$Clock/Second.rotation.z = -TAU * float(now.second) / 60.0
