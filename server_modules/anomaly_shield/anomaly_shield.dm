
#define ANOMALY_SHIELD_BASE_RADIUS 5
#define ANOMALY_SHIELD_MAX_RADIUS 11

GLOBAL_LIST_EMPTY(anomaly_shield_generators)

/proc/anomaly_shield_find_generator(atom/target)
	if(!target)
		return null

	for(var/obj/machinery/anomaly_shield_generator/generator as anything in GLOB.anomaly_shield_generators)
		if(QDELETED(generator))
			continue

		if(!generator.shield_operational())
			continue

		if(generator.z != target.z)
			continue

		if(get_dist(generator, target) <= generator.field_radius)
			return generator

	return null

/proc/anomaly_shield_check_anomaly(obj/effect/anomaly/target)
	if(!target || QDELETED(target))
		return FALSE

	var/obj/machinery/anomaly_shield_generator/generator = anomaly_shield_find_generator(target)

	if(!generator)
		return FALSE

	generator.restabilise_anomaly(target)
	return TRUE

/obj/effect/anomaly/process(seconds_per_tick)
	if(anomaly_shield_check_anomaly(src))
		return

	return ..()

#undef ANOMALY_SHIELD_BASE_RADIUS
#undef ANOMALY_SHIELD_MAX_RADIUS
