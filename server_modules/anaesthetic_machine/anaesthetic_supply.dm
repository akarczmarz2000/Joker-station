/// A table-mounted native internals endpoint. Its inherited empty mixture
/// is never used for delivery; the machine owns all supplied gas.
/obj/item/tank/anaesthetic_supply
	name = "anaesthetic supply connection"
	desc = "A fixed gas supply connection to an anaesthetic machine."
	anchored = TRUE
	slot_flags = NONE
	actions_types = list()
	var/obj/machinery/anaesthetic_machine/machine

/obj/item/tank/anaesthetic_supply/Initialize(mapload)
	. = ..()
	STOP_PROCESSING(SSobj, src)

/obj/item/tank/anaesthetic_supply/Destroy()
	close_supply_patient()
	var/obj/machinery/anaesthetic_machine/owner = machine
	machine = null
	if(owner && !QDELETED(owner))
		owner.supply_deleted(src)
	return ..()

/obj/item/tank/anaesthetic_supply/proc/close_supply_patient()
	if(breathing_mob && !QDELETED(breathing_mob) && breathing_mob.external == src)
		breathing_mob.close_externals()

/obj/item/tank/anaesthetic_supply/after_internals_opened(mob/living/carbon/carbon_target)
	// Do not create the native portable tank's empty-pressure progress bar.
	breathing_mob = carbon_target
	playsound(loc, 'sound/items/internals/internals_on.ogg', 15, TRUE, SHORT_RANGE_SOUND_EXTRARANGE)

/obj/item/tank/anaesthetic_supply/remove_air_volume(volume_to_return)
	if(!machine || QDELETED(machine) || !machine.connection_valid())
		return null
	if(breathing_mob != machine.linked_table.patient)
		return null
	return machine.deliver_breath(volume_to_return)

/obj/item/tank/anaesthetic_supply/remove_air(amount)
	return null

/obj/item/tank/anaesthetic_supply/assume_air(datum/gas_mixture/giver)
	return FALSE

/obj/item/tank/anaesthetic_supply/process(seconds_per_tick)
	STOP_PROCESSING(SSobj, src)

/obj/item/tank/anaesthetic_supply/ui_interact(mob/user, datum/tgui/ui)
	return

/obj/item/tank/anaesthetic_supply/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	return ITEM_INTERACT_BLOCKING

/obj/item/tank/anaesthetic_supply/wrench_act(mob/living/user, obj/item/tool)
	return ITEM_INTERACT_BLOCKING

/obj/item/tank/anaesthetic_supply/welder_act(mob/living/user, obj/item/tool)
	return ITEM_INTERACT_BLOCKING
