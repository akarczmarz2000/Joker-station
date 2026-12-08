/*Joker-station custom anaesthetic gas cylinders. Uses native tank functionality and existing artwork. */

/obj/item/tank/internals/anesthetic/nitrous_oxide
	name = "nitrous oxide tank"
	desc = "A cylinder containing pure nitrous oxide (N2O), intended for use with an anaesthetic machine."
	icon_state = "anesthetic"

/obj/item/tank/internals/anesthetic/nitrous_oxide/populate_gas()
	air_contents.set_gas(/datum/gas/nitrous_oxide, (3 * ONE_ATMOSPHERE) * volume / (R_IDEAL_GAS_EQUATION * T20C))
