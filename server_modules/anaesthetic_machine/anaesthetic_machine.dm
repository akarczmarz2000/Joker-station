/obj/machinery/anaesthetic_machine
	name = "anaesthetic machine"
	desc = "A medical gas delivery machine with four universal gas cylinder connections."
	icon = 'icons/obj/machines/wiremod_fab.dmi'
	icon_state = "module-fab-scan"
	density = TRUE
	anchored = TRUE
	use_power = NO_POWER_USE
	processing_flags = START_PROCESSING_ON_INIT

	/// Four fixed input cylinder slots.
	var/list/obj/item/tank/cylinders
	/// Relative mole weights, retained until the cylinder is removed.
	var/list/contributions
	var/datum/gas_mixture/output_reservoir
	var/mixer_on = FALSE
	var/mixer_status = "Off"
	/// Normal operating target, below the shared chamber design capacity.
	var/reservoir_target = 200
	var/debug_enabled = TRUE
	var/datum/gas_mixture/scrub_chamber
	var/list/datum/gas_mixture/recovery_chambers
	var/list/recovery_gases
	var/list/recovery_limits
	var/scrub_status = "Standby"
	var/circulation_rate = 1
	var/bypass_setting = 0.5
	var/delivery_percent = 100
	var/exhalation_percent = 100
	var/recovery_rate = 1
	var/waste_rate = 1
	var/recovery_budget = 1
	var/waste_budget = 1
	var/datum/anaesthetist_controls/advanced_ui
	/// Shared chamber design pressure; the scrub chamber has no fill target.
	var/chamber_pressure_limit = 400
	var/chamber_volume = 20
	var/scrub_volume = 30
	var/exhaled_collected = 0
	var/exhaled_overflow = 0
	var/emergency_exhaust = 0
	var/obj/structure/table/optable/linked_table
	var/obj/item/tank/anaesthetic_supply/supply_adapter
	var/delivery_pressure = ONE_ATMOSPHERE
	var/delivery_open = FALSE
	var/delivered_moles = 0
	var/last_delivery_moles = 0
	var/oxygen_flush_pending = FALSE
	var/flush_purging = FALSE
	var/flush_slot = 0
	var/flush_restore_delivery = FALSE
	var/flush_status = "Standby"

/obj/machinery/anaesthetic_machine/proc/debug_trace(message, mob/user)
	if(!debug_enabled)
		return
	var/entry = "AM [REF(src)] [message]"
	world.log << entry
	// Only the interacting client with active admin privileges sees diagnostics.
	if(user?.client?.holder)
		to_chat(user, span_notice(entry))

/obj/machinery/anaesthetic_machine/Initialize(mapload)
	. = ..()
	advanced_ui = new(src)
	cylinders = new /list(4)
	contributions = list(0, 0, 0, 0)
	output_reservoir = new(chamber_volume)
	output_reservoir.temperature = T20C
	scrub_chamber = new(scrub_volume)
	scrub_chamber.temperature = T20C
	recovery_chambers = new /list(4)
	recovery_gases = new /list(4)
	recovery_limits = new /list(4)
	for(var/slot in 1 to 4)
		var/datum/gas_mixture/chamber = new(25)
		chamber.temperature = T20C
		recovery_chambers[slot] = chamber
	debug_trace("Initialised circulation and recovery chambers")

/obj/machinery/anaesthetic_machine/Destroy(force)
	SStgui.close_uis(advanced_ui)
	QDEL_NULL(advanced_ui)
	disconnect_table()
	var/turf/drop_turf = get_turf(src)

	for(var/slot in 1 to 4)
		var/obj/item/tank/cylinder = cylinders[slot]

		if(!cylinder)
			continue

		clear_cylinder_slot(slot)

		if(drop_turf && !QDELETED(cylinder))
			cylinder.forceMove(drop_turf)

	cylinders = null
	contributions = null
	if(output_reservoir)
		if(drop_turf)
			drop_turf.assume_air(output_reservoir)
		output_reservoir = null
	if(scrub_chamber && drop_turf)
		drop_turf.assume_air(scrub_chamber)
	scrub_chamber = null
	for(var/datum/gas_mixture/chamber in recovery_chambers)
		if(drop_turf)
			drop_turf.assume_air(chamber)
	recovery_chambers = null
	recovery_gases = null
	recovery_limits = null
	return ..()

/obj/machinery/anaesthetic_machine/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(!istype(tool, /obj/item/tank))
		return ..()

	if(istype(tool, /obj/item/tank/anaesthetic_supply))
		return ITEM_INTERACT_BLOCKING

	if(machine_stat & BROKEN)
		to_chat(user, span_warning("[src] is broken."))
		return ITEM_INTERACT_BLOCKING

	var/obj/item/tank/cylinder = tool
	var/slot = find_empty_cylinder_slot()

	if(!slot)
		to_chat(user, span_warning("All four cylinder slots are occupied."))
		return ITEM_INTERACT_BLOCKING

	if(!user.transferItemToLoc(cylinder, src))
		return ITEM_INTERACT_BLOCKING

	cylinders[slot] = cylinder
	var/datum/gas_mixture/air = cylinder.return_air()
	configure_recovery(slot, cylinder, air)

	RegisterSignal(
		cylinder,
		COMSIG_QDELETING,
		PROC_REF(on_cylinder_deleted)
	)

	to_chat(user, span_notice("You insert [cylinder] into cylinder slot [slot]."))
	debug_trace("Inserted [cylinder] into slot [slot]", user)

	SStgui.update_uis(src)

	return ITEM_INTERACT_SUCCESS

