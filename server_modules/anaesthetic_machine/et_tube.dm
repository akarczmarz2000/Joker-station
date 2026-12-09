/obj/item/organ/et_tube
	name = "ET tube"
	desc = "An endotracheal tube for airway support and anaesthetic gas recovery."
	icon = 'server_modules/anaesthetic_machine/icons/et_tube.dmi'
	icon_state = "et_tube"
	zone = BODY_ZONE_PRECISE_MOUTH
	slot = ORGAN_SLOT_BREATHING_TUBE
	w_class = WEIGHT_CLASS_TINY
	organ_flags = NONE
	item_flags = NO_BLOOD_ON_ITEM
	visual = FALSE

/obj/item/organ/et_tube/proc/patient_awake(mob/living/carbon/patient)
	return patient && patient.stat != DEAD && !HAS_TRAIT(patient, TRAIT_KNOCKEDOUT) && patient.AmountSleeping() <= 0

/obj/item/organ/et_tube/proc/airway_obstructed(mob/living/carbon/patient)
	return patient && (patient.get_item_by_slot(ITEM_SLOT_MASK) || patient.is_mouth_covered())

/obj/item/organ/et_tube/Insert(mob/living/carbon/receiver, special = FALSE, movement_flags)
	if(patient_awake(receiver) || airway_obstructed(receiver))
		return FALSE
	return ..()

/obj/item/organ/et_tube/on_life(seconds_per_tick)
	. = ..()
	var/mob/living/carbon/patient = owner
	if(!patient_awake(patient))
		return
	// Defer removal until the native organ iteration has finished.
	INVOKE_ASYNC(src, PROC_REF(expel_if_awake), patient)

/obj/item/organ/et_tube/proc/expel_if_awake(mob/living/carbon/patient)
	if(QDELETED(src) || QDELETED(patient) || owner != patient || !patient_awake(patient))
		return
	Remove(patient)
	forceMove(get_turf(patient))
	// Traumatic self-extubation damages the head (mouth/throat).
	patient.apply_damage(10, BRUTE, BODY_ZONE_HEAD)
	var/blood_color = get_color_from_blood_list(blood_dna_info)
	if(blood_color)
		AddElement(/datum/element/decal/blood, _color = blood_color)
	patient.visible_message(span_warning("[patient] pulls out [src], injuring their throat!"), span_warning("You pull the tube out of your throat, painfully injuring yourself!"))

/obj/item/organ/et_tube/interact_with_atom(atom/interacting_with, mob/living/user, list/modifiers)
	var/mob/living/carbon/patient = interacting_with
	if(!istype(patient))
		return ..()
	if(owner || patient.get_organ_slot(slot) || !patient.get_bodypart(BODY_ZONE_HEAD) || !user.Adjacent(patient))
		return ITEM_INTERACT_BLOCKING
	if(patient_awake(patient))
		to_chat(user, span_warning("[patient] must be unconscious before you can insert [src]."))
		return ITEM_INTERACT_BLOCKING
	if(airway_obstructed(patient))
		to_chat(user, span_warning("Remove [patient]'s mask or mouth covering before inserting [src]."))
		return ITEM_INTERACT_BLOCKING
	to_chat(user, span_notice("You begin inserting [src] into [patient]."))
	if(!do_after(user, 3 SECONDS, target = patient))
		return ITEM_INTERACT_BLOCKING
	if(QDELETED(src) || QDELETED(patient) || owner || patient.get_organ_slot(slot) || !patient.get_bodypart(BODY_ZONE_HEAD) || !user.Adjacent(patient) || loc != user)
		return ITEM_INTERACT_BLOCKING
	if(patient_awake(patient))
		to_chat(user, span_warning("[patient] has regained consciousness."))
		return ITEM_INTERACT_BLOCKING
	if(airway_obstructed(patient))
		to_chat(user, span_warning("Remove [patient]'s mask or mouth covering before inserting [src]."))
		return ITEM_INTERACT_BLOCKING
	if(!user.temporarilyRemoveItemFromInventory(src))
		return ITEM_INTERACT_BLOCKING
	if(!Insert(patient))
		forceMove(get_turf(patient))
		return ITEM_INTERACT_BLOCKING
	to_chat(user, span_notice("You insert [src] into [patient]."))
	return ITEM_INTERACT_SUCCESS

/obj/item/organ/et_tube/on_mob_insert(mob/living/carbon/organ_owner, special = FALSE, movement_flags)
	. = ..()
	RegisterSignal(organ_owner, "joker_carbon_post_breathe", PROC_REF(collect_breath))

/obj/item/organ/et_tube/on_mob_remove(mob/living/carbon/organ_owner, special = FALSE, movement_flags)
	if(organ_owner)
		UnregisterSignal(organ_owner, "joker_carbon_post_breathe")
		if(istype(organ_owner.external, /obj/item/tank/anaesthetic_supply))
			organ_owner.close_externals()
	return ..()

/obj/item/organ/et_tube/proc/collect_breath(mob/living/carbon/source, datum/gas_mixture/breath)
	SIGNAL_HANDLER
	if(owner != source || source.get_organ_slot(slot) != src)
		return
	var/obj/item/tank/anaesthetic_supply/adapter = source.external
	if(!istype(adapter) || !adapter.machine || QDELETED(adapter.machine))
		return
	adapter.machine.collect_exhalation(source, breath)

/obj/item/organ/et_tube/proc/remove_from_patient(mob/living/user)
	var/mob/living/carbon/patient = owner
	if(!patient || !user.Adjacent(patient))
		return FALSE
	if(!do_after(user, 3 SECONDS, target = patient))
		return FALSE
	if(QDELETED(src) || QDELETED(patient) || owner != patient || !user.Adjacent(patient))
		return FALSE
	Remove(patient)
	forceMove(get_turf(patient))
	user.put_in_hands(src)
	return TRUE
