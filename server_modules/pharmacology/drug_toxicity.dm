// JOKER-STATION: fictional gameplay toxicity, independent of acquired tolerance.
/mob/living/carbon
	var/joker_n2o_toxicity = 0
	var/joker_n2o_last_mac = 0
	var/joker_n2o_sample_time = null
	var/joker_n2o_next_symptom = 0
	var/joker_n2o_recovery_until = 0

/mob/living/carbon/proc/joker_n2o_stage()
	if(joker_n2o_toxicity >= 540)
		return 6
	if(joker_n2o_toxicity >= 360)
		return 5
	if(joker_n2o_toxicity >= 270)
		return 4
	if(joker_n2o_toxicity >= 180)
		return 3
	if(joker_n2o_toxicity >= 120)
		return 2
	if(joker_n2o_toxicity >= 90)
		return 1
	return 0

/mob/living/carbon/proc/joker_n2o_rate(mac)
	if(mac <= 1.3)
		return 0
	if(mac <= 1.6)
		return 0.5
	if(mac <= 1.9)
		return 0.75
	if(mac <= 2.2)
		return 1
	if(mac <= 2.5)
		return 2
	if(mac <= 2.8)
		return 4.5
	return 9 * (2 ** clamp(ceil((mac - 3.1) / 0.3), 0, 4))

/mob/living/carbon/proc/joker_n2o_sample(obj/item/organ/lungs/lungs, received_n2o, received_oxygen)
	var/old_mac = joker_n2o_last_mac
	joker_n2o_last_mac = 0
	if(received_n2o > 0)
		var/reference = joker_gas_reference_pressure(/datum/gas/nitrous_oxide, lungs)
		if(reference > 0)
			joker_n2o_last_mac = received_n2o / reference
	joker_n2o_sample_time = world.time
	if(old_mac > 1.3 && joker_n2o_last_mac < 1 && joker_n2o_stage() >= 2)
		joker_n2o_recovery_until = world.time + 30 SECONDS

/mob/living/carbon/proc/joker_n2o_build_sleep()
	if(HAS_TRAIT(src, TRAIT_SLEEPIMMUNE))
		return
	var/sleep_cap = (60 + 30 * min(joker_n2o_stage(), 4)) * (1 SECONDS)
	// Never shorten sleep from another source.
	if(AmountSleeping() < sleep_cap)
		Sleeping(min(AmountSleeping() + 10 SECONDS, sleep_cap))

/mob/living/carbon/proc/joker_n2o_tick(seconds_per_tick)
	if(stat == DEAD || HAS_TRAIT(src, TRAIT_GODMODE) || HAS_TRAIT(src, TRAIT_NOBREATH))
		return
	if(!joker_n2o_toxicity && !joker_n2o_last_mac)
		return
	// Do not accumulate indefinitely from a stale sample or a missed breath.
	if(!isnull(joker_n2o_sample_time) && world.time - joker_n2o_sample_time > 10 SECONDS)
		if(joker_n2o_last_mac > 1.3 && joker_n2o_stage() >= 2)
			joker_n2o_recovery_until = world.time + 30 SECONDS
		joker_n2o_last_mac = 0
	var/rate = joker_n2o_rate(joker_n2o_last_mac)
	if(rate > 0)
		joker_n2o_toxicity = min(720, joker_n2o_toxicity + rate * seconds_per_tick)
	else
		joker_n2o_toxicity = max(0, joker_n2o_toxicity - 1.5 * seconds_per_tick)
	var/stage = joker_n2o_stage()
	if(stage >= 4)
		adjust_organ_loss(ORGAN_SLOT_BRAIN, (stage - 3) * 0.15 * seconds_per_tick, 150, ORGAN_ORGANIC)
	if(stage >= 3 && !HAS_TRAIT(src, TRAIT_KNOCKEDOUT) && AmountSleeping() <= 0 && world.time >= joker_n2o_next_symptom)
		joker_n2o_next_symptom = world.time + 30 SECONDS
		to_chat(src, span_warning("You feel nauseous and unsteady."))
		if(stage >= 4)
			adjust_confusion_up_to(5 SECONDS, 10 SECONDS)
		if(stage >= 5)
			Paralyze(2 SECONDS)
		if(prob(40))
			vomit(VOMIT_CATEGORY_DEFAULT)

/mob/living/carbon/proc/joker_n2o_skip_breath()
	if(HAS_TRAIT(src, TRAIT_GODMODE) || HAS_TRAIT(src, TRAIT_NOBREATH))
		return FALSE
	var/stage = joker_n2o_stage()
	if(stage < 2)
		return FALSE
	// Stage 2 slows ventilation; stage 3+ also produces oxygen debt.
	var/chance = 20 + (stage - 2) * 18
	if(!prob(chance))
		return FALSE
	if(stage >= 3)
		adjust_oxy_loss(stage - 2)
	return TRUE

/mob/living/carbon/proc/joker_n2o_recovery_breath(obj/item/organ/lungs/lungs, received_oxygen)
	if(world.time >= joker_n2o_recovery_until || lungs.safe_oxygen_min <= 0 || HAS_TRAIT(src, TRAIT_NO_BREATHLESS_DAMAGE))
		return
	// Gameplay approximation: supplemental oxygen offsets recovery oxygen debt.
	var/target = lungs.safe_oxygen_min * 2
	if(received_oxygen < target)
		adjust_oxy_loss(6 * clamp(1 - received_oxygen / target, 0, 1))

/mob/living/carbon/proc/joker_n2o_blood_multiplier()
	return joker_n2o_stage() >= 5 ? 0.5 : 1