/obj/machinery/anaesthetic_machine/proc/find_empty_cylinder_slot()
	for(var/slot in 1 to 4)
		if(!cylinders[slot])
			return slot

	return 0

/obj/machinery/anaesthetic_machine/proc/clear_cylinder_slot(slot)
	var/obj/item/tank/cylinder = cylinders[slot]

	if(!cylinder)
		return

	UnregisterSignal(cylinder, COMSIG_QDELETING)
	cylinders[slot] = null
	recovery_gases[slot] = null
	recovery_limits[slot] = null
	if(oxygen_flush_pending && slot == flush_slot)
		cancel_oxygen_flush("Oxygen cylinder removed - delivery closed")
		mixer_on = FALSE
	if(contributions[slot] > 0)
		if(oxygen_flush_pending)
			cancel_oxygen_flush("Oxygen cylinder removed - delivery closed")
		mixer_on = FALSE
		mixer_status = "Off - selected cylinder removed"
	contributions[slot] = 0

/obj/machinery/anaesthetic_machine/proc/on_cylinder_deleted(datum/source)
	SIGNAL_HANDLER

	if(!cylinders)
		return

	var/slot = cylinders.Find(source)

	if(slot)
		clear_cylinder_slot(slot)

/obj/machinery/anaesthetic_machine/Exited(atom/movable/gone, direction)
	. = ..()

	if(!cylinders)
		return

	var/slot = cylinders.Find(gone)

	if(slot)
		clear_cylinder_slot(slot)
		SStgui.update_uis(src)

/obj/machinery/anaesthetic_machine/proc/eject_cylinder(slot, mob/user)
	if(!isnum(slot) || slot != round(slot))
		return FALSE

	if(slot < 1 || slot > 4)
		return FALSE

	if(!Adjacent(user))
		return FALSE

	var/obj/item/tank/cylinder = cylinders[slot]

	if(!cylinder || QDELETED(cylinder))
		return FALSE

	clear_cylinder_slot(slot)

	if(isliving(user))
		var/mob/living/living_user = user
		living_user.put_in_hands(cylinder)

	if(cylinder.loc == src)
		cylinder.forceMove(get_turf(src))

	to_chat(user, span_notice("You remove [cylinder] from cylinder slot [slot]."))

	SStgui.update_uis(src)

	return TRUE

/obj/machinery/anaesthetic_machine/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)

	if(!ui)
		ui = new(user, src, "AnaestheticMachine", name)
		ui.open()

