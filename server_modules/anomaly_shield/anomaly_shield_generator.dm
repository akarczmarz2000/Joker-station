
/obj/machinery/anomaly_shield_generator
	name = "anomaly restabilisation generator"
	desc = "A powered machine that collapses nearby anomalies into a stable state."
	icon = 'server_modules/anomaly_shield/icons/anomaly_shield.dmi'
	icon_state = "shield-off"
	density = TRUE
	anchored = TRUE
	max_integrity = 300

	circuit = /obj/item/circuitboard/machine/anomaly_shield_generator

	use_power = ACTIVE_POWER_USE
	active_power_usage = 500
	power_channel = AREA_USAGE_EQUIP

	var/field_radius = 5
	var/restabilised_count = 0

/obj/machinery/anomaly_shield_generator/Initialize(mapload)
	. = ..()

	GLOB.anomaly_shield_generators += src

	update_appearance(UPDATE_ICON_STATE)

	return .

/obj/machinery/anomaly_shield_generator/Destroy(force)
	GLOB.anomaly_shield_generators -= src

	return ..()

/obj/machinery/anomaly_shield_generator/proc/shield_operational()
	if(QDELETED(src))
		return FALSE

	if(!anchored)
		return FALSE

	if(machine_stat & (BROKEN | NOPOWER | MAINT))
		return FALSE

	if(!powered())
		return FALSE

	return TRUE

/obj/machinery/anomaly_shield_generator/update_icon_state()
	. = ..()

	if(shield_operational())
		icon_state = "shield-on"
	else
		icon_state = "shield-off"

/obj/machinery/anomaly_shield_generator/power_change()
	. = ..()

	update_appearance(UPDATE_ICON_STATE)

/obj/machinery/anomaly_shield_generator/on_set_machine_stat(old_value)
	. = ..()

	update_appearance(UPDATE_ICON_STATE)

/obj/machinery/anomaly_shield_generator/process(seconds_per_tick)
	if(!shield_operational())
		return

	restabilise_nearby_anomalies()

/obj/machinery/anomaly_shield_generator/proc/restabilise_nearby_anomalies()
	for(var/obj/effect/anomaly/target in range(field_radius, src))
		if(QDELETED(target))
			continue

		restabilise_anomaly(target)

/obj/machinery/anomaly_shield_generator/proc/restabilise_anomaly(obj/effect/anomaly/target)
	if(!target || QDELETED(target))
		return FALSE

	if(!shield_operational())
		return FALSE

	if(target.z != z)
		return FALSE

	if(get_dist(src, target) > field_radius)
		return FALSE

	visible_message(
		span_notice("[src] restabilises [target], causing it to collapse!")
	)

	target.anomalyNeutralize()

	restabilised_count++

	return TRUE

/obj/machinery/anomaly_shield_generator/RefreshParts()
	. = ..()

	field_radius = 5

	var/datum/stock_part/scanning_module/scanner = locate() in component_parts
	var/datum/stock_part/capacitor/capacitor = locate() in component_parts

	if(scanner)
		field_radius = min(5 + ((scanner.tier - 1) * 2), 11)

	if(capacitor)
		active_power_usage = initial(active_power_usage) / capacitor.tier

	if(shield_operational())
		restabilise_nearby_anomalies()

/obj/machinery/anomaly_shield_generator/examine(mob/user)
	. = ..()

	if(shield_operational())
		. += span_notice("The anomaly restabilisation field is operational.")
	else
		. += span_warning("The anomaly restabilisation field is offline.")

	. += span_notice("Protection radius: [field_radius] tiles.")
	. += span_notice("Coverage: [field_radius * 2 + 1] by [field_radius * 2 + 1] tiles.")
	. += span_notice("Anomalies restabilised: [restabilised_count].")

/obj/machinery/anomaly_shield_generator/screwdriver_act(mob/living/user, obj/item/tool)
	return default_deconstruction_screwdriver(user, tool)

/obj/machinery/anomaly_shield_generator/crowbar_act(mob/living/user, obj/item/tool)
	return default_deconstruction_crowbar(user, tool)

/obj/machinery/anomaly_shield_generator/wrench_act(mob/living/user, obj/item/tool)
	. = default_unfasten_wrench(user, tool)

	update_appearance(UPDATE_ICON_STATE)

	return .
