// JOKER-STATION: per-body, per-substance acquired tolerance and allergy.
/datum/joker_drug_history
	var/exposures = 0
	/// Dose-normalised history; gas excess contributes additional whole exposures.
	var/weighted_exposure = 0
	var/gas_excess_credit = 0
	var/gas_window_time = 0
	var/gas_previous_excess = 0
	/// Fractional additional resistance: 1.5 means +150%.
	var/tolerance = 0
	/// 0 none, 1 mild, 2 moderate, 3 severe, 4 anaphylactic.
	var/allergy_severity = 0
	var/allergy_active = FALSE
	var/last_exposure = null

/mob/living/carbon
	var/list/joker_drug_history = null

/// A new episode requires 30 seconds without a processed exposure.
/// Returns the history entry; allergy rolls occur only on distinct episodes.
/mob/living/carbon/proc/joker_record_exposure(substance, allow_allergy = FALSE)
	if(!joker_drug_history)
		joker_drug_history = list()
	var/datum/joker_drug_history/history = joker_drug_history[substance]
	if(!history)
		history = new
		joker_drug_history[substance] = history
	var/gap = isnull(history.last_exposure) ? 0 : world.time - history.last_exposure
	if(!history.exposures || gap >= 30 SECONDS)
		// First 30 minutes protected; thereafter lose 10% of remaining tolerance per hour.
		if(gap > 30 MINUTES)
			history.tolerance = clamp(history.tolerance, 0, 1.5) * 0.9 ** ((gap - 30 MINUTES) / (60 MINUTES))
		history.exposures++
		history.allergy_active = allow_allergy && history.allergy_severity > 0
		// Integer roll preserves fractional percentage probabilities.
		if(allow_allergy && !history.allergy_severity && rand(1, 1000) <= min(20, history.exposures))
			var/severity_roll = rand(1, 100)
			if(severity_roll <= 70)
				history.allergy_severity = 1
			else if(severity_roll <= 95)
				history.allergy_severity = 2
			else if(severity_roll <= 99)
				history.allergy_severity = 3
			else
				history.allergy_severity = 4
		// Newly acquired allergies activate only on a later episode.
		if(history.allergy_active)
			to_chat(src, span_warning("You feel an allergic reaction beginning."))
			if(history.allergy_severity == 4 && !reagents?.has_reagent(/datum/reagent/medicine/epinephrine))
				ForceContractDisease(new /datum/disease/anaphylaxis(), del_on_fail = TRUE)
	history.last_exposure = world.time
	return history

/// Only pharmacologically active reagent categories; preserve special medicines.
/mob/living/carbon/proc/joker_tolerance_eligible(datum/reagent/drug)
	if(!drug || istype(drug, /datum/reagent/medicine/adminordrazine) || istype(drug, /datum/reagent/toxin/histamine))
		return FALSE
	if(istype(drug, /datum/reagent/medicine/cryoxadone) || istype(drug, /datum/reagent/medicine/pyroxadone))
		return FALSE
	return istype(drug, /datum/reagent/medicine) || istype(drug, /datum/reagent/drug) || istype(drug, /datum/reagent/toxin)

/mob/living/carbon/proc/joker_process_drug_exposure(datum/reagent/drug, seconds_per_tick, metabolized_volume)
	if(!joker_tolerance_eligible(drug))
		return
	// Preserve native allergy exclusions, and restrict immune reactions to humans.
	var/allow_allergy = ishuman(src) && (istype(drug, /datum/reagent/medicine) || istype(drug, /datum/reagent/drug)) && !(drug.type in GLOB.allergy_reagent_blacklist)
	var/datum/joker_drug_history/history = joker_record_exposure(drug.type, allow_allergy)
	joker_apply_weighted_dose(history, metabolized_volume / joker_reference_drug_dose(drug))
	if(!history.allergy_active || reagents?.has_reagent(/datum/reagent/medicine/epinephrine))
		return
	// Native histamine supplies symptoms; severe reactions add direct toxin damage.
	if(history.allergy_severity == 1)
		if(SPT_PROB(10, seconds_per_tick))
			to_chat(src, span_warning("Your skin feels itchy."))
		return
	if(history.allergy_severity == 2)
		reagents.add_reagent(/datum/reagent/toxin/histamine, 0.25 * seconds_per_tick)
		return
	reagents.add_reagent(/datum/reagent/toxin/histamine, 1 * seconds_per_tick)
	apply_damage(seconds_per_tick, TOX)