/obj/machinery/anaesthetic_machine/ui_data(mob/user)
	var/list/data = list()
	var/list/cylinder_data = list()
	var/installed_count = 0

	for(var/slot in 1 to 4)
		var/obj/item/tank/cylinder = cylinders[slot]

		var/list/slot_data = list(
			"slot" = slot,
			"occupied" = FALSE,
			"name" = null,
			"pressure" = 0,
			"weight" = contributions[slot],
			"recoveryGas" = recovery_gases[slot] ? GLOB.meta_gas_info[META_GAS_NAME][recovery_gases[slot]] : null,
			"recoveryPressure" = round(recovery_chambers[slot].return_pressure(), 0.1),
			"recoveryComposition" = describe_gases(recovery_chambers[slot])
		)

		if(cylinder && !QDELETED(cylinder))
			var/datum/gas_mixture/cylinder_air = cylinder.return_air()

			slot_data["occupied"] = TRUE
			slot_data["name"] = cylinder.name

			if(cylinder_air)
				slot_data["composition"] = describe_gases(cylinder_air)
				slot_data["pressure"] = round(
					cylinder_air.return_pressure(),
					0.1
				)

			var/limit = recovery_limits[slot]
			if(limit && cylinder_air)
				var/nominal = limit * cylinder_air.volume / (R_IDEAL_GAS_EQUATION * T20C)
				slot_data["fullness"] = round(100 * cylinder_air.total_moles() / nominal, 0.1)
				slot_data["nominalPressure"] = round(limit, 0.1)
				slot_data["recoverySpace"] = round(gas_room(cylinder_air, scrub_chamber, limit), 0.001)
				slot_data["recoveryAvailable"] = recovery_compatible(slot, recovery_gases[slot]) && slot_data["recoverySpace"] > 0
			installed_count++

		cylinder_data += list(slot_data)

	data["cylinders"] = cylinder_data
	data["installedCount"] = installed_count
	data["mixerOn"] = mixer_on
	data["mixerStatus"] = mixer_status
	data["reservoirPressure"] = round(output_reservoir.return_pressure(), 0.1)
	data["reservoirTarget"] = reservoir_target
	data["composition"] = describe_gases(output_reservoir)
	data["reservoirMoles"] = round(output_reservoir.total_moles(), 0.001)
	data["reservoirTemperature"] = round(output_reservoir.temperature, 0.1)
	data["scrubPressure"] = round(scrub_chamber.return_pressure(), 0.1)
	data["scrubComposition"] = describe_gases(scrub_chamber)
	data["scrubStatus"] = scrub_status
	data["circulationRate"] = circulation_rate
	data["bypassRate"] = bypass_setting
	data["tableConnected"] = connection_valid()
	data["tableName"] = linked_table?.name
	data["patientName"] = linked_table?.patient?.name
	data["patientConnected"] = patient_connected()
	data["deliveryOpen"] = delivery_open
	data["deliveryPressure"] = delivery_pressure
	data["deliveryMax"] = reservoir_target
	data["effectivePressure"] = round(effective_delivery_pressure(), 0.1)
	data["deliveredMoles"] = round(last_delivery_moles, 0.001)
	data["chamberVolume"] = chamber_volume
	data["scrubVolume"] = scrub_volume
	data["etTube"] = !!patient_et_tube()
	data["exhaledCollected"] = round(exhaled_collected, 0.001)
	data["exhaledOverflow"] = round(exhaled_overflow, 0.001)
	data["emergencyExhaust"] = round(emergency_exhaust, 0.001)
	data["chamberLimit"] = chamber_pressure_limit
	data["flushPending"] = oxygen_flush_pending
	data["flushStatus"] = flush_status
	data["flushBlockReason"] = flush_block_reason()
	// JOKER-STATION: read passive samples only; never process exposure from UI.
	if(!patient_connected())
		return data
	var/mob/living/carbon/patient = linked_table.patient
	data["consciousness"] = patient.stat == DEAD ? "Dead" : (patient.AmountSleeping() > 0 ? "Asleep" : (HAS_TRAIT(patient, TRAIT_KNOCKEDOUT) ? "Unconscious" : "Conscious"))
	var/obj/item/organ/lungs/lungs = patient.get_organ_slot(ORGAN_SLOT_LUNGS)
	if(!lungs || isnull(lungs.joker_monitor_time) || world.time - lungs.joker_monitor_time > 10 SECONDS)
		return data
	data["sample_valid"] = TRUE
	data["inspired_n2o"] = lungs.joker_monitor_inspired_n2o
	data["inspired_o2"] = lungs.joker_monitor_inspired_o2
	data["expired_n2o"] = lungs.joker_monitor_expired_n2o
	data["expired_o2"] = lungs.joker_monitor_expired_o2
	data["expired_co2"] = lungs.joker_monitor_expired_co2
	if(!isnull(patient.joker_drug_resistance))
		data["mac"] = patient.joker_gas_mac(/datum/gas/nitrous_oxide, lungs.joker_monitor_inspired_n2o)
	if(!isnull(lungs.joker_monitor_previous_time) && lungs.joker_monitor_time > lungs.joker_monitor_previous_time)
		data["respiratory_rate"] = (60 SECONDS) / (lungs.joker_monitor_time - lungs.joker_monitor_previous_time)
	return data
	// END JOKER-STATION.


/obj/machinery/anaesthetic_machine/proc/describe_gases(datum/gas_mixture/air)
	var/list/composition = list()
	if(!air)
		return composition
	var/total = air.total_moles()
	if(total <= 0)
		return composition
	for(var/gas in air.moles)
		var/amount = air.moles[gas]
		if(amount > 0)
			composition += list(list("name" = GLOB.meta_gas_info[META_GAS_NAME][gas], "percent" = round(100 * amount / total, 0.1), "moles" = round(amount, 0.001)))
	return composition

