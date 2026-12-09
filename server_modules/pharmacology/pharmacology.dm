// JOKER-STATION: shared patient pharmacodynamics, stage 1.
/mob/living/carbon
	/// Individual resistance, initialised on first eligible drug interaction.
	var/joker_drug_resistance = null

/// Returns the resistance multiplier for a pharmacological profile.
/mob/living/carbon/proc/joker_drug_requirement(age_coefficient, cold_coefficient)
	if(isnull(joker_drug_resistance))
		joker_drug_resistance = (rand(70, 130) + rand(70, 130) + rand(70, 130)) / 300
	var/age_factor = 1
	var/cold_factor = 1
	if(ishuman(src))
		var/mob/living/carbon/human/patient = src
		age_factor = 1 - (clamp(patient.age, 18, 80) - 40) * age_coefficient
		var/normal_temperature = patient.get_body_temp_normal(apply_change = FALSE)
		if(normal_temperature > 0 && patient.coretemperature > 0)
			cold_factor = clamp(1 - max(0, normal_temperature - patient.coretemperature) * cold_coefficient, 0.6, 1)
	return clamp(joker_drug_resistance * age_factor * cold_factor, 0.4, 1.6)

/// Returns a pharmacodynamic multiplier without changing physical reagent volume.
/mob/living/carbon/proc/joker_drug_effect_multiplier(datum/reagent/drug)
	if(!drug)
		return 1
	// Preserve specialised temperature-dependent medicines without additional scaling.
	if(istype(drug, /datum/reagent/medicine/cryoxadone) || istype(drug, /datum/reagent/medicine/pyroxadone))
		return 1
	if(istype(drug, /datum/reagent/medicine/morphine))
		return 1 / (joker_drug_requirement(0.004, 0.035) * joker_acquired_requirement(drug.type))
	if(istype(drug, /datum/reagent/drug))
		return 1 / (joker_drug_requirement(0.003, 0.02) * joker_acquired_requirement(drug.type))
	if(istype(drug, /datum/reagent/medicine) || istype(drug, /datum/reagent/toxin))
		return 1 / (joker_drug_requirement(0.002, 0.01) * joker_acquired_requirement(drug.type))
	return 1

/// Shared physiological and acquired requirement for inhaled nitrous oxide.
/mob/living/carbon/proc/joker_n2o_requirement()
	return joker_drug_requirement(0.006, 0.05) * joker_acquired_requirement(/datum/gas/nitrous_oxide)

/// Effective native callback threshold, in received partial-pressure kPa.
/// Healium uses its native reagent-delivery threshold, not clinical MAC.
/mob/living/carbon/proc/joker_gas_reference_pressure(gas_id, obj/item/organ/lungs/lungs)
	if(!lungs)
		lungs = get_organ_slot(ORGAN_SLOT_LUNGS)
	if(!lungs)
		return 0
	switch(gas_id)
		if(/datum/gas/nitrous_oxide)
			return lungs.n2o_sleep_min * joker_n2o_requirement()
		if(/datum/gas/healium)
			return lungs.healium_sleep_min * joker_drug_requirement(0.006, 0.05) * joker_acquired_requirement(gas_id)
	return 0

/// Simulated MAC from physical inhaled partial pressure, including lung sensitivity.
/// Null means no usable reference. This is a game threshold, not clinical MAC.
/mob/living/carbon/proc/joker_gas_mac(gas_id, inhaled_pressure)
	var/obj/item/organ/lungs/lungs = get_organ_slot(ORGAN_SLOT_LUNGS)
	var/reference = joker_gas_reference_pressure(gas_id, lungs)
	if(reference <= 0 || !lungs || lungs.received_pressure_mult <= 0)
		return null
	return inhaled_pressure * lungs.received_pressure_mult / reference

/// Physical inhaled partial pressure required for simulated 1 MAC.
/mob/living/carbon/proc/joker_required_mac_pressure(gas_id)
	var/obj/item/organ/lungs/lungs = get_organ_slot(ORGAN_SLOT_LUNGS)
	var/reference = joker_gas_reference_pressure(gas_id, lungs)
	if(reference <= 0 || !lungs || lungs.received_pressure_mult <= 0)
		return null
	return reference / lungs.received_pressure_mult

// JOKER-STATION: central inhaled pharmacodynamics. Only reviewed callbacks opt in.
/mob/living/carbon/proc/joker_gas_effect_multiplier(gas_id, partial_pressure, previous_pressure, obj/item/organ/lungs/lungs)
	if(partial_pressure <= 0)
		return 1
	switch(gas_id)
		if(/datum/gas/nitrous_oxide, /datum/gas/healium)
			var/reference = joker_gas_reference_pressure(gas_id, lungs)
			joker_process_gas_exposure(gas_id, partial_pressure, previous_pressure, reference)
			if(gas_id == /datum/gas/nitrous_oxide)
				return 1 / joker_n2o_requirement()
			return 1 / (joker_drug_requirement(0.006, 0.05) * joker_acquired_requirement(gas_id))
	return 1
// END JOKER-STATION.
