/obj/item/organ/et_tube
	name = "ET tube"
	desc = "An endotracheal tube for airway support and anaesthetic gas recovery."
	icon = 'server_modules/anaesthetic_machine/icons/et_tube.dmi'
	icon_state = "et_tube"
	zone = BODY_ZONE_PRECISE_MOUTH
	slot = ORGAN_SLOT_BREATHING_TUBE
	w_class = WEIGHT_CLASS_TINY
	organ_flags = NONE
	visual = FALSE

/obj/item/organ/et_tube/interact_with_atom(atom/interacting_with, mob/living/user, list/modifiers)
	var/mob/living/carbon/patient = interacting_with
	if(!istype(patient))
		return ..()
	if(owner || patient.get_organ_slot(slot) || !patient.get_bodypart(BODY_ZONE_HEAD) || !user.Adjacent(patient))
		return ITEM_INTERACT_BLOCKING
	to_chat(user, span_notice("You begin inserting [src] into [patient]."))
	if(!do_after(user, 3 SECONDS, target = patient))
		return ITEM_INTERACT_BLOCKING
	if(QDELETED(src) || QDELETED(patient) || owner || patient.get_organ_slot(slot) || !patient.get_bodypart(BODY_ZONE_HEAD) || !user.Adjacent(patient) || loc != user)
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