/obj/machinery/anaesthetic_machine/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/mob/user = ui?.user
	. = ..()
	if(.)
		return
	switch(action)
		if("advanced")
			if(!Adjacent(user))
				return FALSE
			advanced_ui.ui_interact(user)
			return TRUE
		if("remove_et_tube")
			var/obj/item/organ/et_tube/tube = patient_et_tube()
			if(!tube || !Adjacent(user))
				return FALSE
			return tube.remove_from_patient(user)
		if("oxygen_flush")
			if(!Adjacent(user))
				return FALSE
			return start_oxygen_flush(user)
		if("cancel_flush")
			if(!Adjacent(user) || !oxygen_flush_pending)
				return FALSE
			cancel_oxygen_flush("Cancelled - delivery closed", user)
			return TRUE
		if("connect_table")
			if(!Adjacent(user))
				return FALSE
			return connect_table(user)
		if("disconnect_table")
			if(!Adjacent(user))
				return FALSE
			disconnect_table(user)
			return TRUE
		if("delivery_pressure")
			if(!Adjacent(user))
				return FALSE
			var/pressure = params["pressure"]
			if(!isnum(pressure))
				pressure = text2num(pressure)
			if(!isnum(pressure))
				return FALSE
			delivery_pressure = clamp(round(pressure, 0.1), 0, reservoir_target)
			debug_trace("Delivery pressure=[delivery_pressure] kPa", user)
			return TRUE
		if("toggle_delivery")
			if(!Adjacent(user) || !connection_valid() || oxygen_flush_pending || (machine_stat & BROKEN))
				return FALSE
			delivery_open = !delivery_open
			debug_trace("Delivery valve open=[delivery_open]", user)
			return TRUE
		if("eject")
			var/result = eject_cylinder(params["slot"], user)
			debug_trace("Eject slot=[params["slot"]] result=[result]", user)
			return result
		if("node1", "node2", "node3", "node4")
			if(oxygen_flush_pending)
				return FALSE
			var/slot = text2num(copytext(action, 5))
			var/value = params["concentration"]
			if(!isnum(value))
				value = text2num(value)
			if(!isnum(value) || !isnum(slot) || slot < 1 || slot > 4 || !cylinders[slot])
				debug_trace("Rejected contribution action=[action]", user)
				return FALSE
			var/new_weight = clamp(round(value), 0, 100)
			if(contributions[slot] != new_weight)
				contributions[slot] = new_weight
				debug_trace("Slot [slot] contribution=[new_weight]", user)
			return TRUE
		if("toggle_mixer")
			if(oxygen_flush_pending)
				return FALSE
			mixer_on = !mixer_on
			mixer_status = mixer_on ? "Waiting for processing" : "Off"
			if(!mixer_on)
				scrub_status = "Standby"
			debug_trace("Mixer enabled=[mixer_on]", user)
			return TRUE
	debug_trace("Unrecognised action=[action]", user)
	return FALSE

/obj/machinery/anaesthetic_machine/process()
	recovery_budget = oxygen_flush_pending ? max(1, recovery_rate) : recovery_rate
	waste_budget = oxygen_flush_pending ? max(1, waste_rate) : waste_rate
	last_delivery_moles = delivered_moles
	delivered_moles = 0
	if(linked_table && !connection_valid())
		disconnect_table()
	if(machine_stat & BROKEN)
		delivery_open = FALSE
		if(oxygen_flush_pending)
			cancel_oxygen_flush("Machine broken - delivery closed")
	if(!output_reservoir)
		return
	output_reservoir.react(src)
	if(!mixer_on)
		if(!(machine_stat & BROKEN))
			recover_gases()
		return
	if(machine_stat & BROKEN)
		mixer_on = FALSE
		mixer_status = "Off - machine broken"
		debug_trace(mixer_status)
		return
	if(oxygen_flush_pending && flush_purging)
		process_flush_purge()
		return
	if(oxygen_flush_pending && !flush_sources_valid())
		cancel_oxygen_flush("Oxygen supply unavailable - delivery closed")
		mixer_on = FALSE
		mixer_status = "Off - oxygen supply unavailable"
		return
	var/previous_status = mixer_status
	var/previous_scrub_status = scrub_status
	recover_gases()
	var/bypass_rate = oxygen_flush_pending ? 0 : bypass_setting
	// Prioritise restoring the normal operating target before recirculating.
	if(output_reservoir.return_pressure() < reservoir_target - 0.1)
		bypass_rate = 0
	var/amount = min(bypass_rate, gas_room(scrub_chamber, output_reservoir, chamber_pressure_limit))
	if(amount > 0 && output_reservoir.total_moles() > 0)
		var/datum/gas_mixture/removed = output_reservoir.remove(amount)
		if(removed)
			scrub_chamber.merge(removed)
	recover_gases()
	mix_cylinders()
	if(oxygen_flush_pending)
		finish_oxygen_flush()
	if(previous_scrub_status != scrub_status)
		debug_trace("Recovery: [scrub_status]")
	if(previous_status != mixer_status)
		debug_trace("[mixer_status]; reservoir=[output_reservoir.return_pressure()] kPa")

