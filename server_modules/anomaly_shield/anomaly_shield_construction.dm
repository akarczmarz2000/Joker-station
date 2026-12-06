
/obj/item/circuitboard/machine/anomaly_shield_generator
	name = "Anomaly Shield Generator"
	greyscale_colors = CIRCUIT_COLOR_ENGINEERING
	build_path = /obj/machinery/anomaly_shield_generator
	req_components = list(
		/datum/stock_part/scanning_module = 1,
		/datum/stock_part/capacitor = 1,
	)

/datum/design/board/anomaly_shield_generator
	name = "Anomaly Shield Generator Board"
	desc = "A circuit board for a generator that creates a protective field around itself."
	build_path = /obj/item/circuitboard/machine/anomaly_shield_generator
	category = list(
		RND_CATEGORY_MACHINE + RND_SUBCATEGORY_MACHINE_ATMOS
	)
	departmental_flags = DEPARTMENT_BITFLAG_SCIENCE | DEPARTMENT_BITFLAG_ENGINEERING