/// Read-only multiplier; examining a patient never creates an exposure.
/mob/living/carbon/proc/joker_acquired_requirement(substance)
	var/datum/joker_drug_history/history = joker_drug_history?[substance]
	if(!history)
		return 1
	var/tolerance = clamp(history.tolerance, 0, 1.5)
	var/gap = isnull(history.last_exposure) ? 0 : world.time - history.last_exposure
	if(gap > 30 MINUTES)
		tolerance *= 0.9 ** ((gap - 30 MINUTES) / (60 MINUTES))
	return 1 + tolerance

/// Reference units are gameplay balancing values, not clinical doses.
/mob/living/carbon/proc/joker_reference_drug_dose(datum/reagent/drug)
	switch(drug.type)
		if(/datum/reagent/medicine/morphine)
			return 5
	return 5

/// A fractional dose has a fractional probability, not a guaranteed gain.
/// Split large doses into reference-sized trials; more dose permits more gains.
/mob/living/carbon/proc/joker_apply_weighted_dose(datum/joker_drug_history/history, weight)
	while(weight > 0.000001)
		var/portion = min(1, weight)
		// Use the midpoint of this portion for the history-dependent probability.
		var/chance = min(0.8, 0.1 + 0.1 * (history.weighted_exposure + portion / 2))
		var/portion_chance = 1 - (1 - chance) ** portion
		history.weighted_exposure += portion
		history.tolerance = clamp(history.tolerance, 0, 1.5)
		if(history.tolerance < 1.5 && rand(1, 1000000) <= portion_chance * 1000000)
			history.tolerance = min(1.5, history.tolerance + rand(10, 20) / 100)
		weight -= portion

/// Gas induction counts once; each full 0.5 excess MAC-minute counts again.
/// Integrate the previous breath's excess over elapsed time, not breath count.
/mob/living/carbon/proc/joker_process_gas_exposure(gas_id, partial_pressure, previous_pressure, reference_pressure)
	if(partial_pressure <= 0.08 || reference_pressure <= 0)
		return
	var/datum/joker_drug_history/previous = joker_drug_history?[gas_id]
	var/elapsed = isnull(previous?.last_exposure) ? 0 : world.time - previous.last_exposure
	var/new_episode = !previous || !previous.exposures || elapsed >= 30 SECONDS
	var/datum/joker_drug_history/history = joker_record_exposure(gas_id)
	if(new_episode)
		joker_apply_weighted_dose(history, 1)
	else if(previous_pressure > 0.08 && elapsed > 0)
		// Do not credit long gaps or lag as continuous inhalation.
		var/credited_time = min(elapsed, 10 SECONDS)
		history.gas_window_time += credited_time
		history.gas_excess_credit += history.gas_previous_excess * credited_time / (60 SECONDS)
		if(history.gas_window_time >= 60 SECONDS)
			history.gas_window_time -= 60 SECONDS
			var/extra_exposures = FLOOR(history.gas_excess_credit, 1)
			if(extra_exposures > 0)
				history.gas_excess_credit -= extra_exposures
				history.exposures += extra_exposures
				joker_apply_weighted_dose(history, extra_exposures)
	// Fractional excess is retained between windows and inductions.
	history.gas_previous_excess = max(0, partial_pressure / reference_pressure - 1) / 0.5