/obj/machinery/anaesthetic_machine/proc/mix_cylinders()
	if(output_reservoir.return_pressure() >= reservoir_target - 0.1)
		mixer_status = "Reservoir full"
		return
	var/total_weight = 0
	var/max_temperature = output_reservoir.temperature
	var/list/available = new /list(4)
	for(var/slot in 1 to 4)
		var/weight = contributions[slot]
		if(!weight)
			continue
		var/obj/item/tank/cylinder = cylinders[slot]
		if(!cylinder || QDELETED(cylinder) || cylinder.loc != src)
			mixer_status = "Selected cylinder missing"
			return
		var/datum/gas_mixture/air = cylinder.return_air()
		if(!air || air.total_moles() <= 0 || air.temperature <= 0)
			mixer_status = "Selected cylinder empty or unavailable"
			return
		available[slot] = air.total_moles()
		max_temperature = max(max_temperature, air.temperature)
		total_weight += weight
	if(!total_weight)
		mixer_status = "No contributions selected"
		return
	// Conservative pressure limit using the hottest participating mixture.
	var/batch = min(oxygen_flush_pending ? max(1, circulation_rate) : circulation_rate, min(reservoir_target, chamber_pressure_limit) * output_reservoir.volume / (R_IDEAL_GAS_EQUATION * max_temperature) - output_reservoir.total_moles())
	for(var/slot in 1 to 4)
		if(contributions[slot])
			batch = min(batch, available[slot] * total_weight / contributions[slot])
	if(batch <= 0.0001)
		mixer_status = "Pressure limit or insufficient gas"
		return
	// Stage all withdrawals before committing; roll back if one fails.
	var/list/withdrawals = new /list(4)
	var/failed = FALSE
	for(var/slot in 1 to 4)
		if(!contributions[slot])
			continue
		var/obj/item/tank/cylinder = cylinders[slot]
		var/requested = batch * contributions[slot] / total_weight
		var/datum/gas_mixture/removed = cylinder.remove_air(requested)
		withdrawals[slot] = removed
		if(!removed || removed.total_moles() <= 0 || abs(removed.total_moles() - requested) > max(0.0001, requested * 0.001))
			failed = TRUE
			break
	if(failed)
		for(var/slot in 1 to 4)
			var/datum/gas_mixture/removed = withdrawals[slot]
			if(removed)
				var/obj/item/tank/cylinder = cylinders[slot]
				var/datum/gas_mixture/air = cylinder.return_air()
				air.merge(removed)
		mixer_status = "Insufficient gas for accurate mixture"
		return
	for(var/slot in 1 to 4)
		var/datum/gas_mixture/removed = withdrawals[slot]
		if(removed)
			output_reservoir.merge(removed)
	mixer_status = "Mixing"

/// Conservative mole capacity at the hottest participating temperature.
/obj/machinery/anaesthetic_machine/proc/gas_room(datum/gas_mixture/destination, datum/gas_mixture/source, pressure_limit)
	var/temperature = max(destination.temperature, source.temperature)
	if(temperature <= 0)
		return 0
	return max(0, pressure_limit * destination.volume / (R_IDEAL_GAS_EQUATION * max(temperature, T20C)) - destination.total_moles())

/// Only identified, uncontaminated cylinders may receive separated gas.
/obj/machinery/anaesthetic_machine/proc/recovery_compatible(slot, gas)
	var/obj/item/tank/cylinder = cylinders[slot]
	if(!cylinder || QDELETED(cylinder) || cylinder.loc != src || recovery_gases[slot] != gas)
		return FALSE
	var/datum/gas_mixture/air = cylinder.return_air()
	return air && (!air.total_moles() || (air.moles.len == 1 && air.moles[gas] > 0))

/obj/machinery/anaesthetic_machine/proc/recover_gases()
	// First drain the separated compartments. If a cylinder was removed,
	// return its stored gas to the intake for reassignment or exhaust.
	for(var/slot in 1 to 4)
		var/datum/gas_mixture/chamber = recovery_chambers[slot]
		for(var/gas in chamber.moles.Copy())
			if(recovery_compatible(slot, gas))
				var/obj/item/tank/cylinder = cylinders[slot]
				var/amount = min(recovery_budget, gas_room(cylinder.return_air(), chamber, recovery_limits[slot]))
				if(amount > 0)
					var/datum/gas_mixture/removed = chamber.remove_specific(gas, amount)
					if(removed)
						recovery_budget = max(0, recovery_budget - removed.total_moles())
						cylinder.assume_air(removed)
			else
				var/amount = gas_room(scrub_chamber, chamber, chamber_pressure_limit)
				if(amount > 0)
					var/datum/gas_mixture/removed = chamber.remove_specific(gas, amount)
					if(removed)
						scrub_chamber.merge(removed)
	// Native gas filter operation: remove only the selected gas species.
	for(var/gas in scrub_chamber.moles.Copy())
		var/matched = FALSE
		for(var/slot in 1 to 4)
			if(!recovery_compatible(slot, gas))
				continue
			matched = TRUE
			var/datum/gas_mixture/chamber = recovery_chambers[slot]
			if(chamber.total_moles() && (chamber.moles.len != 1 || !chamber.moles[gas]))
				continue
			var/obj/item/tank/cylinder = cylinders[slot]
			var/amount = min(gas_room(chamber, scrub_chamber, chamber_pressure_limit), max(0, gas_room(cylinder.return_air(), scrub_chamber, recovery_limits[slot]) - chamber.total_moles()))
			if(amount > 0 && scrub_chamber.moles[gas] > 0)
				var/datum/gas_mixture/removed = scrub_chamber.remove_specific(gas, amount)
				if(removed)
					chamber.merge(removed)
		if(!matched && scrub_chamber.moles[gas] > 0)
			var/turf/exhaust = get_turf(src)
			if(istype(exhaust, /turf/open))
				var/datum/gas_mixture/removed = scrub_chamber.remove_specific(gas, min(waste_budget, scrub_chamber.moles[gas]))
				if(removed)
					waste_budget = max(0, waste_budget - removed.total_moles())
					exhaust.assume_air(removed)
	scrub_status = scrub_chamber.total_moles() > 0.01 ? "Gas awaiting recovery or exhaust" : "Circulating"

/// The table must remain adjacent, and must still own this exact adapter.
/obj/machinery/anaesthetic_machine/proc/connection_valid()
	return linked_table && !QDELETED(linked_table) && supply_adapter && !QDELETED(supply_adapter) && supply_adapter.loc == linked_table && linked_table.air_tank == supply_adapter && isturf(loc) && isturf(linked_table.loc) && Adjacent(linked_table)

/obj/machinery/anaesthetic_machine/proc/patient_connected()
	if(!connection_valid())
		return FALSE
	var/mob/living/carbon/patient = linked_table.patient
	return istype(patient) && patient.external == supply_adapter

/obj/machinery/anaesthetic_machine/proc/effective_delivery_pressure()
	if(!connection_valid() || !delivery_open || oxygen_flush_pending || (machine_stat & BROKEN) || !output_reservoir)
		return 0
	return clamp(output_reservoir.return_pressure(), 0, delivery_pressure)

/obj/machinery/anaesthetic_machine/proc/connect_table(mob/user)
	if(connection_valid())
		return FALSE
	if(linked_table || supply_adapter)
		disconnect_table()
	if(machine_stat & BROKEN)
		return FALSE
	var/obj/structure/table/optable/candidate
	for(var/obj/structure/table/optable/table in range(1, src))
		if(!isturf(table.loc) || !Adjacent(table) || QDELETED(table) || table.air_tank)
			continue
		if(candidate)
			to_chat(user, span_warning("More than one available operating table is adjacent."))
			return FALSE
		candidate = table
	if(!candidate)
		to_chat(user, span_warning("No adjacent operating table with a free tank attachment."))
		return FALSE
	linked_table = candidate
	supply_adapter = new(candidate)
	supply_adapter.machine = src
	candidate.air_tank = supply_adapter
	delivery_open = FALSE
	candidate.update_appearance()
	debug_trace("Connected operating table [REF(candidate)]", user)
	return TRUE

/obj/machinery/anaesthetic_machine/proc/disconnect_table(mob/user)
	if(oxygen_flush_pending)
		flush_restore_delivery = FALSE
	var/obj/structure/table/optable/table = linked_table
	var/obj/item/tank/anaesthetic_supply/adapter = supply_adapter
	delivery_open = FALSE
	linked_table = null
	supply_adapter = null
	if(adapter && !QDELETED(adapter))
		adapter.machine = null
		adapter.close_supply_patient()
	if(table && !QDELETED(table) && table.air_tank == adapter)
		table.air_tank = null
		table.update_appearance()
	if(adapter && !QDELETED(adapter))
		qdel(adapter)
	if(table || adapter)
		debug_trace("Operating table disconnected", user)

/// Called by the adapter when the table or adapter is deleted.
/obj/machinery/anaesthetic_machine/proc/supply_deleted(obj/item/tank/anaesthetic_supply/adapter)
	if(supply_adapter != adapter)
		return
	var/obj/structure/table/optable/table = linked_table
	supply_adapter = null
	linked_table = null
	delivery_open = FALSE
	if(table && !QDELETED(table) && table.air_tank == adapter)
		table.air_tank = null
		table.update_appearance()
	flush_restore_delivery = FALSE
	debug_trace("Supply adapter deleted; delivery isolated")

/// Native breath requests withdraw directly from the existing mixing reservoir.
/obj/machinery/anaesthetic_machine/proc/deliver_breath(volume_needed)
	if(!patient_connected() || !isnum(volume_needed) || volume_needed <= 0)
		return null
	var/pressure = effective_delivery_pressure()
	if(pressure <= 0 || output_reservoir.temperature <= 0)
		return null
	var/moles_needed = pressure * volume_needed / (R_IDEAL_GAS_EQUATION * output_reservoir.temperature)
	var/datum/gas_mixture/breath = output_reservoir.remove(moles_needed * delivery_percent / 100)
	if(breath)
		delivered_moles += breath.total_moles()
	return breath

/// A charged oxygen cylinder must contain oxygen alone, regardless of its name.
/obj/machinery/anaesthetic_machine/proc/flush_oxygen_slot()
	for(var/slot in 1 to 4)
		if(flush_slot_is_oxygen(slot))
			return slot
	return 0

/obj/machinery/anaesthetic_machine/proc/flush_slot_is_oxygen(slot)
	var/obj/item/tank/cylinder = cylinders[slot]
	if(!cylinder || QDELETED(cylinder) || cylinder.loc != src)
		return FALSE
	var/datum/gas_mixture/air = cylinder.return_air()
	return air && air.temperature > 0 && air.moles.len == 1 && air.moles[/datum/gas/oxygen] > 0

/obj/machinery/anaesthetic_machine/proc/flush_sources_valid()
	var/selected = FALSE
	for(var/slot in 1 to 4)
		if(!contributions[slot])
			continue
		if(!flush_slot_is_oxygen(slot))
			return FALSE
		selected = TRUE
	return selected

/obj/machinery/anaesthetic_machine/proc/flush_block_reason()
	if(oxygen_flush_pending)
		return "Flush already refilling"
	if(machine_stat & BROKEN)
		return "Machine broken"
	if(!flush_oxygen_slot())
		return "Install a charged pure oxygen cylinder"
	return null

/obj/machinery/anaesthetic_machine/proc/start_oxygen_flush(mob/user)
	var/reason = flush_block_reason()
	if(reason)
		to_chat(user, span_warning(reason))
		return FALSE
	flush_slot = flush_oxygen_slot()
	flush_restore_delivery = delivery_open && connection_valid()
	delivery_open = FALSE
	oxygen_flush_pending = TRUE
	flush_purging = TRUE
	for(var/index in 1 to 4)
		contributions[index] = 0
	mixer_on = TRUE
	mixer_status = "Inlets closed - purging"
	flush_status = "Purging - all inlets closed"
	debug_trace("Oxygen flush started; all inlets closed", user)
	return TRUE

/obj/machinery/anaesthetic_machine/proc/process_flush_purge()
	if(!flush_slot_is_oxygen(flush_slot))
		cancel_oxygen_flush("Oxygen supply unavailable - delivery closed")
		return
	var/amount = output_reservoir.total_moles()
	if(amount > 0)
		if(amount > gas_room(scrub_chamber, output_reservoir, chamber_pressure_limit))
			recover_gases()
			var/shortfall = amount - gas_room(scrub_chamber, output_reservoir, chamber_pressure_limit)
			if(shortfall > 0)
				var/turf/open/exhaust = get_turf(src)
				if(!istype(exhaust))
					flush_status = "No safe exhaust turf - inlets closed"
					return
				var/datum/gas_mixture/waste = scrub_chamber.remove(min(shortfall, scrub_chamber.total_moles()))
				if(waste)
					emergency_exhaust += waste.total_moles()
					debug_trace("Emergency oxygen flush exhaust: [waste.total_moles()] mol")
					exhaust.assume_air(waste)
			if(amount > gas_room(scrub_chamber, output_reservoir, chamber_pressure_limit))
				flush_status = "Waiting for scrub capacity - all inlets closed"
				return
		var/datum/gas_mixture/purged = output_reservoir.remove(amount)
		if(purged)
			scrub_chamber.merge(purged)
	// Do not open any inlet until native removal has emptied the chamber.
	if(output_reservoir.total_moles() > 0)
		return
	if(!flush_slot_is_oxygen(flush_slot))
		cancel_oxygen_flush("Oxygen supply unavailable - delivery closed")
		return
	contributions[flush_slot] = 100
	flush_purging = FALSE
	mixer_status = "Waiting for processing"
	flush_status = "Refilling with oxygen - delivery isolated"
	debug_trace("Purge complete; oxygen inlet [flush_slot] opened")

/obj/machinery/anaesthetic_machine/proc/cancel_oxygen_flush(reason, mob/user)
	oxygen_flush_pending = FALSE
	flush_purging = FALSE
	flush_slot = 0
	mixer_on = FALSE
	mixer_status = "Off - flush cancelled"
	flush_restore_delivery = FALSE
	delivery_open = FALSE
	flush_status = reason
	debug_trace(reason, user)

/obj/machinery/anaesthetic_machine/proc/finish_oxygen_flush()
	if(!flush_sources_valid())
		cancel_oxygen_flush("Oxygen supply unavailable - delivery closed")
		return
	if(output_reservoir.moles.len != 1 || output_reservoir.moles[/datum/gas/oxygen] <= 0)
		return
	// Restore only once the requested pressure is available (within rounding tolerance).
	if(output_reservoir.return_pressure() < max(1, delivery_pressure - 0.1))
		return
	oxygen_flush_pending = FALSE
	flush_slot = 0
	delivery_open = flush_restore_delivery && connection_valid()
	flush_restore_delivery = FALSE
	flush_status = "Complete - oxygen only"
	debug_trace("Oxygen flush complete; delivery open=[delivery_open]")

/// Nominal fill pressures from native tank definitions. Unknown tanks remain usable as inputs.
/obj/machinery/anaesthetic_machine/proc/configure_recovery(slot, obj/item/tank/cylinder, datum/gas_mixture/air)
	var/nominal = 0
	var/gas
	if(istype(cylinder, /obj/item/tank/internals/oxygen))
		nominal = 6 * ONE_ATMOSPHERE
		gas = /datum/gas/oxygen
	else if(istype(cylinder, /obj/item/tank/internals/anesthetic/nitrous_oxide))
		nominal = 3 * ONE_ATMOSPHERE
		gas = /datum/gas/nitrous_oxide
	else if(istype(cylinder, /obj/item/tank/internals/emergency_oxygen))
		nominal = 10 * ONE_ATMOSPHERE
		gas = /datum/gas/oxygen
	if(!nominal || !air)
		return
	recovery_limits[slot] = min(nominal, TANK_LEAK_PRESSURE * 0.8)
	if(!air.total_moles() || (air.moles.len == 1 && air.moles[gas] > 0))
		recovery_gases[slot] = gas

/obj/machinery/anaesthetic_machine/proc/patient_et_tube()
	if(!connection_valid())
		return null
	var/mob/living/carbon/patient = linked_table.patient
	if(!istype(patient))
		return null
	var/obj/item/organ/et_tube/tube = patient.get_organ_slot(ORGAN_SLOT_BREATHING_TUBE)
	return istype(tube) ? tube : null

/obj/machinery/anaesthetic_machine/proc/collect_exhalation(mob/living/carbon/patient, datum/gas_mixture/breath)
	if(!patient_connected() || linked_table.patient != patient || !patient_et_tube() || (machine_stat & BROKEN) || !breath || !scrub_chamber)
		return
	var/amount = min(breath.total_moles() * exhalation_percent / 100, gas_room(scrub_chamber, breath, chamber_pressure_limit))
	if(amount > 0 && !flush_purging)
		var/datum/gas_mixture/collected = breath.remove(amount)
		if(collected)
			exhaled_collected += collected.total_moles()
			scrub_chamber.merge(collected)
	exhaled_overflow += breath.total_moles()


/// Separate TGUI source so the main machine window remains open.
/datum/anaesthetist_controls
	var/obj/machinery/anaesthetic_machine/machine

/datum/anaesthetist_controls/New(obj/machinery/anaesthetic_machine/owner)
	. = ..()
	machine = owner

/datum/anaesthetist_controls/ui_host(mob/user)
	return machine

/datum/anaesthetist_controls/ui_state(mob/user)
	return machine?.ui_state(user)

/datum/anaesthetist_controls/ui_interact(mob/user, datum/tgui/ui)
	if(!machine || QDELETED(machine) || !machine.Adjacent(user))
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "AnaesthetistMode", "Anaesthetist Mode")
		ui.open()

/datum/anaesthetist_controls/ui_data(mob/user)
	if(!machine || QDELETED(machine))
		return list()
	var/list/data = list("mixing" = machine.circulation_rate, "bypass" = machine.bypass_setting, "delivery" = machine.delivery_percent, "exhalation" = machine.exhalation_percent, "recovery" = machine.recovery_rate, "waste" = machine.waste_rate, "flush" = machine.oxygen_flush_pending, "pressure" = machine.effective_delivery_pressure(), "delivered" = machine.last_delivery_moles, "collected" = machine.exhaled_collected, "overflow" = machine.exhaled_overflow)
	return data


/datum/anaesthetist_controls/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(!machine || QDELETED(machine) || !machine.Adjacent(ui.user) || machine.oxygen_flush_pending || (machine.machine_stat & BROKEN))
		return FALSE
	if(action == "reset")
		machine.circulation_rate = 1
		machine.bypass_setting = 0.5
		machine.delivery_percent = 100
		machine.exhalation_percent = 100
		machine.recovery_rate = 1
		machine.waste_rate = 1
	else if(action == "rate")
		var/value = params["value"]
		if(!isnum(value))
			return FALSE
		switch(params["key"])
			if("mixing")
				machine.circulation_rate = clamp(value, 0, 5)
			if("bypass")
				machine.bypass_setting = clamp(value, 0, 5)
			if("delivery")
				machine.delivery_percent = clamp(value, 0, 100)
			if("exhalation")
				machine.exhalation_percent = clamp(value, 0, 100)
			if("recovery")
				machine.recovery_rate = clamp(value, 0, 5)
			if("waste")
				machine.waste_rate = clamp(value, 0, 5)
			else
				return FALSE
	else
		return FALSE
	machine.debug_trace("Advanced settings updated: [action]", ui.user)
	SStgui.update_uis(machine)
	return TRUE

// JOKER-STATION: passive breath monitoring, no pharmacological side effects.
/obj/item/organ/lungs
	var/joker_monitor_time = null
	var/joker_monitor_previous_time = null
	var/joker_monitor_inspired_n2o = 0
	var/joker_monitor_inspired_o2 = 0
	var/joker_monitor_expired_n2o = 0
	var/joker_monitor_expired_o2 = 0
	var/joker_monitor_expired_co2 = 0
// END JOKER-STATION.

/obj/item/organ/lungs/proc/joker_sample_inspired_breath(datum/gas_mixture/breath)
	joker_monitor_inspired_n2o = breath.get_breath_partial_pressure(breath.moles[/datum/gas/nitrous_oxide] || 0)
	joker_monitor_inspired_o2 = breath.get_breath_partial_pressure(breath.moles[/datum/gas/oxygen] || 0)

/obj/item/organ/lungs/proc/joker_sample_expired_breath(datum/gas_mixture/breath)
	joker_monitor_expired_n2o = breath.get_breath_partial_pressure(breath.moles[/datum/gas/nitrous_oxide] || 0)
	joker_monitor_expired_o2 = breath.get_breath_partial_pressure(breath.moles[/datum/gas/oxygen] || 0)
	joker_monitor_expired_co2 = breath.get_breath_partial_pressure(breath.moles[/datum/gas/carbon_dioxide] || 0)
	joker_monitor_previous_time = joker_monitor_time
	joker_monitor_time = world.time
